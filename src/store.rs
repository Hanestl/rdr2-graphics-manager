use crate::{
    Error, Result,
    config::{Snapshot, read},
    menu::Preferences,
};
use std::{
    fs::{self, File},
    io::Write,
    path::{Path, PathBuf},
};
fn store(path: &Path, bytes: &[u8], replace: bool, source: Option<(&Path, &str)>) -> Result<()> {
    crate::guard::ensure_idle()?;
    let dir = path.parent().unwrap();
    fs::create_dir_all(dir)?;
    let stage = dir.join(format!(".pending-{}", std::process::id()));
    let mut file = File::create_new(&stage)?;
    let result = (|| -> Result<()> {
        file.write_all(bytes)?;
        file.sync_all()?;
        drop(file);
        if let Some((origin, expected)) = source
            && read(origin)? != expected
        {
            return Err(conflict());
        }
        crate::guard::ensure_idle()?;
        if replace {
            fs::rename(&stage, path)?
        } else {
            fs::hard_link(&stage, path)?
        }
        Ok(())
    })();
    if !replace || result.is_err() {
        let _ = fs::remove_file(&stage);
    }
    result
}
pub fn prefs(home: &Path) -> Result<Preferences> {
    let path = home.join("visibility.json");
    if !path.try_exists()? {
        return Ok(Preferences::new());
    }
    let data: Preferences =
        serde_json::from_str(&read(&path)?).map_err(|e| Error("BAD_PREFERENCES", e.to_string()))?;
    if data
        .values()
        .any(|p| !matches!(p.as_str(), "auto" | "show" | "hide"))
    {
        return Err(Error("BAD_PREFERENCES", "未知策略".into()));
    }
    Ok(data)
}
pub fn save_prefs(home: &Path, prefs: &Preferences) -> Result<()> {
    store(
        &home.join("visibility.json"),
        &serde_json::to_vec_pretty(prefs).unwrap(),
        true,
        None,
    )
}
pub fn profile(home: &Path, name: &str) -> Result<PathBuf> {
    if name.is_empty()
        || name.len() > 160
        || name.trim() != name
        || !name
            .chars()
            .all(|c| c.is_alphanumeric() || matches!(c, ' ' | '-' | '_'))
    {
        return Err(Error(
            "BAD_PROFILE_NAME",
            "名称仅允许文字、数字、空格、连字符和下划线".into(),
        ));
    }
    Ok(home.join("profiles").join(format!("plan-{name}.xml")))
}
pub fn save_profile(home: &Path, name: &str, snapshot: &Snapshot) -> Result<PathBuf> {
    let path = profile(home, name)?;
    store(&path, snapshot.raw.as_bytes(), false, None)?;
    Ok(path)
}
pub fn list(home: &Path) -> Result<Vec<String>> {
    let dir = home.join("profiles");
    let mut items = Vec::new();
    if dir.try_exists()? {
        for file in fs::read_dir(dir)? {
            let file = file?;
            if file.file_type()?.is_file()
                && let Some(name) = file
                    .file_name()
                    .to_str()
                    .and_then(|s| s.strip_prefix("plan-"))
                    .and_then(|s| s.strip_suffix(".xml"))
            {
                items.push(name.to_owned());
            }
        }
    }
    items.sort();
    Ok(items)
}

pub fn conflict() -> Error {
    Error(
        "CONFLICT",
        "来源已被修改，请重新读取后再编辑。未覆盖文件。".into(),
    )
}

/// Only an explicitly selected offline profile can be updated in place.
pub fn save_batch(
    home: &Path,
    origin: &Path,
    before: &Snapshot,
    draft: &Snapshot,
    name: &str,
    update: bool,
) -> Result<PathBuf> {
    let dest = profile(home, name)?;
    if update && (origin != dest || !dest.symlink_metadata()?.is_file()) {
        return Err(Error("PROFILE_REQUIRED", "只能更新普通离线方案".into()));
    }
    let _lock = plans_lock(home)?;
    store(
        &dest,
        draft.raw.as_bytes(),
        update,
        Some((origin, &before.raw)),
    )?;
    Ok(dest)
}

// A trailing, versioned XML comment moves with the plan. Hex keeps arbitrary
// text (including -- and XML delimiters) out of the XML syntax.
const NOTE_START: &str = "<!--rdr2gm-note-v1:";

fn decode_note(encoded: &str) -> Result<String> {
    let bad = || Error("BAD_NOTE", "备注格式无效，未修改方案。".into());
    if encoded.len() > 960 || !encoded.len().is_multiple_of(2) || !encoded.is_ascii() {
        return Err(bad());
    }
    let bytes = (0..encoded.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&encoded[i..i + 2], 16).map_err(|_| bad()))
        .collect::<Result<Vec<_>>>()?;
    String::from_utf8(bytes).map_err(|_| bad())
}

fn split_note(raw: &str) -> Result<(&str, String)> {
    if let Some(body) = raw.strip_suffix("-->")
        && let Some((base, encoded)) = body.rsplit_once(NOTE_START)
        && !encoded.contains("-->")
    {
        return Ok((base, decode_note(encoded)?));
    }
    Ok((raw, String::new()))
}

pub fn profile_note(raw: &str) -> String {
    split_note(raw).map(|(_, note)| note).unwrap_or_default()
}

pub fn annotate(home: &Path, name: &str, rev: &str, value: &str) -> Result<String> {
    let text = if let Some(hex) = value.strip_prefix("utf8:") {
        decode_note(hex)?
    } else if let Some(plain) = value.strip_prefix("text:") {
        plain.to_owned()
    } else {
        return Err(Error(
            "BAD_NOTE",
            "请使用 text:备注内容，清空请传 text:。".into(),
        ));
    };
    let note = text.trim();
    if note.encode_utf16().count() > 120 || note.chars().any(char::is_control) {
        return Err(Error(
            "BAD_NOTE",
            "请输入不超过 120 个字符的单行备注。".into(),
        ));
    }
    let path = profile(home, name)?;
    let _lock = plans_lock(home)?;
    if !path.symlink_metadata()?.is_file() {
        return Err(conflict());
    }
    let before = Snapshot::load(&path)?;
    if crate::edit::revision(&before.raw) != rev {
        return Err(conflict());
    }
    let (base, _) = split_note(&before.raw)?;
    let mut raw = base.to_owned();
    if !note.is_empty() {
        use std::fmt::Write;
        raw.push_str(NOTE_START);
        for byte in note.as_bytes() {
            write!(raw, "{byte:02x}").unwrap();
        }
        raw.push_str("-->");
    }
    if raw != before.raw {
        if raw.len() > 4 * 1024 * 1024 {
            return Err(Error("TOO_LARGE", "添加备注后文件会超过 4 MiB".into()));
        }
        crate::config::parse(&raw)?;
        store(&path, raw.as_bytes(), true, Some((&path, &before.raw)))?;
    }
    Ok(crate::edit::revision(&raw))
}

fn plans_lock(home: &Path) -> Result<File> {
    crate::guard::ensure_idle()?;
    let dir = home.join("profiles");
    fs::create_dir_all(&dir)?;
    let lock = File::options()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .open(dir.join(".save.lock"))?;
    lock.try_lock()
        .map_err(|_| Error("BUSY", "其他窗口正在管理方案，请稍后重试。".into()))?;
    Ok(lock)
}

fn bin_item(home: &Path, id: &str) -> Result<(PathBuf, String, u64)> {
    let invalid = || Error("BAD_ITEM", "回收站记录无效，请刷新。".into());
    let (stamp, name) = id.split_once('-').ok_or_else(invalid)?;
    let nanos = stamp.parse::<u64>().map_err(|_| invalid())?;
    if stamp != format!("{nanos:020}") {
        return Err(invalid());
    }
    profile(home, name)?;
    Ok((
        home.join("recycle").join(format!("{id}.xml")),
        name.to_owned(),
        nanos / 1_000_000,
    ))
}

pub fn recycled(home: &Path) -> Result<Vec<serde_json::Value>> {
    let dir = home.join("recycle");
    let mut items = Vec::new();
    if dir.try_exists()? {
        for entry in fs::read_dir(&dir)? {
            let entry = entry?;
            let file = entry.file_name();
            if entry.file_type()?.is_file()
                && let Some(id) = file.to_str().and_then(|f| f.strip_suffix(".xml"))
                && let Ok((_, name, time)) = bin_item(home, id)
            {
                let raw = read(&entry.path())?;
                let revision = crate::edit::revision(&raw);
                items.push(
                    serde_json::json!({"id":id, "name":name, "time":time,"revision":revision,"note":profile_note(&raw)}),
                );
            }
        }
    }
    items.sort_by(|a, b| b["id"].as_str().cmp(&a["id"].as_str()));
    Ok(items)
}

// Same-volume moves only. Unlike std::fs::rename on Windows this cannot
// overwrite a destination created after the name check.
#[cfg(windows)]
fn move_new(source: &Path, dest: &Path) -> std::io::Result<()> {
    use std::os::windows::ffi::OsStrExt;
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn MoveFileExW(from: *const u16, to: *const u16, flags: u32) -> i32;
    }
    let wide = |path: &Path| {
        path.as_os_str()
            .encode_wide()
            .chain([0])
            .collect::<Vec<_>>()
    };
    let (from, to) = (wide(source), wide(dest));
    // SAFETY: both paths are NUL-terminated and alive for this synchronous call.
    if unsafe { MoveFileExW(from.as_ptr(), to.as_ptr(), 0) } == 0 {
        return Err(std::io::Error::last_os_error());
    }
    Ok(())
}

#[cfg(not(windows))]
fn move_new(source: &Path, dest: &Path) -> std::io::Result<()> {
    fs::hard_link(source, dest)?;
    fs::remove_file(source)
}

pub enum PlanAction<'a> {
    Rename(&'a str),
    Trash,
    Recover(&'a str),
}

pub fn move_plan(home: &Path, key: &str, revision: &str, action: PlanAction<'_>) -> Result<String> {
    let _lock = plans_lock(home)?;
    let (source, dest, result) = match action {
        PlanAction::Rename(name) => (profile(home, key)?, profile(home, name)?, name.to_owned()),
        PlanAction::Trash => {
            let source = profile(home, key)?;
            let stamp = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_err(|_| Error("CLOCK", "请检查系统时间。".into()))?
                .as_nanos();
            let id = format!("{stamp:020}-{key}");
            let (dest, _, _) = bin_item(home, &id)?;
            fs::create_dir_all(home.join("recycle"))?;
            (source, dest, id)
        }
        PlanAction::Recover(name) => {
            let (source, _, _) = bin_item(home, key)?;
            (source, profile(home, name)?, name.to_owned())
        }
    };
    if !source.symlink_metadata().is_ok_and(|meta| meta.is_file()) {
        return Err(conflict());
    }
    let exists = || Error("PROFILE_EXISTS", "已有同名方案，请换个名字。".into());
    if dest.try_exists()? {
        return Err(exists());
    }
    let raw = read(&source)?;
    if crate::edit::revision(&raw) != revision {
        return Err(conflict());
    }
    crate::guard::ensure_idle()?;
    move_new(&source, &dest).map_err(|err| {
        if err.kind() == std::io::ErrorKind::AlreadyExists {
            exists()
        } else {
            err.into()
        }
    })?;
    Ok(result)
}

// Store only field names, never a copy of the player’s settings or values.
pub type Baseline = std::collections::BTreeSet<String>;
pub fn startup_data(home: &Path) -> Result<Option<(PathBuf, Baseline)>> {
    let path = home.join("startup.json");
    if !path.try_exists()? {
        return Ok(None);
    }
    serde_json::from_str(&read(&path)?).map(Some).map_err(|_| {
        Error(
            "BAD_STARTUP",
            format!("启动记录损坏，请检查 {}", path.display()),
        )
    })
}
pub fn remember(home: &Path, root: &Path, fields: &Baseline) -> Result<()> {
    let bytes = serde_json::to_vec_pretty(&(root, fields))
        .map_err(|e| Error("BAD_STARTUP", e.to_string()))?;
    store(&home.join("startup.json"), &bytes, true, None)
}
