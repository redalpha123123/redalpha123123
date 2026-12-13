// See scarlett.hpp. Ported from vise-menu's scarlett_runtime.cpp (MIT). Only the pieces required for the async give.
#include "scarlett.hpp"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <intrin.h>

#include <algorithm>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <limits>

namespace ln {
namespace {

// GTA VI Xbox Series 1.0.2.1 (game_scarlett_master.exe) PE64 fingerprint.
constexpr DWORD kImageSize = 0x0B06D000u;
constexpr DWORD kTimestamp = 0x6AF783D4u;

constexpr std::uintptr_t kRvaTaskPin   = 0x0381A110u; // strong-handle pin helper (holder[4], task*)
constexpr std::uintptr_t kRvaTaskUnpin = 0x0205D410u; // strong-handle unpin helper (holder[4], nullptr)

constexpr std::uint64_t kVehicleTaskTypeHash = 0xB160382E3F59FF92ULL; // token type the give native expects
constexpr std::uint64_t kGiveItemNative      = 0xF6B90B9A3B4F8493ULL; // WEAPON::GIVE_WEAPON_TO_PED (async give)

constexpr std::uintptr_t kMaxUserAddress = 0x00007FFFFFFEFFFFull;
constexpr DWORD kReadMask = PAGE_READONLY | PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READ |
                            PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;

std::atomic<std::uintptr_t> g_base{0};
std::atomic<std::int32_t> g_tls_slot{-1};

bool canonical(std::uintptr_t a) noexcept { return a >= 0x10000u && a <= kMaxUserAddress; }

bool readable(std::uintptr_t addr, std::size_t bytes) noexcept
{
    if (!canonical(addr) || bytes == 0u) return false;
    if (addr > std::numeric_limits<std::uintptr_t>::max() - bytes || addr + bytes > kMaxUserAddress + 1u)
        return false;
    MEMORY_BASIC_INFORMATION mbi{};
    if (!VirtualQuery(reinterpret_cast<const void*>(addr), &mbi, sizeof(mbi))) return false;
    if (mbi.State != MEM_COMMIT || (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) != 0u ||
        (mbi.Protect & kReadMask) == 0u)
        return false;
    return addr + bytes <= reinterpret_cast<std::uintptr_t>(mbi.BaseAddress) + mbi.RegionSize;
}

struct RegionCache {
    std::uintptr_t base = 0u;
    std::uintptr_t end = 0u;
};

bool readable_cached(std::uintptr_t addr, std::size_t bytes, RegionCache& c) noexcept
{
    if (!canonical(addr) || bytes == 0u) return false;
    if (addr > std::numeric_limits<std::uintptr_t>::max() - bytes || addr + bytes > kMaxUserAddress + 1u)
        return false;
    if (addr >= c.base && addr + bytes <= c.end) return true;
    MEMORY_BASIC_INFORMATION mbi{};
    if (!VirtualQuery(reinterpret_cast<const void*>(addr), &mbi, sizeof(mbi))) return false;
    if (mbi.State != MEM_COMMIT || (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) != 0u ||
        (mbi.Protect & kReadMask) == 0u)
        return false;
    const std::uintptr_t rb = reinterpret_cast<std::uintptr_t>(mbi.BaseAddress);
    if (addr + bytes > rb + mbi.RegionSize) return false;
    c.base = rb;
    c.end = rb + mbi.RegionSize;
    return true;
}

bool read_cached(std::uintptr_t addr, void* dst, std::size_t len, RegionCache& c) noexcept
{
    if (!readable_cached(addr, len, c)) return false;
    __try {
        std::memcpy(dst, reinterpret_cast<const void*>(addr), len);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        c = {};
        return false;
    }
}

bool read_bytes(std::uintptr_t addr, void* dst, std::size_t len) noexcept
{
    if (!readable(addr, len)) return false;
    __try {
        std::memcpy(dst, reinterpret_cast<const void*>(addr), len);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

template <typename T>
bool read_val(std::uintptr_t addr, T& out) noexcept { return read_bytes(addr, &out, sizeof(T)); }

bool pe_matches(std::uintptr_t base) noexcept
{
    IMAGE_DOS_HEADER dos{};
    if (!read_val(base, dos) || dos.e_magic != IMAGE_DOS_SIGNATURE || dos.e_lfanew < 0 || dos.e_lfanew > 0x1000)
        return false;
    IMAGE_NT_HEADERS64 nt{};
    if (!read_val(base + static_cast<std::uintptr_t>(dos.e_lfanew), nt)) return false;
    return nt.Signature == IMAGE_NT_SIGNATURE && nt.OptionalHeader.Magic == IMAGE_NT_OPTIONAL_HDR64_MAGIC &&
           nt.OptionalHeader.SizeOfImage == kImageSize && nt.FileHeader.TimeDateStamp == kTimestamp;
}

std::uintptr_t image_base() noexcept
{
    const std::uintptr_t cached = g_base.load(std::memory_order_acquire);
    if (cached != 0u && pe_matches(cached)) return cached;

    // The game exe is the main module: no need to walk the whole address space.
    const auto main_mod = reinterpret_cast<std::uintptr_t>(GetModuleHandleW(nullptr));
    if (main_mod != 0u && pe_matches(main_mod)) {
        g_base.store(main_mod, std::memory_order_release);
        return main_mod;
    }
    // Fallback (launcher exe as main module): walk committed regions and match the PE fingerprint.
    // A failed walk is not repeated for 10 s (the walk is slow).
    static std::atomic<ULONGLONG> next_try{0};
    const ULONGLONG now = GetTickCount64();
    if (now < next_try.load(std::memory_order_acquire)) return 0u;
    next_try.store(now + 10000u, std::memory_order_release);
    std::uintptr_t cursor = 0x10000u;
    MEMORY_BASIC_INFORMATION mbi{};
    while (VirtualQuery(reinterpret_cast<const void*>(cursor), &mbi, sizeof(mbi)) != 0u) {
        const auto rb = reinterpret_cast<std::uintptr_t>(mbi.BaseAddress);
        const std::uintptr_t next = rb + mbi.RegionSize;
        if (mbi.State == MEM_COMMIT && mbi.AllocationBase == mbi.BaseAddress &&
            (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) == 0u && mbi.RegionSize >= sizeof(IMAGE_DOS_HEADER) &&
            pe_matches(rb)) {
            g_base.store(rb, std::memory_order_release);
            return rb;
        }
        if (next <= cursor) break;
        cursor = next;
    }
    return 0u;
}

bool exec_rva(std::uintptr_t rva) noexcept
{
    const std::uintptr_t base = image_base();
    if (base == 0u || rva >= kImageSize) return false;
    MEMORY_BASIC_INFORMATION mbi{};
    if (!VirtualQuery(reinterpret_cast<const void*>(base + rva), &mbi, sizeof(mbi))) return false;
    constexpr DWORD kExec = PAGE_EXECUTE | PAGE_EXECUTE_READ | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;
    return mbi.State == MEM_COMMIT && (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) == 0u &&
           (mbi.Protect & kExec) != 0u;
}

// ---- TLS / script program -------------------------------------------------------------------------------

std::uintptr_t tls_block(std::int32_t slot) noexcept
{
    if (slot < 0 || slot >= 128) return 0u;
    const auto tls_array = static_cast<std::uintptr_t>(__readgsqword(0x58));
    if (tls_array < 0x10000u) return 0u;
    std::uintptr_t blk = 0u;
    if (!read_val(tls_array + static_cast<std::uintptr_t>(slot) * sizeof(std::uintptr_t), blk) || blk < 0x10000u)
        return 0u;
    return blk;
}

std::uintptr_t call_program_getter(std::uintptr_t fn_addr, std::uintptr_t ctx) noexcept
{
    __try {
        const auto fn = reinterpret_cast<std::uintptr_t (*)(std::uintptr_t)>(fn_addr);
        return fn(ctx);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 0u;
    }
}

std::uintptr_t program_via_slot(std::uintptr_t base, std::int32_t slot) noexcept
{
    const std::uintptr_t blk = tls_block(slot);
    if (blk == 0u) return 0u;
    std::uintptr_t ctx = 0u;
    if (!read_val(blk + 0x1478u, ctx) || ctx < 0x10000u) return 0u;
    std::uintptr_t frame_base = 0u, cur_frame = 0u;
    if (!read_val(ctx + 0x40u, frame_base) || !read_val(ctx + 0x48u, cur_frame) || frame_base < 0x10000u ||
        cur_frame < frame_base)
        return 0u;
    std::uintptr_t vtbl = 0u;
    if (!read_val(ctx, vtbl) || vtbl < base || vtbl >= base + kImageSize) return 0u;
    std::uintptr_t fn4 = 0u;
    if (!read_val(vtbl + 0x20u, fn4) || fn4 < base || fn4 >= base + kImageSize) return 0u;
    if (!exec_rva(fn4 - base)) return 0u;
    const std::uintptr_t prog = call_program_getter(fn4, ctx);
    if (prog < 0x10000u) return 0u;
    std::uint32_t count = 0u;
    std::uintptr_t tab = 0u;
    if (!read_val(prog + 0x144u, count) || count == 0u || count > 64u || !read_val(prog + 0x148u, tab) ||
        tab < 0x10000u || !readable(tab, 24u))
        return 0u;
    return prog;
}

std::uintptr_t current_program(std::uintptr_t base, std::int32_t& out_slot) noexcept
{
    out_slot = -1;
    const std::int32_t cached = g_tls_slot.load(std::memory_order_acquire);
    if (cached >= 0 && cached < 128) {
        if (const std::uintptr_t p = program_via_slot(base, cached); p != 0u) {
            out_slot = cached;
            return p;
        }
    }
    for (std::int32_t k = 0; k < 128; ++k) {
        if (const std::uintptr_t p = program_via_slot(base, k); p != 0u) {
            g_tls_slot.store(k, std::memory_order_release);
            out_slot = k;
            return p;
        }
    }
    return 0u;
}

std::uintptr_t resolve_strong(std::int32_t preferred_slot, std::uint32_t handle) noexcept
{
    if (handle == 0u) return 0u;
    std::int32_t slot = preferred_slot;
    if (slot < 0 || slot >= 128) slot = g_tls_slot.load(std::memory_order_acquire);
    const std::uintptr_t blk = tls_block(slot);
    if (blk == 0u) return 0u;
    std::uintptr_t heap = 0u;
    if (!read_val(blk + 0x1470u, heap) || heap < 0x10000u) return 0u;
    std::uintptr_t slots = 0u;
    std::uint32_t stride = 0u;
    if (!read_val(heap + 0x1610u, slots) || slots < 0x10000u || !read_val(heap + 0x161Cu, stride) ||
        stride < sizeof(std::uint64_t) || stride > 0x1000u)
        return 0u;
    const std::uintptr_t entry =
        slots + static_cast<std::uintptr_t>((handle >> 4u) & 0xFFFFFFu) * static_cast<std::uintptr_t>(stride);
    std::uint64_t tagged = 0u;
    if (!read_val(entry, tagged)) return 0u;
    return static_cast<std::uintptr_t>(tagged & 0x00FFFFFFFFFFFFFFULL);
}

bool pin_task(std::uintptr_t base, std::uint64_t holder[4], std::uintptr_t task) noexcept
{
    std::memset(holder, 0, sizeof(std::uint64_t) * 4u);
    __try {
        const auto fn = reinterpret_cast<void (*)(void*, void*)>(base + kRvaTaskPin);
        fn(holder, reinterpret_cast<void*>(task));
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        std::memset(holder, 0, sizeof(std::uint64_t) * 4u);
        return false;
    }
}

bool unpin_task(std::uintptr_t base, std::uint64_t holder[4]) noexcept
{
    __try {
        const auto fn = reinterpret_cast<void (*)(void*, void*)>(base + kRvaTaskUnpin);
        fn(holder, nullptr);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

// ---- script task token scan (resumable, a few batches per call) ---------------------------------------

constexpr std::uint32_t kBatchesPerCall = 24u;
constexpr std::uint32_t kRecStride = 136u;
constexpr std::uint32_t kBatch = 64u;

struct TypeRange {
    std::uintptr_t mod;
    std::uint64_t reserved;
    std::uint32_t base_token;
    std::uint32_t end_token;
};
static_assert(sizeof(TypeRange) == 24u);

struct TokenState {
    std::uintptr_t prog = 0u, tab = 0u;
    std::uint32_t count = 0u;
    std::uint32_t token = 0u;       // found token (0 = not yet)
    bool absent = false;            // full scan finished without a hit
    std::uint32_t range_index = 0u;
    std::uint32_t next_token = 0u;
    bool resume = false;
};

TokenState g_tok;

// Returns the token, or 0 (not found yet / absent).
std::uint32_t find_token(std::uintptr_t base, std::int32_t& out_slot, std::uintptr_t& out_prog) noexcept
{
    out_prog = current_program(base, out_slot);
    if (out_prog == 0u) return 0u;
    std::uintptr_t tab = 0u;
    std::uint32_t count = 0u;
    if (!read_val(out_prog + 0x148u, tab) || tab < 0x10000u || !read_val(out_prog + 0x144u, count) || count == 0u ||
        count > 64u)
        return 0u;

    if (g_tok.prog != out_prog || g_tok.tab != tab || g_tok.count != count) {
        g_tok = {};
        g_tok.prog = out_prog;
        g_tok.tab = tab;
        g_tok.count = count;
    }
    if (g_tok.token != 0u) return g_tok.token;
    if (g_tok.absent) return 0u;

    RegionCache rc{};
    static std::uint8_t buf[kBatch * kRecStride];
    std::uint32_t batches = 0u;

    for (std::uint32_t i = g_tok.range_index; i < count; ++i) {
        TypeRange e{};
        if (!read_cached(tab + static_cast<std::uintptr_t>(i) * sizeof(TypeRange), &e, sizeof(e), rc) ||
            e.mod < 0x10000u || e.end_token <= e.base_token || e.end_token - e.base_token > 200000u) {
            g_tok.resume = false;
            continue;
        }
        std::uintptr_t recs = 0u;
        if (!read_cached(e.mod + 0x30u, &recs, sizeof(recs), rc) || recs < 0x10000u) {
            g_tok.resume = false;
            continue;
        }
        std::uint32_t first = e.base_token;
        if (g_tok.resume && g_tok.range_index == i && g_tok.next_token >= e.base_token &&
            g_tok.next_token < e.end_token)
            first = g_tok.next_token;
        for (; first < e.end_token; first += kBatch) {
            if (batches >= kBatchesPerCall) {
                g_tok.range_index = i;
                g_tok.next_token = first;
                g_tok.resume = true;
                return 0u;
            }
            ++batches;
            const std::uint32_t n = std::min<std::uint32_t>(kBatch, e.end_token - first);
            const std::uintptr_t blk =
                recs + static_cast<std::uintptr_t>(first - e.base_token) * static_cast<std::uintptr_t>(kRecStride);
            if (!read_cached(blk, buf, static_cast<std::size_t>(n) * kRecStride, rc)) break;
            for (std::uint32_t t = 0u; t < n; ++t) {
                std::uint64_t h = 0u;
                std::memcpy(&h, buf + static_cast<std::size_t>(t) * kRecStride + 0x10u, sizeof(h));
                if (h == kVehicleTaskTypeHash) {
                    g_tok.token = first + t;
                    g_tok.resume = false;
                    return g_tok.token;
                }
            }
        }
        g_tok.resume = false;
        g_tok.range_index = i + 1u;
    }
    g_tok.absent = true;
    return 0u;
}

} // namespace

bool game_ready() noexcept
{
    return image_base() != 0u && exec_rva(kRvaTaskPin) && exec_rva(kRvaTaskUnpin);
}

Submit submit_give(const vise::Host& host, vise::NativeHandle ped, std::uint32_t item_hash, int count, Fit fit,
                   GiveTask& out, const char** reason) noexcept
{
    out = {};
    const char* dummy = nullptr;
    if (!reason) reason = &dummy;
    *reason = "";
    if (!ped.valid() || item_hash == 0u || count <= 0) {
        *reason = "invalid_args";
        return Submit::Failed;
    }
    const std::uintptr_t base = image_base();
    if (base == 0u) {
        *reason = "wrong_game_build";
        return Submit::Failed;
    }
    if (!exec_rva(kRvaTaskPin) || !exec_rva(kRvaTaskUnpin)) {
        *reason = "pin_rva_not_exec";
        return Submit::Failed;
    }
    std::int32_t slot = -1;
    std::uintptr_t prog = 0u;
    const std::uint32_t token = find_token(base, slot, prog);
    if (token == 0u) {
        if (prog == 0u) {
            *reason = "no_script_program";
            return Submit::Retry;
        }
        if (g_tok.absent) {
            *reason = "no_task_token";
            return Submit::Failed;
        }
        *reason = "token_scan_running";
        return Submit::Retry;
    }

    // {ped.lo, ped.hi, 0, 0, item, count | 0xFFFFFFFF<<32, 0xE4DF46D5<<32, fit, 0, token}
    vise::NativeCall nc{};
    nc.push_handle(ped);
    nc.push_u64(0u);
    nc.push_u64(0u);
    nc.push_u64(static_cast<std::uint64_t>(item_hash));
    nc.push_u64(static_cast<std::uint64_t>(static_cast<std::uint32_t>(count)) | (0xFFFFFFFFULL << 32u));
    nc.push_u64(0xE4DF46D5ULL << 32u);
    nc.push_u64(static_cast<std::uint64_t>(fit));
    nc.push_u64(0u);
    nc.push_u64(static_cast<std::uint64_t>(token));

    if (host.invoke_native(kGiveItemNative, nc) != VISE_OK) {
        *reason = "native_call_failed";
        return Submit::Failed;
    }
    const auto task = static_cast<std::uintptr_t>(nc.return_u64());
    if (task < 0x10000u || !readable(task, 0x40u)) {
        *reason = "bad_task_ptr";
        return Submit::Failed;
    }
    if (!pin_task(base, out.holder, task)) {
        out = {};
        *reason = "pin_failed";
        return Submit::Failed;
    }
    out.active = true;
    out.strong_handle = static_cast<std::uint32_t>(out.holder[0]);
    out.tls_slot = (slot >= 0) ? slot : g_tls_slot.load(std::memory_order_acquire);
    out.frames = 0;
    out.max_frames = 90;
    return Submit::Ok;
}

// ---- direct weapon acquire (second route of vise-menu: inventory transaction, no script task) ----------------------
// Ported from vise-menu scarlett_runtime.cpp (MIT). RVAs verified for 1.0.2.1 there.
namespace {
constexpr std::uintptr_t kRvaPedResolve  = 0x0526E340u;
constexpr std::uintptr_t kRvaInventoryById = 0x004DD470u;
constexpr std::uintptr_t kRvaWeaponTxSubmit = 0x02EE4C60u;
constexpr std::uintptr_t kRvaWeaponInvalidTx = 0x0AB3CD80u;

struct alignas(16) WeaponAcquireRequest {
    std::uint8_t reserved[0x28];
    std::uint64_t slot_override;
    std::uint8_t context[0x34];
    std::uint32_t weapon_key;
    std::uint32_t source_context;
    std::uint32_t source_inventory;
    std::uint32_t reason;
    std::uint32_t ammo_quantity;
    std::uint32_t slot_key;
    std::uint32_t reserved_after_slot;
    std::uint8_t flags[8];
    std::uint8_t pad_tail[8];
};
static_assert(offsetof(WeaponAcquireRequest, weapon_key) == 0x64);
static_assert(offsetof(WeaponAcquireRequest, reason) == 0x70);
static_assert(offsetof(WeaponAcquireRequest, flags) == 0x80);
static_assert(sizeof(WeaponAcquireRequest) == 0x90);

bool seh_acquire(std::uintptr_t base, vise::NativeHandle ped, std::uint32_t key, std::uint32_t ammo,
                 std::uint32_t invalid_tx, std::uint32_t slot, std::uint32_t& out_res) noexcept
{
    alignas(16) vise::NativeHandle ped_copy = ped;
    WeaponAcquireRequest req{};
    req.slot_override = 0x100000001ULL;
    req.weapon_key = key;
    req.reason = 0xE5191663u;
    req.ammo_quantity = ammo;
    req.slot_key = slot;
    alignas(16) std::uint64_t empty_callback[13]{};
    std::uint32_t tx = invalid_tx;
    __try {
        const auto resolve_ped = reinterpret_cast<void* (*)(const vise::NativeHandle*)>(base + kRvaPedResolve);
        const auto get_inv = reinterpret_cast<void* (*)(std::uint32_t)>(base + kRvaInventoryById);
        const auto entity = reinterpret_cast<std::uintptr_t>(resolve_ped(&ped_copy));
        std::uint32_t entity_id = 0u;
        if (entity == 0u || !read_val(entity + 0x9Cu, entity_id)) return false;
        const auto inv = reinterpret_cast<std::uintptr_t>(get_inv(entity_id));
        if (inv == 0u) return false;
        const auto submit = reinterpret_cast<void (*)(void*, std::uint32_t*, WeaponAcquireRequest*, void*)>(
            base + kRvaWeaponTxSubmit);
        submit(reinterpret_cast<void*>(inv + 0x190u), &tx, &req, empty_callback);
        out_res = req.reserved_after_slot; // +0x7C: 0 = rejected (VISE docs)
        return tx != invalid_tx;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}
} // namespace

bool submit_acquire(vise::NativeHandle ped, std::uint32_t weapon_key, std::uint32_t ammo, std::uint32_t slot,
                    std::uint32_t& out_res) noexcept
{
    const std::uintptr_t base = image_base();
    if (base == 0u || !ped.valid() || weapon_key == 0u) return false;
    if (!exec_rva(kRvaPedResolve) || !exec_rva(kRvaInventoryById) || !exec_rva(kRvaWeaponTxSubmit)) return false;
    std::uint32_t invalid_tx = 0u;
    if (!read_val(base + kRvaWeaponInvalidTx, invalid_tx)) return false;
    return seh_acquire(base, ped, weapon_key, ammo, invalid_tx, slot, out_res);
}

int poll_give(GiveTask& task) noexcept
{
    if (!task.active) return -1;
    if (task.strong_handle == 0u) {
        task.active = false;
        return 1;
    }
    const std::uintptr_t base = image_base();
    if (base == 0u || !exec_rva(kRvaTaskUnpin)) {
        task.active = false;
        return -1;
    }
    const std::uintptr_t at = resolve_strong(task.tls_slot, task.strong_handle);
    std::uint64_t q[8]{};
    if (at >= 0x10000u && read_bytes(at, q, sizeof(q))) {
        const auto status = static_cast<std::uint32_t>((q[2] >> 16u) & 0xFFu);
        if (status >= 5u) {
            (void)unpin_task(base, task.holder);
            task.active = false;
            return status == 5u ? 1 : -1;
        }
    }
    if (++task.frames >= task.max_frames) {
        // A still-running task must never be unpinned (corrupts the script heap): leave it pinned.
        task.active = false;
        return -1;
    }
    return 0;
}

// ---- outfits ---------------------------------------------------------------------------------------------

namespace {

constexpr std::uintptr_t kRvaOutfitCatalogCount = 0x0AB566BCu;
constexpr std::uintptr_t kRvaOutfitCatalogs     = 0x0AB566C0u;
constexpr std::uintptr_t kRvaOutfitPool         = 0x078A34D0u;
constexpr std::uint32_t kMaxOutfitItems = 256u;

struct RawOutfitCatalog {
    std::uintptr_t vtable;
    std::uint32_t capacity;
    std::uint32_t count;
    std::uintptr_t dense_array;
    std::uint32_t groups_n;
    std::uint32_t pad1c;
    std::uintptr_t groups;
    std::uint8_t ready;
    std::uint8_t pad29[7];
};
static_assert(sizeof(RawOutfitCatalog) == 0x30);

struct Category {
    std::uint32_t hash;
    int kind; // 1 clothing, 2 body
    const char* name;
};
constexpr Category kCategories[] = {
    {0xAC82AD6Bu, 1, "fullbody"},
    {0x20AAFA4Du, 1, "altfullbody"},
    {0x5E03C64Bu, 1, "proxyfullbody"},
    {0xE067789Fu, 1, "dress"},
    {0xF6DA9DB6u, 1, "altdress"},
    {0x98647411u, 1, "proxydress"},
    {0x596DBAB8u, 1, "costume"},
    {0x9C8E8332u, 1, "altcostume"},
    {0xA5314752u, 1, "proxycostume"},
    {0x1FA32872u, 1, "swimsuit"},
    {0x12E116B2u, 1, "altswimsuit"},
    {0xDBF778A1u, 1, "proxyswimsuit"},
    {0x9925C067u, 1, "hats"},
    {0x1D79B81Cu, 1, "althats"},
    {0xF9C3EB12u, 1, "proxyhats"},
    {0x119F1244u, 1, "helmets"},
    {0xFC12C26Eu, 1, "althelmets"},
    {0x6AA98185u, 1, "proxyhelmets"},
    {0xD49A5421u, 1, "shades"},
    {0xBE054C73u, 1, "altshades"},
    {0x1C1DD8CEu, 1, "proxyshades"},
    {0x7A4CDFC3u, 1, "goggles"},
    {0xBD36AE49u, 1, "altgoggles"},
    {0x3599A872u, 1, "proxygoggles"},
    {0x7505EF42u, 1, "masks"},
    {0xAD29236Eu, 1, "altmasks"},
    {0xD06BD5B2u, 1, "proxymasks"},
    {0xB8F8D0AEu, 1, "bandanas"},
    {0x2406AF37u, 1, "altbandanas"},
    {0x5519B61Au, 1, "proxybandanas"},
    {0x1B3E549Cu, 1, "shirts"},
    {0xD0C4E8D3u, 1, "altshirts"},
    {0xC4F25EB5u, 1, "proxyshirts"},
    {0xB7174333u, 1, "tshirts"},
    {0x2530336Du, 1, "alttshirts"},
    {0x1D36A415u, 1, "proxytshirts"},
    {0x3F50F104u, 1, "tanktops"},
    {0xCDC8E407u, 1, "alttanktops"},
    {0xC18815D6u, 1, "proxytanktops"},
    {0x690FFEE0u, 1, "sweatshirts"},
    {0x2CAA4535u, 1, "altsweatshirts"},
    {0x332E92D8u, 1, "proxysweatshirts"},
    {0x70D4BE6Au, 1, "hoodies"},
    {0x0818A780u, 1, "althoodies"},
    {0x7C3C43E7u, 1, "proxyhoodies"},
    {0x34596CE1u, 1, "basetops"},
    {0xB094E700u, 1, "altbasetops"},
    {0x05DCC7A8u, 1, "proxybasetops"},
    {0xA997270Cu, 1, "bras"},
    {0x05028601u, 1, "altbras"},
    {0xF8B760F6u, 1, "proxybras"},
    {0xB26E035Du, 1, "lingerie"},
    {0x156C4292u, 1, "altlingerie"},
    {0x8BE5B104u, 1, "proxylingerie"},
    {0xB82D0DBAu, 1, "jackets"},
    {0xAD664D61u, 1, "altjackets"},
    {0x53D302D9u, 1, "proxyjackets"},
    {0xE06D30CEu, 1, "coats"},
    {0xECE2D351u, 1, "altcoats"},
    {0x9DEBFCC2u, 1, "proxycoats"},
    {0x485EE834u, 1, "vests"},
    {0x52B16A2Eu, 1, "altvests"},
    {0x995B4F19u, 1, "proxyvests"},
    {0xAC641C9Au, 1, "gilets"},
    {0x69BE105Fu, 1, "altgilets"},
    {0x58FED40Cu, 1, "proxygilets"},
    {0x1D4C528Au, 1, "pants"},
    {0xC9A23663u, 1, "altpants"},
    {0xAED56539u, 1, "proxypants"},
    {0x917311A8u, 1, "shorts"},
    {0x49C12CE0u, 1, "altshorts"},
    {0xF5D208E9u, 1, "proxyshorts"},
    {0xA0E3AB7Fu, 1, "skirts"},
    {0xDAB87ACEu, 1, "altskirts"},
    {0xFC364CF7u, 1, "proxyskirts"},
    {0x4E347DC1u, 1, "basebottoms"},
    {0x6EDE472Eu, 1, "altbasebottoms"},
    {0x121D2B2Bu, 1, "proxybasebottoms"},
    {0x768BC00Au, 1, "undies"},
    {0x3E3E663Eu, 1, "altundies"},
    {0xC78A7E1Bu, 1, "proxyundies"},
    {0x777EC6EFu, 1, "boots"},
    {0x2393DFC8u, 1, "altboots"},
    {0xABDEF141u, 1, "proxyboots"},
    {0xD7C6BADDu, 1, "shoes"},
    {0xC694E875u, 1, "altshoes"},
    {0xF861E7CAu, 1, "proxyshoes"},
    {0x7B420F92u, 1, "socks"},
    {0x0F8C1911u, 1, "altsocks"},
    {0x6034E61Eu, 1, "proxysocks"},
    {0x8D150D40u, 1, "handbags"},
    {0xB699A081u, 1, "althandbags"},
    {0x5FA93914u, 1, "proxyhandbags"},
    {0xA0D27180u, 1, "backpacks"},
    {0x874E227Fu, 1, "altbackpacks"},
    {0x1C25FCFFu, 1, "proxybackpacks"},
    {0xB57E3AA1u, 1, "dufflebags"},
    {0x9B20585Au, 1, "altdufflebags"},
    {0x6A3525F3u, 1, "proxydufflebags"},
    {0xBC87A0F7u, 1, "slings"},
    {0xF8F6EA7Du, 1, "altslings"},
    {0xB6AA477Fu, 1, "proxyslings"},
    {0x36F78B53u, 1, "bagstraps"},
    {0x198C9A6Eu, 1, "altbagstraps"},
    {0xBB96160Du, 1, "proxybagstraps"},
    {0xEABE0032u, 1, "gloves"},
    {0xBF41715Du, 1, "altgloves"},
    {0x8947A41Cu, 1, "proxygloves"},
    {0xBCC9A791u, 1, "headphones"},
    {0xC721C2ABu, 1, "altheadphones"},
    {0x29972BF5u, 1, "proxyheadphones"},
    {0xF8BB65BEu, 1, "armortorso"},
    {0xD61925EEu, 1, "altarmortorso"},
    {0x67C09EC8u, 1, "proxyarmortorso"},
    {0x8E88BCDEu, 1, "armorleg"},
    {0xF31023B4u, 1, "altarmorleg"},
    {0xD8814344u, 1, "proxyarmorleg"},
    {0x23858DCEu, 1, "armorarm"},
    {0xDF42DDF8u, 1, "altarmorarm"},
    {0x12805080u, 1, "proxyarmorarm"},
    {0x284F1925u, 1, "necklaces"},
    {0xC9789984u, 1, "altnecklaces"},
    {0x357638EAu, 1, "proxynecklaces"},
    {0x5FC29285u, 1, "neckwear"},
    {0xFE75E818u, 1, "altneckwear"},
    {0xE55253E8u, 1, "proxyneckwear"},
    {0x7FE84E9Eu, 1, "watches"},
    {0xFA35111Fu, 1, "altwatches"},
    {0x5B72184Au, 1, "proxywatches"},
    {0xE42FA6F7u, 1, "bracelets"},
    {0xA268ACAAu, 1, "altbracelets"},
    {0x0CA89E78u, 1, "proxybracelets"},
    {0x7939AA29u, 1, "rings"},
    {0x804BC50Du, 1, "altrings"},
    {0x7B434C9Au, 1, "proxyrings"},
    {0xA6D134C6u, 1, "belts"},
    {0xB630098Eu, 1, "altbelts"},
    {0xB2DB83A5u, 1, "proxybelts"},
    {0x44ED15BFu, 1, "belt"},
    {0x98C94A52u, 1, "altbelt"},
    {0x1500848Fu, 1, "proxybelt"},
    {0x926E2995u, 1, "holsters"},
    {0xC2A0155Bu, 1, "altholsters"},
    {0xBADF078Au, 1, "proxyholsters"},
    {0xCA21928Eu, 1, "holster"},
    {0xAA2B5507u, 1, "altholster"},
    {0xD255EF4Cu, 1, "proxyholster"},
    {0x3F7F3587u, 1, "badges"},
    {0x35BC0933u, 1, "altbadges"},
    {0x3ABFC3EEu, 1, "proxybadges"},
    {0x31F606EBu, 1, "badge"},
    {0x7E87B916u, 1, "altbadge"},
    {0xC184A9B7u, 1, "proxybadge"},
    {0xBF8F7A45u, 1, "radios"},
    {0x94B89806u, 1, "altradios"},
    {0xEF7405F0u, 1, "proxyradios"},
    {0x1A5C8A82u, 1, "ties"},
    {0x93050C02u, 1, "altties"},
    {0x8DAC80AFu, 1, "proxyties"},
    {0x5374A87Eu, 1, "patches"},
    {0x98C1C4CEu, 1, "altpatches"},
    {0xAE0CADF3u, 1, "proxypatches"},
    {0x877A2CF7u, 1, "suspenders"},
    {0x81332D8Cu, 1, "altsuspenders"},
    {0x507C807Du, 1, "proxysuspenders"},
    {0xDAE98552u, 1, "utilitybelts"},
    {0x2759A58Bu, 1, "altutilitybelts"},
    {0x6E8D4267u, 1, "proxyutilitybelts"},
    {0x378AD10Cu, 2, "heads"},
    {0xC43CD230u, 2, "altheads"},
    {0x61326BC9u, 2, "proxyheads"},
    {0x84533F51u, 2, "head"},
    {0x9F031B46u, 2, "althead"},
    {0xFC0A51E5u, 2, "proxyhead"},
    {0x864B03AEu, 2, "hair"},
    {0x7C3689DCu, 2, "althair"},
    {0xDCEE8C18u, 2, "proxyhair"},
    {0x50B18577u, 2, "beards"},
    {0x22246880u, 2, "altbeards"},
    {0x5BE79B71u, 2, "proxybeards"},
    {0x44D2709Fu, 2, "beard"},
    {0xB84DB493u, 2, "altbeard"},
    {0x85DC8364u, 2, "proxybeard"},
    {0x0BFB10DDu, 2, "mustaches"},
    {0x40CC8B1Fu, 2, "altmustaches"},
    {0xBE78B613u, 2, "proxymustaches"},
    {0x1A19EE85u, 2, "mustache"},
    {0xC0B887C0u, 2, "altmustache"},
    {0x3A9EBB1Cu, 2, "proxymustache"},
    {0xD85AD968u, 2, "facialhair"},
    {0x18635BFFu, 2, "altfacialhair"},
    {0x5AABA776u, 2, "proxyfacialhair"},
    {0x195075E9u, 2, "facial_hair"},
    {0xA3764FE9u, 2, "altfacial_hair"},
    {0x52AC8527u, 2, "proxyfacial_hair"},
    {0x0EAF8BBEu, 2, "eyebrows"},
    {0xEC457413u, 2, "alteyebrows"},
    {0x0B190E6Fu, 2, "proxyeyebrows"},
    {0x7C50AD43u, 2, "brows"},
    {0x4C7B7860u, 2, "altbrows"},
    {0xEE2301D5u, 2, "proxybrows"},
    {0xEA24B45Eu, 2, "eyes"},
    {0x87BBF6B1u, 2, "alteyes"},
    {0x53A7715Fu, 2, "proxyeyes"},
    {0xDE72533Bu, 2, "eyelashes"},
    {0x9FA9B61Du, 2, "alteyelashes"},
    {0xDD786BF7u, 2, "proxyeyelashes"},
    {0x83A664E7u, 2, "lashes"},
    {0x57FE9D90u, 2, "altlashes"},
    {0xB8B2C0C9u, 2, "proxylashes"},
    {0x96EDAE5Cu, 2, "teeth"},
    {0x5CA211D2u, 2, "altteeth"},
    {0xC348277Eu, 2, "proxyteeth"},
    {0xD13F87E1u, 2, "grills"},
    {0xC9CBE4EDu, 2, "altgrills"},
    {0x6F9F0FD6u, 2, "proxygrills"},
    {0x40EBE4EBu, 2, "bodies"},
    {0x238B6C2Eu, 2, "altbodies"},
    {0x0DD56D28u, 2, "proxybodies"},
    {0x8C255AA8u, 2, "body"},
    {0x645FE902u, 2, "altbody"},
    {0x187B52D3u, 2, "proxybody"},
    {0x602915C5u, 2, "hands"},
    {0xE3EA8559u, 2, "althands"},
    {0xA0895A80u, 2, "proxyhands"},
    {0x1889D3B0u, 2, "feet"},
    {0x29D4A386u, 2, "altfeet"},
    {0x1569967Bu, 2, "proxyfeet"},
    {0x0980B953u, 2, "nails"},
    {0x29764055u, 2, "altnails"},
    {0x009F5CBEu, 2, "proxynails"},
    {0xCBAAACFFu, 2, "tattoos"},
    {0xC27385F0u, 2, "alttattoos"},
    {0x0D9ADC35u, 2, "proxytattoos"},
    {0x53A1EC2Cu, 2, "makeup"},
    {0x7874AF79u, 2, "altmakeup"},
    {0x3FB0B673u, 2, "proxymakeup"},
    {0x775184B7u, 2, "chesthair"},
    {0x49EE9212u, 2, "altchesthair"},
    {0xFB4967A8u, 2, "proxychesthair"},
    {0x1B2AE76Cu, 2, "piercings"},
    {0x0F334493u, 2, "altpiercings"},
    {0x4835F342u, 2, "proxypiercings"},
    {0x8AC80303u, 2, "earrings"},
    {0xB37E0058u, 2, "altearrings"},
    {0xF88099C0u, 2, "proxyearrings"},
    {0xE4AC7830u, 2, "skin"},
    {0x654D9D0Cu, 2, "altskin"},
    {0x027684E7u, 2, "proxyskin"},
    {0x83BC550Au, 2, "haircolor"},
    {0x37AD23DBu, 2, "althaircolor"},
    {0x02CE73DCu, 2, "proxyhaircolor"},
    {0x23FFEE16u, 2, "hair_color"},
    {0x3669BD6Au, 2, "althair_color"},
    {0xBD92BE42u, 2, "proxyhair_color"},
    {0x435C1AA9u, 2, "beardcolor"},
    {0xCCCC0945u, 2, "altbeardcolor"},
    {0x01C2486Du, 2, "proxybeardcolor"},
    {0xD1819331u, 2, "browcolor"},
    {0x03B30925u, 2, "altbrowcolor"},
    {0x189C8173u, 2, "proxybrowcolor"},
    {0x9B8BCF80u, 2, "scars"},
    {0x9A3332BAu, 2, "altscars"},
    {0x85B038F1u, 2, "proxyscars"},
    {0xFC00606Fu, 2, "freckles"},
    {0x115E2BBFu, 2, "altfreckles"},
    {0x257A2F00u, 2, "proxyfreckles"},
    {0x129C4311u, 2, "stubble"},
    {0x52E3CAA6u, 2, "altstubble"},
    {0xF1875150u, 2, "proxystubble"},
    {0x47F5AEA8u, 2, "goatees"},
    {0xCD2BF30Eu, 2, "altgoatees"},
    {0x68A0437Fu, 2, "proxygoatees"},
    {0x87320C84u, 2, "sideburns"},
    {0xD962684Cu, 2, "altsideburns"},
    {0x1414113Eu, 2, "proxysideburns"},
};

// Walks the item catalogs once and fills in the category of every item in the list.
void fill_categories(std::uintptr_t base, std::vector<OutfitItem>& items) noexcept
{
    std::uint32_t n = 0u;
    std::uintptr_t cats = 0u;
    if (!read_val(base + kRvaOutfitCatalogCount, n) || n == 0u || n > 4u ||
        !read_val(base + kRvaOutfitCatalogs, cats) || cats < 0x10000u)
        return;
    RegionCache groups_rc{}, items_rc{};
    for (std::uint32_t b = 0u; b < n; ++b) {
        RawOutfitCatalog cat{};
        if (!read_val(cats + static_cast<std::uintptr_t>(b) * sizeof(cat), cat) || cat.ready != 1u ||
            cat.groups < 0x10000u || cat.dense_array < 0x10000u || cat.groups_n == 0u || cat.groups_n > 65536u)
            continue;
        for (std::uint32_t g = 0u; g < cat.groups_n; ++g) {
            std::uint8_t raw[0xD0]{};
            if (!read_cached(cat.groups + static_cast<std::uintptr_t>(g) * 0xD0u, raw, sizeof(raw), groups_rc)) break;
            for (std::uint32_t s = 0u; s < 16u; ++s) {
                if (raw[s] >= 0x80u) continue;
                std::uint32_t hash = 0u, dense = 0u;
                std::memcpy(&hash, raw + 0x10u + s * 12u, 4u);
                std::memcpy(&dense, raw + 0x14u + s * 12u, 4u);
                if (hash == 0u || dense >= cat.count) continue;
                for (OutfitItem& it : items) {
                    if (it.item != hash || it.slot != 0u) continue;
                    std::uint8_t rec[0x40]{};
                    if (!read_cached(cat.dense_array + static_cast<std::uintptr_t>(dense) * 0x58u, rec, sizeof(rec), items_rc))
                        continue;
                    std::uintptr_t tag_ptr = 0u;
                    std::uint16_t tag_n = 0u;
                    std::memcpy(&it.slot, rec + 0x18u, 4u);
                    std::memcpy(&tag_ptr, rec + 0x30u, 8u);
                    std::memcpy(&tag_n, rec + 0x38u, 2u);
                    for (std::uint32_t k = 0u; k < tag_n && k < 8u; ++k) {
                        std::uint32_t tag = 0u;
                        if (read_val(tag_ptr + static_cast<std::uintptr_t>(k) * 0x18u, tag) && tag != 0u)
                            it.tags[it.tag_count++] = tag;
                    }
                }
            }
        }
    }
}

} // namespace

bool read_outfit(std::uint32_t collection, std::vector<OutfitItem>& out) noexcept
{
    out.clear();
    const std::uintptr_t base = image_base();
    if (base == 0u || (collection & 0xFFFFu) == 0xFFFFu) return false;
    std::uint32_t pool_n = 0u;
    const std::uint32_t index = collection & 0xFFFFu;
    if (!read_val(base + kRvaOutfitPool + 4u, pool_n) || pool_n == 0u || pool_n > 4096u || index >= pool_n) return false;
    const std::uintptr_t entry = base + kRvaOutfitPool + 8u + static_cast<std::uintptr_t>(index) * 0x80u;
    std::uint16_t gen = 0u;
    std::uint8_t ready = 0u;
    std::uint32_t count = 0u;
    std::uintptr_t pairs = 0u;
    if (!read_val(entry + 0x78u, gen) || gen != static_cast<std::uint16_t>(collection >> 16) ||
        !read_val(entry + 0x7Bu, ready) || ready != 1u || !read_val(entry + 0x4Cu, count) ||
        !read_val(entry + 0x50u, pairs) || count > kMaxOutfitItems)
        return false;
    try {
        for (std::uint32_t i = 0u; i < count; ++i) {
            std::uint32_t pair[2]{};
            if (!read_val(pairs + static_cast<std::uintptr_t>(i) * 8u, pair)) return false;
            if (pair[0] == 0u) continue;
            OutfitItem it{};
            it.item = pair[0];
            it.variant = pair[1];
            out.push_back(it);
        }
    } catch (...) {
        return false;
    }
    fill_categories(base, out);
    return true;
}

bool read_outfit_record(std::uint32_t collection, std::uint8_t (&out)[0x80]) noexcept
{
    const std::uintptr_t base = image_base();
    const std::uint32_t index = collection & 0xFFFFu;
    std::uint32_t pool_n = 0u;
    if (base == 0u || !read_val(base + kRvaOutfitPool + 4u, pool_n) || pool_n > 4096u || index >= pool_n) return false;
    return read_bytes(base + kRvaOutfitPool + 8u + static_cast<std::uintptr_t>(index) * 0x80u, out, sizeof(out));
}

Kind category_kind(std::uint32_t hash, const char** name) noexcept
{
    for (const Category& c : kCategories) {
        if (c.hash == hash) {
            *name = c.name;
            return c.kind == 1 ? Kind::Clothing : Kind::Body;
        }
    }
    return Kind::Unknown;
}

Kind item_kind(const OutfitItem& item, const char** name) noexcept
{
    *name = "";
    if (const Kind k = category_kind(item.slot, name); k != Kind::Unknown) return k;
    for (std::uint32_t i = 0u; i < item.tag_count; ++i)
        if (const Kind k = category_kind(item.tags[i], name); k != Kind::Unknown) return k;
    return Kind::Unknown;
}

} // namespace ln
