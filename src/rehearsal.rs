use crate::{
    Error, Result,
    config::{Snapshot, parse, read},
    store,
};
use std::{
    fs::{self, File},
    io::Write,
    path::{Path, PathBuf},
};
fn check(content: &str, expected: &str) -> Result<()> {
    if content != expected {
        return Err(Error("CONFLICT", "文件已在预览后变化，请重新预览".into()));
    }
    Ok(())
}
fn replace(
    target: &Path,
    before: &str,
    after: &str,
    verify: impl FnOnce(&Path) -> Result<()>,
) -> Result<()> {
    crate::guard::ensure_idle()?;
    let stage = target.with_extension("pending");
    let mut file = File::create_new(&stage)?;
    let result = (|| -> Result<()> {
        file.write_all(after.as_bytes())?;
        file.sync_all()?;
        drop(file);
        check(&read(&stage)?, after)?;
        parse(after)?;
        let meta = target.symlink_metadata()?;
        if !meta.is_file() {
            return Err(Error("NOT_FILE", "只接受普通文件".into()));
        }
        let keep = meta.permissions();
        check(&read(target)?, before)?;
        crate::guard::ensure_idle()?;
        if keep.readonly() {
            set_writable(target, keep.clone())?;
        }
        let written = fs::rename(&stage, target);
        let protected = fs::set_permissions(target, keep);
        written?;
        protected?;
        check(&read(target)?, after)?;
        verify(target)
    })();
    if result.is_err() {
        let _ = fs::remove_file(&stage);
    }
    result
}
#[cfg(windows)]
#[allow(
    clippy::permissions_set_readonly_false,
    reason = "Windows only: clear FILE_ATTRIBUTE_READONLY on private trial copy"
)]
fn set_writable(file: &Path, mut permissions: fs::Permissions) -> Result<()> {
    permissions.set_readonly(false);
    fs::set_permissions(file, permissions)?;
    Ok(())
}
#[cfg(unix)]
fn set_writable(file: &Path, mut permissions: fs::Permissions) -> Result<()> {
    use std::os::unix::fs::PermissionsExt;
    permissions.set_mode(permissions.mode() | 0o200);
    fs::set_permissions(file, permissions)?;
    Ok(())
}
/// Only accepts a test area created here; no entry point accepts a game path as destination.
pub struct Rehearsal {
    dir: PathBuf,
    target: PathBuf,
    original: String,
}
impl Rehearsal {
    pub fn create(parent: &Path, source: &Snapshot) -> Result<Self> {
        crate::guard::ensure_idle()?;
        let id = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_nanos();
        let dir = parent.join(format!("rehearsal-{id}"));
        fs::create_dir_all(parent)?;
        fs::create_dir(&dir)?;
        let target = dir.join("trial.xml");
        crate::guard::ensure_idle()?;
        let mut file = File::create_new(&target)?;
        file.write_all(source.raw.as_bytes())?;
        file.sync_all()?;
        drop(file);
        let mut p = target.metadata()?.permissions();
        if source.readonly {
            p.set_readonly(true);
        }
        fs::set_permissions(&target, p)?;
        Ok(Self {
            dir,
            target,
            original: source.raw.clone(),
        })
    }
    pub fn run(&self, draft: &Snapshot) -> Result<PathBuf> {
        check(&read(&self.target)?, &self.original)?;
        let source = Snapshot::load(&self.target)?;
        check(&source.raw, &self.original)?;
        let backup = store::save_profile(&self.dir, "original", &source)?;
        let original = read(&backup)?;
        check(&original, &source.raw)?;
        let verify = |path: &Path| -> Result<()> {
            if path.metadata()?.permissions().readonly() != source.readonly {
                return Err(Error("READONLY_LOST", path.display().to_string()));
            }
            Ok(())
        };
        if let Err(err) = replace(&self.target, &original, &draft.raw, verify) {
            if read(&self.target)? == draft.raw {
                replace(&self.target, &draft.raw, &original, verify)?;
            }
            return Err(err);
        }
        replace(&self.target, &draft.raw, &original, verify)?;
        Ok(backup)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn detect_conflict_and_keep_copy() {
        let dir = std::env::temp_dir();
        let raw="<rage__fwuiSystemSettingsCollection><version value='37'/></rage__fwuiSystemSettingsCollection>".to_owned();
        let s = Snapshot {
            fields: parse(&raw).unwrap(),
            raw,
            readonly: false,
        };
        let trial = Rehearsal::create(&dir, &s).unwrap();
        fs::write(&trial.target, "external").unwrap();
        assert_eq!(trial.run(&s).unwrap_err().0, "CONFLICT");
        assert_eq!(read(&trial.target).unwrap(), "external");
        fs::remove_file(&trial.target).unwrap();
        fs::remove_dir(&trial.dir).unwrap();
    }
}
