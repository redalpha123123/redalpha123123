// Minimal subset of the game-side helpers needed to hand an item (weapon) to a ped.
// The approach (script task token + async give native + strong-handle polling) is the one vise-menu uses
// for its weapon menu; ported here so our own plugin can do it for any ped, not only the player.
// Credits: VISE (MIT, letilav0), ACDevkit/Kerosene (MIT). Game build: GTA VI 1.0.2.1 (Xbox/scarlett image).
#pragma once

#include <vise.hpp>

#include <cstdint>
#include <vector>

namespace ln {

struct GiveTask {
    bool active = false;
    std::uint64_t holder[4]{};
    std::uint32_t strong_handle = 0u;
    std::int32_t tls_slot = -1;
    std::int32_t frames = 0;
    std::int32_t max_frames = 90;
};

enum class Fit : std::uint64_t {
    Keep       = 0ULL,
    SwapDrop   = 1ULL | (1ULL << 32u),
    SwapRemove = 1ULL | (2ULL << 32u),
    Store      = 2ULL,
};

// true when the game image matches the verified build and the pin/unpin helpers are executable.
[[nodiscard]] bool game_ready() noexcept;

enum class Submit { Ok, Retry, Failed };

// Submit the async give-item native. Retry = the script task token is not found yet (cold scan resumes next tick).
[[nodiscard]] Submit submit_give(const vise::Host& host, vise::NativeHandle ped, std::uint32_t item_hash,
                                 int count, Fit fit, GiveTask& out, const char** reason) noexcept;

// Direct inventory transaction (vise-menu's second route). true = the game took the request; the weapon appears a moment later.
[[nodiscard]] bool submit_acquire(vise::NativeHandle ped, std::uint32_t weapon_key, std::uint32_t ammo, std::uint32_t slot,
                                  std::uint32_t& out_res) noexcept;

// 0 = still running, 1 = finished ok, -1 = failed/refused/timed out
[[nodiscard]] int poll_give(GiveTask& task) noexcept;

// ---- outfits (read-only views of the game's data; layouts from VISE docs/re-deep/wardrobe-ped-models-1.0.2.1.md) ----

struct OutfitItem {
    std::uint32_t item = 0u;
    std::uint32_t variant = 0u;
    std::uint32_t slot = 0u;       // category hash (joaat of "shirts", "hair", ...), 0 = not in the catalog
    std::uint32_t tags[8]{};       // further category hashes
    std::uint32_t tag_count = 0u;
};

// The items of a live outfit collection, categories filled in. False when the handle or the layout does not check out.
[[nodiscard]] bool read_outfit(std::uint32_t collection, std::vector<OutfitItem>& out) noexcept;

// The raw 0x80-byte record of a collection, for analysis.
[[nodiscard]] bool read_outfit_record(std::uint32_t collection, std::uint8_t (&out)[0x80]) noexcept;

enum class Kind { Unknown, Clothing, Body };
// Clothing / body part by category name; name is "" when the hash is not in our list.
[[nodiscard]] Kind category_kind(std::uint32_t hash, const char** name) noexcept;
[[nodiscard]] Kind item_kind(const OutfitItem& item, const char** name) noexcept;

} // namespace ln
