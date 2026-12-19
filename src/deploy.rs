//! Deployment is deliberately separate from editing offline profiles. The caller
//! supplies the trusted game path; user-facing names never become arbitrary paths.
use crate::{
    Error, Result,
    config::{self, Snapshot},
    edit, guard, store,
};
use std::{
    fs::{self, File, Permissions},
    io::{self, Read, Write},
    path::{Component, Path, PathBuf},
    time::{SystemTime, UNIX_EPOCH},
};

fn unsafe_path(path: &Path) -> Error {
    Error(
        "UNSAFE_PATH",
        format!("不接受重定向或非普通路径：{}", path.display()),
    )
}

fn redirected(meta: &fs::Metadata) -> bool {
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        meta.file_attributes() & 0x400 != 0 // FILE_ATTRIBUTE_REPARSE_POINT, including junctions
    }
    #[cfg(not(windows))]
    {
        meta.is_symlink()
    }
}

// Check existing ancestors before creating any missing directory.
fn check_dir(path: &Path) -> Result<()> {
    if path.components().any(|c| c == Component::ParentDir) {
        return Err(unsafe_path(path));
    }
    for dir in path.ancestors().filter(|d| !d.as_os_str().is_empty()) {
        // The prefix by itself (e.g. C:) is drive-relative, not a directory ancestor.
        if matches!(dir.components().next_back(), Some(Component::Prefix(_))) {
            continue;
        }
        match dir.symlink_metadata() {
            Ok(m) if !m.is_dir() || redirected(&m) => return Err(unsafe_path(dir)),
            Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e.into()),
            _ => {}
        }
    }
    Ok(())
}

fn regular(path: &Path) -> Result<Permissions> {
    check_dir(path.parent().ok_or_else(|| unsafe_path(path))?)?;
    let meta = path.symlink_metadata()?;
    if !meta.is_file() || redirected(&meta) {
        return Err(unsafe_path(path));
    }
    Ok(meta.permissions())
}

fn lock(home: &Path) -> Result<File> {
    guard::ensure_idle()?;
    check_dir(home)?;
    fs::create_dir_all(home)?;
    let path = home.join(".deploy.lock");
    let lock = match File::create_new(&path) {
        Ok(file) => file,
        Err(e) if e.kind() == io::ErrorKind::AlreadyExists => {
            regular(&path)?;
            File::options().read(true).write(true).open(&path)?
        }
        Err(e) => return Err(e.into()),
    };
    lock.try_lock()
        .map_err(|_| Error("BUSY", "其他窗口正在操作画面设置，请稍后重试".into()))?;
    Ok(lock)
}

// A read-only toggle on a hard link would affect every name of the file.
#[cfg(windows)]
fn single_link(file: &File) -> io::Result<bool> {
    use std::os::windows::io::AsRawHandle;
    #[repr(C)]
    #[derive(Default)]
    struct FileInformation {
        attributes: u32,
        times: [u32; 6],
        volume: u32,
        size: [u32; 2],
        links: u32,
        index: [u32; 2],
    }
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetFileInformationByHandle(
            handle: *mut std::ffi::c_void,
            info: *mut FileInformation,
        ) -> i32;
    }
    let mut info = FileInformation::default();
    // SAFETY: BY_HANDLE_FILE_INFORMATION consists of DWORDs, including three
    // two-DWORD FILETIMEs. The handle is borrowed through the synchronous call.
    if unsafe { GetFileInformationByHandle(file.as_raw_handle(), &mut info) } == 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(info.links == 1)
}

#[cfg(unix)]
fn single_link(file: &File) -> io::Result<bool> {
    use std::os::unix::fs::MetadataExt;
    Ok(file.metadata()?.nlink() == 1)
}

// A damaged live file may not be UTF-8 or XML. Keep its bytes for recovery.
fn bytes(path: &Path) -> Result<Vec<u8>> {
    const LIMIT: u64 = 4 * 1024 * 1024;
    regular(path)?;
    let file = File::open(path)?;
    if !single_link(&file)? {
        return Err(unsafe_path(path));
    }
    let mut raw = Vec::new();
    file.take(LIMIT + 1).read_to_end(&mut raw)?;
    if raw.len() as u64 > LIMIT {
        return Err(Error("TOO_LARGE", "文件超过 4 MiB".into()));
    }
    Ok(raw)
}

fn revision(raw: &[u8]) -> String {
    use std::hash::{DefaultHasher, Hash, Hasher};
    if let Ok(text) = std::str::from_utf8(raw) {
        return edit::revision(text);
    }
    let mut hash = DefaultHasher::new();
    raw.hash(&mut hash);
    format!("bytes-{:016x}", hash.finish())
}

pub fn live_revision(target: &Path) -> Result<String> {
    guard::ensure_idle()?;
    Ok(revision(&bytes(target)?))
}

fn expected(path: &Path, rev: &str) -> Result<Vec<u8>> {
    let raw = bytes(path)?;
    if revision(&raw) != rev {
        return Err(store::conflict());
    }
    Ok(raw)
}

fn unique() -> String {
    use std::sync::atomic::{AtomicU64, Ordering};
    static LAST: AtomicU64 = AtomicU64::new(0);
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos() as u64;
    // Windows clock resolution can be coarser than two consecutive calls.
    let previous = LAST
        .try_update(Ordering::Relaxed, Ordering::Relaxed, |last| {
            Some(nanos.max(last.saturating_add(1)))
        })
        .unwrap();
    let nanos = nanos.max(previous.saturating_add(1));
    format!("{nanos:020}-{}", std::process::id())
}

fn valid_name(name: &str) -> bool {
    name.strip_prefix("system-")
        .and_then(|s| s.split_once('-'))
        .is_some_and(|(ts, pid)| {
            ts.len() == 20
                && (1..=10).contains(&pid.len())
                && ts.bytes().chain(pid.bytes()).all(|c| c.is_ascii_digit())
        })
}

pub fn backup_path(home: &Path, name: &str) -> Result<PathBuf> {
    if !valid_name(name) {
        return Err(Error("BAD_BACKUP_NAME", "请选择列表中的备份".into()));
    }
    let file = home.join("backups").join(format!("{name}.xml"));
    regular(&file)?;
    Ok(file)
}

/// Newest first. Names are file stems and are also accepted by `restore`.
pub fn list(home: &Path) -> Result<Vec<String>> {
    let dir = home.join("backups");
    check_dir(&dir)?;
    let mut names = Vec::new();
    if dir.try_exists()? {
        for entry in fs::read_dir(dir)? {
            let entry = entry?;
            if let Some(name) = entry
                .file_name()
                .to_str()
                .and_then(|s| s.strip_suffix(".xml"))
                && valid_name(name)
                && entry.file_type()?.is_file()
                && !redirected(&entry.metadata()?)
            {
                names.push(name.to_owned());
            }
        }
    }
    names.sort_unstable_by(|a, b| b.cmp(a));
    Ok(names)
}

fn write_new(path: &Path, raw: &[u8]) -> Result<()> {
    let mut file = File::create_new(path)?;
    let result = (|| -> Result<()> {
        file.write_all(raw)?;
        file.sync_all()?;
        drop(file);
        if bytes(path)? != raw {
            return Err(Error("VERIFY_FAILED", path.display().to_string()));
        }
        Ok(())
    })();
    if result.is_err() {
        let _ = fs::remove_file(path);
    }
    result
}

fn save_copy(home: &Path, raw: &[u8]) -> Result<PathBuf> {
    guard::ensure_idle()?;
    let dir = home.join("backups");
    check_dir(&dir)?;
    fs::create_dir_all(&dir)?;
    check_dir(&dir)?;
    let path = std::path::absolute(dir)?.join(format!("system-{}.xml", unique()));
    write_new(&path, raw)?;
    Ok(path)
}

pub fn backup(home: &Path, target: &Path, target_revision: &str) -> Result<PathBuf> {
    let _lock = lock(home)?;
    let raw = expected(target, target_revision)?;
    save_copy(home, &raw)
}

fn protection(mut permissions: Permissions, readonly: bool) -> Permissions {
    #[cfg(windows)]
    permissions.set_readonly(readonly);
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let mode = permissions.mode();
        permissions.set_mode(if readonly {
            mode & !0o222
        } else {
            mode | 0o200
        });
    }
    permissions
}

fn unchanged(target: &Path, raw: &[u8], keep: &Permissions) -> Result<()> {
    if regular(target)? != *keep || bytes(target)? != raw {
        return Err(store::conflict());
    }
    Ok(())
}

fn restore_permissions(target: &Path, keep: Permissions) -> Result<()> {
    fs::set_permissions(target, keep.clone())?;
    if regular(target)? != keep {
        return Err(Error("READONLY_LOST", target.display().to_string()));
    }
    Ok(())
}

pub fn set_readonly(
    home: &Path,
    target: &Path,
    target_revision: &str,
    readonly: bool,
) -> Result<()> {
    let _lock = lock(home)?;
    let raw = expected(target, target_revision)?;
    let keep = regular(target)?;
    if keep.readonly() == readonly {
        return Ok(());
    }
    guard::ensure_idle()?;
    unchanged(target, &raw, &keep)?;
    fs::set_permissions(target, protection(keep.clone(), readonly))?;
    let result = (|| {
        if regular(target)?.readonly() != readonly || bytes(target)? != raw {
            return Err(Error("VERIFY_FAILED", "保护状态或配置内容已变化".into()));
        }
        Ok(())
    })();
    if result.is_err() {
        restore_permissions(target, keep)?;
    }
    result
}

fn xml(raw: &[u8]) -> Result<Snapshot> {
    let raw = std::str::from_utf8(raw).map_err(|_| Error("ENCODING", "仅支持 UTF-8".into()))?;
    Ok(Snapshot {
        fields: config::parse(raw)?,
        raw: raw.into(),
        readonly: false,
    })
}

/// Carry over only editor-supported values. Comments, custom settings and any
/// unrelated machine-specific fields stay byte-for-byte as on this computer.
pub fn merged(live: &Snapshot, profile: &Snapshot) -> Result<Snapshot> {
    let edits = edit::transfer_entries(live, profile)?;
    let entries: Vec<_> = edits.iter().map(String::as_str).collect();
    Ok(edit::batch(live, &entries)?.0)
}

/// Compare every saved profile to the same live snapshot, using the apply rules.
pub fn profile_matches(home: &Path, live: &Snapshot) -> Result<serde_json::Value> {
    use serde_json::json;

    let mut items = Vec::new();
    for name in store::list(home)? {
        let compare = || -> Result<_> {
            let path = store::profile(home, &name)?;
            let profile = Snapshot::load(&path)?;
            if !edit::has_shared_setting(live, &profile) {
                return Err(Error("NO_SHARED_SETTINGS", "没有可比较的画质设置".into()));
            }
            let result = merged(live, &profile)?;
            let mut row = config::diff(&live.fields, &result.fields);
            row["note"] = json!(store::profile_note(&profile.raw));
            let modified = path
                .metadata()
                .and_then(|m| m.modified())
                .ok()
                .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok());
            row["modifiedMs"] = json!(modified.map(|d| d.as_millis() as u64));
            row["revision"] = json!(edit::revision(&profile.raw));
            Ok(row)
        };
        let mut row = match compare() {
            Ok(row) => row,
            Err(Error(code, message)) => json!({"issue":code,"message":message}),
        };
        row["name"] = json!(name);
        items.push(row);
    }
    items.sort_by_key(|row| row["count"].as_u64().unwrap_or(u64::MAX));
    let matches = items.iter().filter(|row| row["count"] == 0).count();
    let failed = items
        .iter()
        .filter(|row| row.get("issue").is_some())
        .count();
    Ok(json!({
        "liveRevision":edit::revision(&live.raw),"items":items,
        "matched":matches,"unavailable":failed
    }))
}

pub fn apply(
    home: &Path,
    target: &Path,
    name: &str,
    source_revision: &str,
    target_revision: &str,
) -> Result<PathBuf> {
    let _lock = lock(home)?;
    let path = store::profile(home, name)?;
    let profile = expected(&path, source_revision)?;
    let live = expected(target, target_revision)?;
    let draft = merged(&xml(&live)?, &xml(&profile)?)?;
    if draft.raw.as_bytes() == live {
        return Err(Error("NO_CHANGES", "方案中没有可应用的差异".into()));
    }
    deploy(home, target, &live, &path, &profile, draft.raw.as_bytes())
}

/// Pin both inputs, even when the current XML is damaged or only formatting differs.
pub fn restore_preview(
    home: &Path,
    target: &Path,
    id: &str,
    target_revision: &str,
) -> Result<serde_json::Value> {
    crate::guard::ensure_idle()?;
    let source = bytes(&backup_path(home, id)?)?;
    let backup = xml(&source)?;
    let live = expected(target, target_revision)?;
    let current = xml(&live).ok();
    let diff = current
        .as_ref()
        .map(|s| crate::config::diff(&s.fields, &backup.fields));
    Ok(serde_json::json!({
        "id": id, "liveRevision": target_revision, "backupRevision": revision(&source),
        "identical": source == live, "currentReadable": current.is_some(),
        "backupBytes": source.len(), "liveBytes": live.len(), "diff": diff
    }))
}

pub fn restore(
    home: &Path,
    target: &Path,
    name: &str,
    source_revision: &str,
    target_revision: &str,
) -> Result<PathBuf> {
    let _lock = lock(home)?;
    let path = backup_path(home, name)?;
    let source = expected(&path, source_revision)?;
    xml(&source)?;
    let live = expected(target, target_revision)?;
    deploy(home, target, &live, &path, &source, &source)
}

fn deploy(
    home: &Path,
    target: &Path,
    live: &[u8],
    origin: &Path,
    source: &[u8],
    draft: &[u8],
) -> Result<PathBuf> {
    let keep = regular(target)?;
    unchanged(target, live, &keep)?;
    let backup = save_copy(home, live)?;
    let stage = target.with_file_name(format!(".rdr2gm-{}.tmp", unique()));
    guard::ensure_idle()?;
    write_new(&stage, draft)?;
    let commit = (|| -> Result<()> {
        // Set final attributes before the rename, leaving no unprotected new file.
        fs::set_permissions(&stage, keep.clone())?;
        if bytes(origin)? != source || bytes(&backup)? != live || bytes(&stage)? != draft {
            return Err(store::conflict());
        }
        guard::ensure_idle()?;
        unchanged(target, live, &keep)?;
        replace(target, &stage, &keep)
    })();
    if let Err(e) = commit {
        if let Ok(p) = regular(&stage) {
            if p.readonly() {
                let _ = fs::set_permissions(&stage, protection(p, false));
            }
            let _ = fs::remove_file(&stage);
        }
        return Err(e);
    }
    // Never overwrite an intervening external edit on a failed verification.
    if !matches!(bytes(target), Ok(raw) if raw == draft)
        || !matches!(regular(target), Ok(p) if p.readonly() == keep.readonly())
    {
        return Err(Error(
            "VERIFY_FAILED",
            format!("写入后复核失败，请检查设置。原件备份：{}", backup.display()),
        ));
    }
    Ok(backup)
}

fn replace(target: &Path, stage: &Path, keep: &Permissions) -> Result<()> {
    if keep.readonly() {
        fs::set_permissions(target, protection(keep.clone(), false))?;
    }
    // Sibling paths ensure same-volume replacement on Windows. Never unlink the original.
    if let Err(e) = fs::rename(stage, target) {
        if keep.readonly() {
            restore_permissions(target, keep.clone())?;
        }
        return Err(e.into());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    const ORIGINAL: &str = "<rage__fwuiSystemSettingsCollection><version value='37'/><!-- keep --><video><tripleBuffered value='false'/><unknown value='local'/></video></rage__fwuiSystemSettingsCollection>";

    fn dir() -> PathBuf {
        let path = std::env::temp_dir().join(format!("rdr2gm-deploy-{}", unique()));
        fs::create_dir(&path).unwrap();
        path
    }

    #[test]
    fn failed_rename_keeps_original_and_protection() {
        let home = dir();
        let live = home.join("system.xml");
        fs::write(&live, ORIGINAL).unwrap();
        let keep = regular(&live).unwrap();
        let protected = protection(keep.clone(), true);
        fs::set_permissions(&live, protected.clone()).unwrap();
        assert!(replace(&live, &home.join("missing"), &protected).is_err());
        assert!(regular(&live).unwrap().readonly());
        assert_eq!(bytes(&live).unwrap(), ORIGINAL.as_bytes());
        fs::set_permissions(&live, keep).unwrap();
        fs::remove_dir_all(home).unwrap();
    }

    #[test]
    fn refuses_path_escape_and_non_backup_files() {
        let home = dir();
        fs::create_dir(home.join("backups")).unwrap();
        fs::write(home.join("backups/other.xml"), ORIGINAL).unwrap();
        assert!(list(&home).unwrap().is_empty());
        let alias = home.join("link.xml");
        fs::hard_link(home.join("backups/other.xml"), &alias).unwrap();
        assert_eq!(bytes(&alias).unwrap_err().0, "UNSAFE_PATH");
        for name in [
            "..",
            "../other",
            "other",
            "system-00000000000000000000-1:ads",
        ] {
            assert_eq!(backup_path(&home, name).unwrap_err().0, "BAD_BACKUP_NAME");
        }
        fs::remove_dir_all(home).unwrap();
    }

    #[test]
    #[cfg(windows)]
    fn guarded_apply_and_recovery_in_private_directory() {
        let home = dir();
        let live = home.join("system.xml");
        fs::write(&live, ORIGINAL).unwrap();
        let desired = ORIGINAL.replace("false", "true");
        let profile = desired
            .replace("local", "elsewhere")
            .replace("<!-- keep -->", "");
        let source = store::save_profile(&home, "test", &xml(profile.as_bytes()).unwrap()).unwrap();
        let rev = edit::revision(ORIGINAL);
        let plan_rev = edit::revision(&profile);
        for (a, b) in [("stale", rev.as_str()), (plan_rev.as_str(), "stale")] {
            assert_eq!(apply(&home, &live, "test", a, b).unwrap_err().0, "CONFLICT");
        }
        assert!(list(&home).unwrap().is_empty());
        set_readonly(&home, &live, &rev, true).unwrap();
        let saved = apply(&home, &live, "test", &plan_rev, &rev).unwrap();
        assert_eq!(bytes(&saved).unwrap(), ORIGINAL.as_bytes());
        assert_eq!(bytes(&source).unwrap(), profile.as_bytes());
        assert_eq!(bytes(&live).unwrap(), desired.as_bytes());
        assert!(regular(&live).unwrap().readonly());
        set_readonly(&home, &live, &edit::revision(&desired), false).unwrap();
        fs::write(&live, [0xff, 0x00]).unwrap();
        let bad_revision = live_revision(&live).unwrap();
        let id = list(&home).unwrap().remove(0);
        let damaged = restore(&home, &live, &id, &rev, &bad_revision).unwrap();
        assert_eq!(bytes(&damaged).unwrap(), [0xff, 0x00]);
        assert_eq!(bytes(&live).unwrap(), ORIGINAL.as_bytes());
        assert_eq!(list(&home).unwrap().len(), 2);
        fs::remove_dir_all(home).unwrap();
    }
}
