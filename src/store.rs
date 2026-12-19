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
    crate::guard::ensure_idle()?;
    let dir = home.join("profiles");
    fs::create_dir_all(&dir)?;
    // Serialize revision checks and replacement across manager windows.
    let lock = File::options()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .open(dir.join(".save.lock"))?;
    lock.try_lock()
        .map_err(|_| Error("BUSY", "其他窗口正在保存，请稍后重试".into()))?;
    store(
        &dest,
        draft.raw.as_bytes(),
        update,
        Some((origin, &before.raw)),
    )?;
    Ok(dest)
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
