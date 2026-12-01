#ifndef UPKEEP_CORE_H
#define UPKEEP_CORE_H

#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct BrewSearchIndex BrewSearchIndex;
typedef struct BrewSearchCancellation BrewSearchCancellation;

typedef struct {
    uint32_t index;
    uint32_t score;
} UpkeepMatch;

typedef struct {
    char name[256];
    char bundle_id[256];
    char path[1024];
    uint64_t app_size_bytes;
} UpkeepAppRecord;

/// Creates a new in-memory nucleo fuzzy search index for Homebrew packages.
BrewSearchIndex *upkeep_brew_index_new(void);

/// Frees a BrewSearchIndex instance.
void upkeep_brew_index_free(BrewSearchIndex *ptr);

/// Evicts all indexed packages from RAM immediately (releasing slab memory back to the OS).
void upkeep_brew_index_clear(BrewSearchIndex *ptr);

/// Returns the number of indexed packages currently loaded.
uint32_t upkeep_brew_index_count(const BrewSearchIndex *ptr);

/// Loads a JSON array of BrewPackage objects into the index. Returns count loaded.
uint32_t upkeep_brew_index_load_json(BrewSearchIndex *ptr, const char *json_utf8);

/// Streaming raw-file loader for Homebrew formula.json and cask.json on disk.
/// Streams directly into a contiguous byte slab without loading raw JSON into Swift RAM.
uint32_t upkeep_brew_index_load_api_files(
    BrewSearchIndex *ptr,
    const char *formulae_path_utf8,
    const char *casks_path_utf8,
    const char *prefix_utf8
);

/// Zero-copy raw byte slice loader for Homebrew formula.json and cask.json arrays,
/// merging installed/pinned/outdated state from the local Homebrew prefix in parallel.
uint32_t upkeep_brew_index_load_api_bytes(
    BrewSearchIndex *ptr,
    const uint8_t *formulae_bytes,
    size_t formulae_len,
    const uint8_t *casks_bytes,
    size_t casks_len,
    const char *prefix_utf8
);

/// Loads Homebrew official formula.json and cask.json C strings into the index,
/// merging installed/pinned/outdated state from the local Homebrew prefix. Returns count loaded.
uint32_t upkeep_brew_index_load_api_json(
    BrewSearchIndex *ptr,
    const char *formulae_json_utf8,
    const char *casks_json_utf8,
    const char *prefix_utf8
);

/// Loads a compact binary Homebrew catalog cache from disk (<5ms) and merges local Cellar/Caskroom state in parallel.
/// Returns the number of indexed packages loaded, or 0 if the cache is missing/corrupt/outdated.
uint32_t upkeep_brew_index_load_binary_cache(
    BrewSearchIndex *ptr,
    const char *cache_path_utf8,
    const char *prefix_utf8
);

/// Persists the current Homebrew catalog index to a compact binary cache file atomically.
bool upkeep_brew_index_save_binary_cache(
    const BrewSearchIndex *ptr,
    const char *cache_path_utf8
);

/// Refreshes only local Cellar/Caskroom/pinned state in-place (~5ms) without re-parsing API JSON.
/// Returns the number of installed packages found.
uint32_t upkeep_brew_index_refresh_local(
    BrewSearchIndex *ptr,
    const char *prefix_utf8
);

/// Returns all installed packages from the merged API + local index as JSON (sorted by name).
char *upkeep_brew_index_installed_json(const BrewSearchIndex *ptr);

/// Fast parallel native macOS user cache scanner using getattrlistbulk + Rayon (~50-150ms).
/// Returns a newly allocated JSON payload with total_bytes and sorted cache items.
char *upkeep_scan_caches_json(void);

/// Comprehensive Mole-parity native macOS Cleaner dry-run scanner using parallel getattrlistbulk sizing.
/// Returns a newly allocated JSON payload with grouped categories, holdbacks, and scan_duration_ms.
char *upkeep_scan_cleaner_json(void);

/// Safe parallel Rust Cleaner executor with strict path allowlist, symlink, and protected-path guards.
/// `paths_json_utf8` is a JSON array of absolute path strings.
char *upkeep_clean_paths_json(const char *paths_json_utf8, bool dry_run);

/// Searches the index with parallel nucleo fuzzy matching. Returns a newly allocated JSON string.
/// Filter mode: -1 = all, 0 = formulae only, 1 = casks only.
char *upkeep_brew_index_search_json(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    uint32_t limit,
    int32_t filter_mode
);

/// Scoped search with optional installed_only filtering (eliminates separate local index).
/// Filter mode: -1 = all, 0 = formulae only, 1 = casks only.
char *upkeep_brew_index_search_scoped_json(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    uint32_t limit,
    int32_t filter_mode,
    bool installed_only
);

// The caller must keep the token alive until the search and any cancel call return.
BrewSearchCancellation *upkeep_brew_search_cancellation_new(void);
void upkeep_brew_search_cancel(const BrewSearchCancellation *token);
void upkeep_brew_search_cancellation_free(BrewSearchCancellation *token);
char *upkeep_brew_index_search_cancellable_json(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    uint32_t limit,
    int32_t filter_mode,
    bool installed_only,
    const BrewSearchCancellation *token
);

/// Zero-allocation parallel search: writes top matches into caller-allocated UpkeepMatch array.
/// Returns number of matches written.
uint32_t upkeep_brew_index_search_fast(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    int32_t filter_mode,
    UpkeepMatch *out_matches,
    uint32_t capacity
);

/// Single-pair nucleo fuzzy score (thread-local Matcher). Returns -1 when there is no match.
int32_t upkeep_fuzzy_score(const char *query_utf8, const char *candidate_utf8);

/// Phase 1 instant parallel scan of /Applications and ~/Applications (metadata + bundle ID only).
uint32_t upkeep_scan_applications_metadata(
    UpkeepAppRecord *out_apps,
    uint32_t capacity
);

/// App metadata as JSON, including full paths and bundle identifiers.
char *upkeep_scan_applications_metadata_json(void);

/// Full parallel scan of /Applications and ~/Applications using Rayon + macOS getattrlistbulk.
uint32_t upkeep_scan_applications(
    UpkeepAppRecord *out_apps,
    uint32_t capacity
);

/// Computes APFS-accurate physical disk usage for a single file or directory path.
uint64_t upkeep_calculate_path_size(const char *path_utf8);

/// Computes sizes in path order using the same APFS walker as the single-path function.
bool upkeep_calculate_path_sizes(const char *const *paths, uint64_t *sizes, size_t count);

/// Parallel Uninstaller inspector: discovers ~/Library leftovers with APFS sizes
/// and matches Homebrew Caskroom tokens. Returns newly allocated JSON string.
char *upkeep_inspect_app_uninstall_json(
    const char *app_name_utf8,
    const char *bundle_id_utf8,
    const char *app_path_utf8,
    const char *brew_prefix_utf8
);

/// Parallel scan of Homebrew Cellar, Caskroom, and pinned kegs on disk.
/// Returns a newly allocated JSON array of installed packages.
char *upkeep_scan_brew_dirs_json(const char *prefix_utf8);

/// Strips ANSI escape codes from CLI output. Returns newly allocated UTF-8 string.
char *upkeep_strip_ansi(const char *raw_utf8);

/// SIMD-accelerated ASCII check.
bool upkeep_is_ascii(const char *raw_utf8, uint32_t len);

/// Parses `mo clean` / `mo clean --dry-run` output (Mole 1.73+) into JSON summary.
char *upkeep_parse_mole_clean_json(const char *raw_utf8, bool is_dry_run);

typedef struct {
    uint8_t *ptr;
    size_t len;
    size_t cap;
} UpkeepBinaryBuffer;

/// Returns all installed packages in a packed binary buffer (zero JSON overhead).
UpkeepBinaryBuffer upkeep_brew_index_installed_bin(const BrewSearchIndex *ptr);

/// Cancellable search returning packed binary buffer (zero JSON overhead).
/// Filter mode: -1 = all, 0 = formulae only, 1 = casks only.
UpkeepBinaryBuffer upkeep_brew_index_search_cancellable_bin(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    uint32_t limit,
    int32_t filter_mode,
    bool installed_only,
    const BrewSearchCancellation *token
);

/// Zero-JSON packed binary FFI for Cleaner dry-run scan.
UpkeepBinaryBuffer upkeep_scan_cleaner_bin(void);

/// Zero-JSON packed binary FFI for Uninstaller app inspection.
UpkeepBinaryBuffer upkeep_inspect_app_uninstall_bin(
    const char *app_name_utf8,
    const char *bundle_id_utf8,
    const char *app_path_utf8,
    const char *brew_prefix_utf8
);

/// Persistent APFS directory-size cache backed by passive FSEventStream invalidation.
uint32_t upkeep_size_cache_load(const char *cache_path_utf8);
bool upkeep_size_cache_save(const char *cache_path_utf8);
void upkeep_size_cache_set_fsevents_active(bool active);
void upkeep_size_cache_invalidate_prefix(const char *path_utf8);
void upkeep_size_cache_clear(void);

/// Frees a binary buffer returned by upkeep_*_bin functions.
void upkeep_buffer_free(UpkeepBinaryBuffer buf);

/// Frees any string returned by upkeep_* functions.
void upkeep_string_free(char *s);

#ifdef __cplusplus
}
#endif

#endif /* UPKEEP_CORE_H */
