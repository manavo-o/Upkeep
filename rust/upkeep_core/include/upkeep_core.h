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

BrewSearchIndex *upkeep_brew_index_new(void);

void upkeep_brew_index_free(BrewSearchIndex *ptr);

void upkeep_brew_index_clear(BrewSearchIndex *ptr);

uint32_t upkeep_brew_index_count(const BrewSearchIndex *ptr);

uint32_t upkeep_brew_index_load_json(BrewSearchIndex *ptr, const char *json_utf8);

uint32_t upkeep_brew_index_load_api_files(
    BrewSearchIndex *ptr,
    const char *formulae_path_utf8,
    const char *casks_path_utf8,
    const char *prefix_utf8
);

uint32_t upkeep_brew_index_load_api_bytes(
    BrewSearchIndex *ptr,
    const uint8_t *formulae_bytes,
    size_t formulae_len,
    const uint8_t *casks_bytes,
    size_t casks_len,
    const char *prefix_utf8
);

uint32_t upkeep_brew_index_load_api_json(
    BrewSearchIndex *ptr,
    const char *formulae_json_utf8,
    const char *casks_json_utf8,
    const char *prefix_utf8
);

uint32_t upkeep_brew_index_load_binary_cache(
    BrewSearchIndex *ptr,
    const char *cache_path_utf8,
    const char *prefix_utf8
);

bool upkeep_brew_index_save_binary_cache(
    const BrewSearchIndex *ptr,
    const char *cache_path_utf8
);

uint32_t upkeep_brew_index_refresh_local(
    BrewSearchIndex *ptr,
    const char *prefix_utf8
);

char *upkeep_brew_index_installed_json(const BrewSearchIndex *ptr);

char *upkeep_scan_caches_json(void);

char *upkeep_scan_cleaner_json(void);

char *upkeep_clean_paths_json(const char *paths_json_utf8, bool dry_run);

char *upkeep_brew_index_search_json(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    uint32_t limit,
    int32_t filter_mode
);

char *upkeep_brew_index_search_scoped_json(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    uint32_t limit,
    int32_t filter_mode,
    bool installed_only
);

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

uint32_t upkeep_brew_index_search_fast(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    int32_t filter_mode,
    UpkeepMatch *out_matches,
    uint32_t capacity
);

int32_t upkeep_fuzzy_score(const char *query_utf8, const char *candidate_utf8);

uint32_t upkeep_scan_applications_metadata(
    UpkeepAppRecord *out_apps,
    uint32_t capacity
);

char *upkeep_scan_applications_metadata_json(void);

uint32_t upkeep_scan_applications(
    UpkeepAppRecord *out_apps,
    uint32_t capacity
);

uint64_t upkeep_calculate_path_size(const char *path_utf8);

bool upkeep_calculate_path_sizes(const char *const *paths, uint64_t *sizes, size_t count);

char *upkeep_inspect_app_uninstall_json(
    const char *app_name_utf8,
    const char *bundle_id_utf8,
    const char *app_path_utf8,
    const char *brew_prefix_utf8
);

char *upkeep_scan_brew_dirs_json(const char *prefix_utf8);

char *upkeep_strip_ansi(const char *raw_utf8);

bool upkeep_is_ascii(const char *raw_utf8, uint32_t len);

char *upkeep_parse_mole_clean_json(const char *raw_utf8, bool is_dry_run);

typedef struct {
    uint8_t *ptr;
    size_t len;
    size_t cap;
} UpkeepBinaryBuffer;

UpkeepBinaryBuffer upkeep_brew_index_installed_bin(const BrewSearchIndex *ptr);

UpkeepBinaryBuffer upkeep_brew_index_search_cancellable_bin(
    const BrewSearchIndex *ptr,
    const char *query_utf8,
    uint32_t limit,
    int32_t filter_mode,
    bool installed_only,
    const BrewSearchCancellation *token
);

UpkeepBinaryBuffer upkeep_scan_cleaner_bin(void);

UpkeepBinaryBuffer upkeep_inspect_app_uninstall_bin(
    const char *app_name_utf8,
    const char *bundle_id_utf8,
    const char *app_path_utf8,
    const char *brew_prefix_utf8
);

uint32_t upkeep_size_cache_load(const char *cache_path_utf8);
bool upkeep_size_cache_save(const char *cache_path_utf8);
void upkeep_size_cache_set_fsevents_active(bool active);
void upkeep_size_cache_invalidate_prefix(const char *path_utf8);
void upkeep_size_cache_clear(void);

void upkeep_buffer_free(UpkeepBinaryBuffer buf);

void upkeep_string_free(char *s);

#ifdef __cplusplus
}
#endif

#endif
