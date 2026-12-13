// leonida_native: own native VISE plugin for Leonida Patrol.
//
// Step 3 adds op \"call\" (any native by hash, see run_call). Step 2: give an item (weapon) to any ped. Luau cannot do this itself (the give native needs a script task
// token that only native code can fetch), so the Luau mod writes a command into its own storage file
//   scripts/.data/leonida_patrol.json   key "native_cmd"
//   { "seq": 7, "op": "give", "ped": "<32 hex chars, V.hex of the 16-byte handle>", "item": "5875B5DC", "fit": "swap" }
// and this plugin picks it up (polls the file every ~100 ms, executes each new seq once).
// The result is visible in game state (HAS_PED_GOT_WEAPON) and in vise.log (lines "leonida_native: ...").
#include <vise.hpp>

#include "scarlett.hpp"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>

#include <algorithm>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <string>
#include <vector>

namespace {

vise::Host g_host(nullptr);
vise_handle_t g_tick{};

// ---- logging -------------------------------------------------------------------------------------------

void logf(vise_log_level_t lvl, const char* fmt, ...)
{
    char buf[256];
    va_list ap;
    va_start(ap, fmt);
    std::vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    g_host.log(lvl, buf);
}

// ---- command file --------------------------------------------------------------------------------------

std::wstring g_cmd_path;
FILETIME g_last_write{};
ULONGLONG g_last_size = 0;
double g_poll_accum = 0.0;
bool g_seq_primed = false;
double g_last_seq = -1.0;

void resolve_paths()
{
    HMODULE self = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                            reinterpret_cast<LPCWSTR>(&resolve_paths), &self))
        return;
    wchar_t path[MAX_PATH * 2]{};
    const DWORD n = GetModuleFileNameW(self, path, static_cast<DWORD>(sizeof(path) / sizeof(path[0])));
    if (n == 0 || n >= sizeof(path) / sizeof(path[0])) return;
    std::wstring p(path, n);                         // ...\bin\plugins\leonida_native.asi
    for (int i = 0; i < 2; ++i) {                    // strip file name, then "plugins"
        const auto cut = p.find_last_of(L"\\/");
        if (cut == std::wstring::npos) return;
        p.resize(cut);
    }
    g_cmd_path = p + L"\\scripts\\.data\\leonida_patrol.json";
}

bool read_file(const std::wstring& path, std::string& out)
{
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return false;
    LARGE_INTEGER sz{};
    bool ok = GetFileSizeEx(h, &sz) && sz.QuadPart >= 0 && sz.QuadPart <= (1 << 20);
    if (ok) {
        out.resize(static_cast<std::size_t>(sz.QuadPart));
        DWORD got = 0;
        ok = ReadFile(h, out.data(), static_cast<DWORD>(out.size()), &got, nullptr) != 0;
        if (ok) out.resize(got);
    }
    CloseHandle(h);
    return ok;
}

// Finds the flat JSON object after "key": and returns its text (between the braces), or empty.
std::string find_object(const std::string& json, const char* key)
{
    const std::string needle = std::string("\"") + key + "\"";
    const auto k = json.find(needle);
    if (k == std::string::npos) return {};
    const auto open = json.find('{', k + needle.size());
    if (open == std::string::npos) return {};
    const auto close = json.find('}', open);
    if (close == std::string::npos) return {};
    return json.substr(open + 1, close - open - 1);
}

// Raw value text of "key": inside an object body (string without quotes, or number token).
std::string field(const std::string& obj, const char* key)
{
    const std::string needle = std::string("\"") + key + "\"";
    auto k = obj.find(needle);
    if (k == std::string::npos) return {};
    k = obj.find(':', k + needle.size());
    if (k == std::string::npos) return {};
    ++k;
    while (k < obj.size() && (obj[k] == ' ' || obj[k] == '\t' || obj[k] == '\n' || obj[k] == '\r')) ++k;
    if (k >= obj.size()) return {};
    if (obj[k] == '"') {
        const auto e = obj.find('"', k + 1);
        return e == std::string::npos ? std::string{} : obj.substr(k + 1, e - k - 1);
    }
    std::size_t e = k;
    while (e < obj.size() && obj[e] != ',' && obj[e] != '}' && obj[e] != ' ' && obj[e] != '\n') ++e;
    return obj.substr(k, e - k);
}

bool unhex_handle(const std::string& s, vise::NativeHandle& out)
{
    if (s.size() != 32) return false;
    unsigned char b[16];
    for (int i = 0; i < 16; ++i) {
        char tmp[3] = {s[static_cast<std::size_t>(i) * 2], s[static_cast<std::size_t>(i) * 2 + 1], 0};
        char* end = nullptr;
        const long v = std::strtol(tmp, &end, 16);
        if (end != tmp + 2 || v < 0 || v > 255) return false;
        b[i] = static_cast<unsigned char>(v);
    }
    std::memcpy(&out.lo, b, 8);
    std::memcpy(&out.hi, b + 8, 8);
    return true;
}

// ---- give queue ----------------------------------------------------------------------------------------

struct Pending {
    double seq = 0.0;
    vise::NativeHandle ped{};
    std::uint32_t item = 0;
    ln::Fit fit = ln::Fit::SwapRemove;
    ln::GiveTask task{};
    bool submitted = false;
    double waited = 0.0;
};

std::deque<Pending> g_queue;
constexpr std::size_t kMaxQueue = 8;
constexpr double kSubmitTimeoutSec = 5.0;

// ---- generic native call ----------------------------------------------------------------------------------
// {"seq":9,"op":"call","hash":"0x1234ABCD1234ABCD","args":"h:<32 hex> i:-1 u:7 f:1.5 b:1"}
// Arguments are separated by spaces, type letter first: h handle (32 hex chars), i int32, u uint32, f float,
// b bool, q uint64 (hex). No pointer/buffer arguments. The return value is logged ("call seq N ... ret 0x...").
// Same invoke_native path as the give native. Unverified natives can crash the game: the Luau side only sends
// what the user approved.
void run_call(const std::string& obj, double seq)
{
    const std::string hash_text = field(obj, "hash");
    const std::uint64_t hash = std::strtoull(hash_text.c_str(), nullptr, 16);
    if (hash == 0ull) {
        logf(VISE_LOG_WARN, "leonida_native: call seq %.0f: bad hash", seq);
        return;
    }
    vise::NativeCall nc{};
    const std::string args = field(obj, "args");
    std::size_t i = 0;
    int n = 0;
    while (i < args.size()) {
        while (i < args.size() && args[i] == ' ') ++i;
        if (i >= args.size()) break;
        std::size_t e = args.find(' ', i);
        if (e == std::string::npos) e = args.size();
        const std::string tok = args.substr(i, e - i);
        i = e;
        if (tok.size() < 3 || tok[1] != ':') {
            logf(VISE_LOG_WARN, "leonida_native: call seq %.0f: bad argument '%s'", seq, tok.c_str());
            return;
        }
        const std::string v = tok.substr(2);
        bool ok = true;
        switch (tok[0]) {
        case 'h': {
            vise::NativeHandle h{};
            ok = unhex_handle(v, h) && nc.push_handle(h);
            break;
        }
        case 'i': ok = nc.push_i32(static_cast<std::int32_t>(std::strtol(v.c_str(), nullptr, 10))); break;
        case 'u': ok = nc.push_u32(static_cast<std::uint32_t>(std::strtoul(v.c_str(), nullptr, 10))); break;
        case 'f': ok = nc.push_f32(static_cast<float>(std::atof(v.c_str()))); break;
        case 'b': ok = nc.push_bool(v == "1" || v == "true"); break;
        case 'q': ok = nc.push_u64(std::strtoull(v.c_str(), nullptr, 16)); break;
        default: ok = false; break;
        }
        if (!ok) {
            logf(VISE_LOG_WARN, "leonida_native: call seq %.0f: cannot use argument '%s'", seq, tok.c_str());
            return;
        }
        ++n;
    }
    const auto st = g_host.invoke_native(hash, nc);
    if (st != VISE_OK) {
        logf(VISE_LOG_WARN, "leonida_native: call seq %.0f hash %016llX failed (status %d)", seq,
             static_cast<unsigned long long>(hash), static_cast<int>(st));
        return;
    }
    logf(VISE_LOG_INFO, "leonida_native: call seq %.0f hash %016llX (%d args) ret 0x%llX", seq,
         static_cast<unsigned long long>(hash), n, static_cast<unsigned long long>(nc.return_u64()));
}

// ---- uniform with the player's own head --------------------------------------------------------------------
// {"seq":9,"op":"uniform","own":<collection>,"dst":<collection>,"sex":"m","saved":0}
// saved 0: dst is a copy of an officer. His body parts (head, hair, ...) go out, the ones of "own" go in, and his clothes are
// written to .data/leonida_native_uniform_<sex>.txt. saved 1: dst is a copy of the player, his clothes go out and the saved
// ones go in (no officer needed). Nothing is put on here: the Luau side loads dst afterwards.
// Every item and the raw collection records go to .data/leonida_native_uniform_list.txt.
// Natives: MISC::_INSERT_OUTFIT_COLLECTION_ITEM "u32,u64->b", _REMOVE_OUTFIT_COLLECTION_ITEM "u32,u32->b" (as vise-menu).

constexpr std::uint64_t kRemoveOutfitItem = 0x015459341C6A1F83ULL;
constexpr std::uint64_t kInsertOutfitItem = 0x702229C7017811F7ULL;

std::string g_uniform_list; // every item of both outfits, written to a file (the log drops lines when many come at once)

std::wstring uniform_path(const wchar_t* name)
{
    const auto slash = g_cmd_path.find_last_of(L'\\');
    return slash == std::wstring::npos ? std::wstring{} : g_cmd_path.substr(0, slash + 1) + name;
}

bool insert_item(std::uint32_t coll, std::uint32_t item, std::uint32_t variant)
{
    vise::NativeCall nc{};
    if (!nc.push_u32(coll) || !nc.push_u64((static_cast<std::uint64_t>(variant) << 32u) | item)) return false;
    return g_host.invoke_native(kInsertOutfitItem, nc) == VISE_OK && (nc.return_u64() & 0xFFu) != 0u;
}

bool remove_item(std::uint32_t coll, std::uint32_t item)
{
    vise::NativeCall nc{};
    if (!nc.push_u32(coll) || !nc.push_u32(item)) return false;
    return g_host.invoke_native(kRemoveOutfitItem, nc) == VISE_OK && (nc.return_u64() & 0xFFu) != 0u;
}

void log_item(const char* who, const ln::OutfitItem& it, const char* name, const char* what)
{
    char tags[64]{};
    int at = 0;
    for (std::uint32_t i = 0u; i < it.tag_count && i < 4u; ++i)
        at += std::snprintf(tags + at, sizeof(tags) - static_cast<std::size_t>(at), " %08X", it.tags[i]);
    char line[200];
    std::snprintf(line, sizeof(line), "%s %08X:%08X slot %08X tags%s  %s -> %s\n", who, it.item, it.variant, it.slot, tags,
                  name[0] != 0 ? name : "?", what);
    g_uniform_list += line;
}

void write_text(const std::wstring& path, const std::string& text)
{
    HANDLE h = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return;
    DWORD put = 0;
    (void)WriteFile(h, text.data(), static_cast<DWORD>(text.size()), &put, nullptr);
    CloseHandle(h);
}

void list_outfit(const char* who, std::uint32_t coll, std::vector<ln::OutfitItem>& items)
{
    char line[96];
    const bool ok = ln::read_outfit(coll, items);
    std::snprintf(line, sizeof(line), "== %s: collection %08X, %s, %u items\n", who, coll, ok ? "readable" : "NOT readable",
                  static_cast<unsigned>(items.size()));
    g_uniform_list += line;
    std::uint8_t raw[0x80]{};
    if (ln::read_outfit_record(coll, raw)) {
        for (int i = 0; i < 0x80; ++i) {
            std::snprintf(line, sizeof(line), i % 16 == 0 ? "\n   +%02X  %02X" : " %02X", i % 16 == 0 ? i : raw[i], raw[i]);
            g_uniform_list += i == 0 ? line + 1 : line;
        }
        g_uniform_list += '\n';
    }
    for (const auto& it : items) {
        const char* name = "";
        const ln::Kind k = ln::item_kind(it, &name);
        log_item(who, it, name, k == ln::Kind::Body ? "body" : k == ln::Kind::Clothing ? "clothes" : "unknown");
    }
}

// "item variant slot" in hex, one line per item
std::vector<ln::OutfitItem> read_clothes(const std::wstring& path)
{
    std::vector<ln::OutfitItem> items;
    std::string text;
    if (!read_file(path, text)) return items;
    const char* at = text.c_str();
    while (items.size() < 256u) {
        ln::OutfitItem it;
        char* end = nullptr;
        it.item = static_cast<std::uint32_t>(std::strtoul(at, &end, 16));
        if (end == at) break;
        at = end;
        it.variant = static_cast<std::uint32_t>(std::strtoul(at, &end, 16));
        if (end == at) break;
        at = end;
        it.slot = static_cast<std::uint32_t>(std::strtoul(at, &end, 16));
        if (end == at) break;
        at = end;
        items.push_back(it);
    }
    return items;
}

void run_uniform(const std::string& obj, double seq)
{
    g_uniform_list.clear();
    const auto num = [&obj](const char* key) {
        return static_cast<std::uint32_t>(std::strtoll(field(obj, key).c_str(), nullptr, 10));
    };
    const std::uint32_t own_c = num("own"), dst = num("dst");
    const bool saved = num("saved") == 1u;
    const std::wstring clothes_path =
        uniform_path(field(obj, "sex") == "f" ? L"leonida_native_uniform_f.txt" : L"leonida_native_uniform_m.txt");
    const std::wstring list_path = uniform_path(L"leonida_native_uniform_list.txt");
    if (!ln::game_ready()) {
        logf(VISE_LOG_WARN, "leonida_native: uniform seq %.0f: game build does not match", seq);
        return;
    }
    const auto kind = [](const ln::OutfitItem& it) {
        const char* name = "";
        return ln::item_kind(it, &name);
    };
    std::vector<ln::OutfitItem> own, base;
    list_outfit("player", own_c, own);
    list_outfit(saved ? "copy" : "officer", dst, base);
    // written first: if the game goes down in the next step, the file is there
    write_text(list_path, g_uniform_list);

    int in = 0, out = 0, refused = 0;
    if (saved) {
        const std::vector<ln::OutfitItem> clothes = read_clothes(clothes_path);
        if (clothes.empty() || base.empty()) {
            logf(VISE_LOG_WARN, "leonida_native: uniform seq %.0f: %u saved clothes, %u own items, nothing changed", seq,
                 static_cast<unsigned>(clothes.size()), static_cast<unsigned>(base.size()));
            return;
        }
        std::vector<std::uint32_t> taken; // slots the player keeps (skin and the like): the saved item stays out
        for (const auto& it : base) {
            if (kind(it) == ln::Kind::Clothing) {
                if (remove_item(dst, it.item)) ++out;
            } else {
                taken.push_back(it.slot);
            }
        }
        for (const auto& it : clothes) {
            if (it.slot != 0u && std::find(taken.begin(), taken.end(), it.slot) != taken.end()) continue;
            if (insert_item(dst, it.item, it.variant)) ++in; else ++refused;
        }
    } else {
        int body = 0;
        for (const auto& it : own)
            if (kind(it) == ln::Kind::Body) ++body;
        if (body == 0 || base.empty()) {
            logf(VISE_LOG_WARN, "leonida_native: uniform seq %.0f: %u own items (%d body parts), %u officer items, nothing changed", seq,
                 static_cast<unsigned>(own.size()), body, static_cast<unsigned>(base.size()));
            return;
        }
        std::string clothes;
        int shirts = 0;
        for (const auto& it : base) {
            const ln::Kind k = kind(it);
            if (k == ln::Kind::Body) continue;
            if (k == ln::Kind::Clothing) ++shirts;
            char line[40];
            std::snprintf(line, sizeof(line), "%08X %08X %08X\n", it.item, it.variant, it.slot);
            clothes += line;
        }
        if (shirts >= 3) write_text(clothes_path, clothes); // at least top, trousers, shoes
        for (const auto& it : base)
            if (kind(it) == ln::Kind::Body && remove_item(dst, it.item)) ++out;
        for (const auto& it : own) {
            if (kind(it) != ln::Kind::Body) continue;
            if (insert_item(dst, it.item, it.variant)) ++in; else ++refused;
        }
    }
    list_outfit("result", dst, base);
    write_text(list_path, g_uniform_list);
    logf(VISE_LOG_INFO, "leonida_native: uniform seq %.0f ready (%s): %d in, %d refused, %d out", seq,
         saved ? "saved clothes" : "officer", in, refused, out);
}

void handle_command(const std::string& obj)
{
    const double seq = std::atof(field(obj, "seq").c_str());
    if (!g_seq_primed) { // first look after load: whatever is in the file is old, do not replay it
        g_seq_primed = true;
        g_last_seq = seq;
        logf(VISE_LOG_INFO, "leonida_native: command channel ready (last seq %.0f ignored)", seq);
        return;
    }
    if (seq == g_last_seq) return;
    g_last_seq = seq;

    const std::string op = field(obj, "op");
    if (op == "ping") {
        logf(VISE_LOG_INFO, "leonida_native: ping seq %.0f (game build %s)", seq, ln::game_ready() ? "ok" : "NOT matching");
        return;
    }
    if (op == "give") {
        Pending p;
        p.seq = seq;
        if (!unhex_handle(field(obj, "ped"), p.ped)) {
            logf(VISE_LOG_WARN, "leonida_native: give seq %.0f: bad ped handle", seq);
            return;
        }
        p.item = static_cast<std::uint32_t>(std::strtoul(field(obj, "item").c_str(), nullptr, 16));
        if (p.item == 0u) {
            logf(VISE_LOG_WARN, "leonida_native: give seq %.0f: bad item", seq);
            return;
        }
        const std::string fit = field(obj, "fit");
        if (fit == "keep") p.fit = ln::Fit::Keep;
        else if (fit == "drop") p.fit = ln::Fit::SwapDrop;
        else if (fit == "store") p.fit = ln::Fit::Store;
        if (g_queue.size() >= kMaxQueue) {
            logf(VISE_LOG_WARN, "leonida_native: give seq %.0f dropped (queue full)", seq);
            return;
        }
        logf(VISE_LOG_INFO, "leonida_native: give seq %.0f item %08X queued", seq, p.item);
        g_queue.push_back(p);
        return;
    }
    if (op == "acquire") {
        vise::NativeHandle ped{};
        if (!unhex_handle(field(obj, "ped"), ped)) {
            logf(VISE_LOG_WARN, "leonida_native: acquire seq %.0f: bad ped handle", seq);
            return;
        }
        const auto item = static_cast<std::uint32_t>(std::strtoul(field(obj, "item").c_str(), nullptr, 16));
        const std::string slot_s = field(obj, "slot");
        const std::uint32_t slot = slot_s.empty() ? 0xA1212100u : static_cast<std::uint32_t>(std::strtoul(slot_s.c_str(), nullptr, 16));
        std::uint32_t res = 0xFFFFFFFFu;
        const bool ok = ln::submit_acquire(ped, item, 120u, slot, res);
        logf(ok ? VISE_LOG_INFO : VISE_LOG_WARN, "leonida_native: acquire seq %.0f item %08X slot %08X %s (result field %u)", seq,
             item, slot, ok ? "taken by the game" : "REJECTED", res);
        return;
    }
    if (op == "uniform") {
        run_uniform(obj, seq);
        return;
    }
    if (op == "call") {
        run_call(obj, seq);
        return;
    }
    logf(VISE_LOG_WARN, "leonida_native: unknown op '%s' (seq %.0f)", op.c_str(), seq);
}

void poll_command_file(double dt)
{
    g_poll_accum += dt;
    if (g_poll_accum < 0.1 || g_cmd_path.empty()) return;
    g_poll_accum = 0.0;

    WIN32_FILE_ATTRIBUTE_DATA info{};
    if (!GetFileAttributesExW(g_cmd_path.c_str(), GetFileExInfoStandard, &info)) return;
    const ULONGLONG size = (static_cast<ULONGLONG>(info.nFileSizeHigh) << 32) | info.nFileSizeLow;
    if (std::memcmp(&info.ftLastWriteTime, &g_last_write, sizeof(FILETIME)) == 0 && size == g_last_size) return;

    std::string text;
    if (!read_file(g_cmd_path, text)) return; // try again next poll (file may be mid-replace)
    g_last_write = info.ftLastWriteTime;
    g_last_size = size;

    const std::string obj = find_object(text, "native_cmd");
    if (obj.empty()) {
        if (!g_seq_primed) g_seq_primed = true; // no command stored yet: everything that appears later is new
        return;
    }
    handle_command(obj);
}

void advance_queue(double dt)
{
    for (auto it = g_queue.begin(); it != g_queue.end();) {
        Pending& p = *it;
        if (!p.submitted) {
            p.waited += dt;
            const char* reason = "";
            const ln::Submit r = ln::submit_give(g_host, p.ped, p.item, 1, p.fit, p.task, &reason);
            if (r == ln::Submit::Ok) {
                p.submitted = true;
                logf(VISE_LOG_INFO, "leonida_native: give seq %.0f submitted", p.seq);
            } else if (r == ln::Submit::Failed || p.waited >= kSubmitTimeoutSec) {
                logf(VISE_LOG_WARN, "leonida_native: give seq %.0f failed: %s", p.seq, reason);
                it = g_queue.erase(it);
                continue;
            }
        } else {
            const int rc = ln::poll_give(p.task);
            if (rc != 0) {
                logf(rc > 0 ? VISE_LOG_INFO : VISE_LOG_WARN, "leonida_native: give seq %.0f %s", p.seq,
                     rc > 0 ? "done" : "refused or timed out");
                it = g_queue.erase(it);
                continue;
            }
        }
        ++it;
    }
}

void VISE_CALL on_tick(void*, double dt_seconds)
{
    if (dt_seconds < 0.0 || dt_seconds > 1.0) dt_seconds = 0.0;
    poll_command_file(dt_seconds);
    advance_queue(dt_seconds);
}

} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info)
{
    const vise::Host api(host);
    if (const auto st = api.check(); st != VISE_OK)
        return st;
    if (g_host)
        return VISE_ERR_ALREADY_REGISTERED;
    if (const auto st = vise::fill_info(info, "leonida_native", "0.4.4", "Leonida Patrol"); st != VISE_OK)
        return st;
    g_host = api;
    resolve_paths();
    if (const auto st = api.register_tick(on_tick, nullptr, &g_tick); st != VISE_OK) {
        g_host = vise::Host(nullptr);
        return st;
    }
    g_host.log(VISE_LOG_INFO, "leonida_native: loaded (give-item + generic call channel)");
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host)
{
    if (g_host.get() != host)
        return;
    (void)g_host.unregister_tick(g_tick);
    g_host.log(VISE_LOG_INFO, "leonida_native: shutdown");
    g_queue.clear();
    g_host = vise::Host(nullptr);
}
