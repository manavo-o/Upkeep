use crate::{crc32_ieee, cstr_to_str};
use std::collections::HashMap;
use std::fs;
use std::os::raw::c_char;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{OnceLock, RwLock};

const SIZE_CACHE_MAGIC: &[u8; 4] = b"UKSC";
const SIZE_CACHE_VERSION: u32 = 1;
const SIZE_CACHE_HEADER_LEN: usize = 16;

static FSEVENTS_ACTIVE: AtomicBool = AtomicBool::new(false);
static SIZE_CACHE: OnceLock<RwLock<PathSizeCache>> = OnceLock::new();

#[derive(Clone)]
struct CachedSizeEntry {
    dev: u64,
    ino: u64,
    mtime_sec: i64,
    mtime_nsec: i64,
    size_bytes: u64,
    path: String,
}

#[derive(Default)]
struct PathSizeCache {
    by_dev_ino: HashMap<(u64, u64), CachedSizeEntry>,
    dirty: bool,
}

fn cache() -> &'static RwLock<PathSizeCache> {
    SIZE_CACHE.get_or_init(|| RwLock::new(PathSizeCache::default()))
}

#[inline]
pub(crate) fn is_fsevents_active() -> bool {
    FSEVENTS_ACTIVE.load(Ordering::Acquire)
}

/// Looks up a cached APFS physical size when passive `FSEventStream` invalidation is active
/// and the directory's `(dev, ino, mtime)` still matches.
pub(crate) fn lookup(path: &Path) -> Option<u64> {
    if !is_fsevents_active() {
        return None;
    }
    let meta = fs::symlink_metadata(path).ok()?;
    if meta.file_type().is_symlink() || !meta.is_dir() {
        return None;
    }
    let key = (meta.dev(), meta.ino());
    let guard = cache().read().ok()?;
    let entry = guard.by_dev_ino.get(&key)?;
    if entry.mtime_sec == meta.mtime() && entry.mtime_nsec == meta.mtime_nsec() {
        Some(entry.size_bytes)
    } else {
        None
    }
}

/// Stores a freshly computed APFS directory size in the cache when `FSEventStream` is active.
pub(crate) fn store(path: &Path, size_bytes: u64) {
    if !is_fsevents_active() {
        return;
    }
    let Ok(meta) = fs::symlink_metadata(path) else {
        return;
    };
    if meta.file_type().is_symlink() || !meta.is_dir() {
        return;
    }
    let key = (meta.dev(), meta.ino());
    let path_str = path.to_string_lossy().into_owned();
    if let Ok(mut guard) = cache().write() {
        guard.by_dev_ino.insert(
            key,
            CachedSizeEntry {
                dev: meta.dev(),
                ino: meta.ino(),
                mtime_sec: meta.mtime(),
                mtime_nsec: meta.mtime_nsec(),
                size_bytes,
                path: path_str,
            },
        );
        guard.dirty = true;
    }
}

/// Invalidates any cached directory that is an ancestor or descendant of `changed_path`.
pub(crate) fn invalidate_prefix(changed_path: &str) {
    let trimmed = changed_path.trim_end_matches('/');
    if trimmed.is_empty() {
        return;
    }
    if let Ok(mut guard) = cache().write() {
        let before = guard.by_dev_ino.len();
        guard.by_dev_ino.retain(|_, entry| {
            let p = entry.path.trim_end_matches('/');
            // Evict if `p` is equal to, an ancestor of, or a descendant of `trimmed`.
            let p_is_ancestor = trimmed.len() >= p.len()
                && trimmed.starts_with(p)
                && (trimmed.len() == p.len() || trimmed.as_bytes()[p.len()] == b'/');
            let p_is_descendant = p.len() > trimmed.len()
                && p.starts_with(trimmed)
                && p.as_bytes()[trimmed.len()] == b'/';
            !(p_is_ancestor || p_is_descendant)
        });
        if guard.by_dev_ino.len() != before {
            guard.dirty = true;
        }
    }
}

pub(crate) fn load_from_disk(cache_path: &Path) -> u32 {
    let Ok(data) = fs::read(cache_path) else {
        return 0;
    };
    if data.len() < SIZE_CACHE_HEADER_LEN || &data[0..4] != SIZE_CACHE_MAGIC {
        return 0;
    }
    let version = u32::from_le_bytes(data[4..8].try_into().unwrap());
    if version != SIZE_CACHE_VERSION {
        return 0;
    }
    let count = u32::from_le_bytes(data[8..12].try_into().unwrap()) as usize;
    let expected_crc = u32::from_le_bytes(data[12..16].try_into().unwrap());
    if crc32_ieee(&data[SIZE_CACHE_HEADER_LEN..]) != expected_crc {
        return 0;
    }

    let mut cursor = SIZE_CACHE_HEADER_LEN;
    let mut map = HashMap::with_capacity(count);
    for _ in 0..count {
        if cursor + 42 > data.len() {
            return 0;
        }
        let dev = u64::from_le_bytes(data[cursor..cursor + 8].try_into().unwrap());
        let ino = u64::from_le_bytes(data[cursor + 8..cursor + 16].try_into().unwrap());
        let mtime_sec = i64::from_le_bytes(data[cursor + 16..cursor + 24].try_into().unwrap());
        let mtime_nsec = i64::from_le_bytes(data[cursor + 24..cursor + 32].try_into().unwrap());
        let size_bytes = u64::from_le_bytes(data[cursor + 32..cursor + 40].try_into().unwrap());
        let path_len = u16::from_le_bytes(data[cursor + 40..cursor + 42].try_into().unwrap()) as usize;
        cursor += 42;
        if cursor + path_len > data.len() {
            return 0;
        }
        let Ok(path) = std::str::from_utf8(&data[cursor..cursor + path_len]) else {
            return 0;
        };
        cursor += path_len;
        map.insert(
            (dev, ino),
            CachedSizeEntry {
                dev,
                ino,
                mtime_sec,
                mtime_nsec,
                size_bytes,
                path: path.to_string(),
            },
        );
    }

    let loaded = map.len() as u32;
    if let Ok(mut guard) = cache().write() {
        guard.by_dev_ino = map;
        guard.dirty = false;
    }
    loaded
}

pub(crate) fn save_to_disk(cache_path: &Path) -> bool {
    let entries: Vec<CachedSizeEntry> = {
        let Ok(mut guard) = cache().write() else {
            return false;
        };
        if !guard.dirty && cache_path.exists() {
            return true;
        }
        guard.dirty = false;
        guard.by_dev_ino.values().cloned().collect()
    };

    let mut buf = Vec::with_capacity(SIZE_CACHE_HEADER_LEN + entries.len() * 96);
    buf.resize(SIZE_CACHE_HEADER_LEN, 0);
    for e in &entries {
        let pb = e.path.as_bytes();
        let plen = pb.len().min(u16::MAX as usize);
        buf.extend_from_slice(&e.dev.to_le_bytes());
        buf.extend_from_slice(&e.ino.to_le_bytes());
        buf.extend_from_slice(&e.mtime_sec.to_le_bytes());
        buf.extend_from_slice(&e.mtime_nsec.to_le_bytes());
        buf.extend_from_slice(&e.size_bytes.to_le_bytes());
        buf.extend_from_slice(&(plen as u16).to_le_bytes());
        buf.extend_from_slice(&pb[..plen]);
    }
    let crc = crc32_ieee(&buf[SIZE_CACHE_HEADER_LEN..]);
    buf[0..4].copy_from_slice(SIZE_CACHE_MAGIC);
    buf[4..8].copy_from_slice(&SIZE_CACHE_VERSION.to_le_bytes());
    buf[8..12].copy_from_slice(&(entries.len() as u32).to_le_bytes());
    buf[12..16].copy_from_slice(&crc.to_le_bytes());

    if let Some(parent) = cache_path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let tmp = cache_path.with_extension("bin.tmp");
    if fs::write(&tmp, &buf).is_err() {
        return false;
    }
    fs::rename(&tmp, cache_path).is_ok()
}

// MARK: - C-ABI Exports

#[no_mangle]
pub extern "C" fn upkeep_size_cache_load(cache_path_utf8: *const c_char) -> u32 {
    let path = cstr_to_str(cache_path_utf8);
    if path.is_empty() {
        return 0;
    }
    load_from_disk(Path::new(path))
}

#[no_mangle]
pub extern "C" fn upkeep_size_cache_save(cache_path_utf8: *const c_char) -> bool {
    let path = cstr_to_str(cache_path_utf8);
    if path.is_empty() {
        return false;
    }
    save_to_disk(Path::new(path))
}

#[no_mangle]
pub extern "C" fn upkeep_size_cache_set_fsevents_active(active: bool) {
    FSEVENTS_ACTIVE.store(active, Ordering::Release);
}

#[no_mangle]
pub extern "C" fn upkeep_size_cache_invalidate_prefix(path_utf8: *const c_char) {
    let path = cstr_to_str(path_utf8);
    invalidate_prefix(path);
}

#[no_mangle]
pub extern "C" fn upkeep_size_cache_clear() {
    if let Ok(mut guard) = cache().write() {
        guard.by_dev_ino.clear();
        guard.dirty = true;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn size_cache_roundtrip_and_ancestor_invalidation() {
        let root = std::env::temp_dir().join(format!("upkeep_size_cache_test_{}", std::process::id()));
        let sub = root.join("child");
        let _ = fs::remove_dir_all(&root);
        fs::create_dir_all(&sub).unwrap();
        let cache_file = root.join("apfs_size_cache.bin");

        upkeep_size_cache_clear();
        upkeep_size_cache_set_fsevents_active(true);

        store(&sub, 123_456);
        assert_eq!(lookup(&sub), Some(123_456));
        assert!(save_to_disk(&cache_file));

        upkeep_size_cache_clear();
        assert_eq!(lookup(&sub), None);
        assert_eq!(load_from_disk(&cache_file), 1);
        assert_eq!(lookup(&sub), Some(123_456));

        // Modifying a nested file invalidates its cached ancestor directory
        let nested = sub.join("Contents/Info.plist");
        invalidate_prefix(nested.to_str().unwrap());
        assert_eq!(lookup(&sub), None);

        upkeep_size_cache_set_fsevents_active(false);
        let _ = fs::remove_dir_all(&root);
    }
}
