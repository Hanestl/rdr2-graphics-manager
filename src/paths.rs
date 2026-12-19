use crate::{Error, Result};
use std::path::PathBuf;
#[cfg(windows)]
fn documents() -> Result<PathBuf> {
    use std::{ffi::OsString, os::windows::ffi::OsStringExt, ptr};
    #[link(name = "shell32")]
    unsafe extern "system" {
        fn SHGetKnownFolderPath(
            id: *const u128,
            flags: u32,
            token: usize,
            out: *mut *mut u16,
        ) -> i32;
    }
    #[link(name = "ole32")]
    unsafe extern "system" {
        fn CoTaskMemFree(p: *mut u16);
    }
    // FOLDERID_Documents, in the Windows GUID in-memory byte order.
    let id = u128::from_le_bytes([
        0xd0, 0x9a, 0xd3, 0xfd, 0x8f, 0x23, 0xaf, 0x46, 0xad, 0xb4, 0x6c, 0x85, 0x48, 0x03, 0x69,
        0xc7,
    ]);
    let mut ptr = ptr::null_mut();
    // SAFETY: the shell allocates the NUL-terminated path. Free even on failure.
    unsafe {
        let hr = SHGetKnownFolderPath(&id, 0, 0, &mut ptr);
        if hr < 0 || ptr.is_null() {
            CoTaskMemFree(ptr);
            return Err(Error("DOCUMENTS", format!("HRESULT {hr:#x}")));
        }
        let mut len = 0;
        while *ptr.add(len) != 0 {
            len += 1
        }
        let result = OsString::from_wide(std::slice::from_raw_parts(ptr, len));
        CoTaskMemFree(ptr);
        Ok(result.into())
    }
}
#[cfg(not(windows))]
fn documents() -> Result<PathBuf> {
    Err(Error("DOCUMENTS", "请指定 --file".into()))
}
pub fn game() -> Result<PathBuf> {
    Ok(documents()?.join("Rockstar Games/Red Dead Redemption 2/Settings/system.xml"))
}
pub fn home() -> Result<PathBuf> {
    let exe = std::env::current_exe()?;
    Ok(exe
        .parent()
        .ok_or_else(|| Error("DATA_DIR", "程序路径不可用".into()))?
        .join("rdr2gm-data"))
}

pub fn installed(root: &std::path::Path) -> bool {
    root.is_absolute() && root.join("RDR2.exe").is_file()
}

#[cfg(windows)]
fn registry_dir(key: &str, name: &str) -> Option<PathBuf> {
    use std::{ffi::OsString, os::windows::ffi::OsStringExt};
    #[link(name = "advapi32")]
    unsafe extern "system" {
        fn RegGetValueW(
            hkey: isize,
            key: *const u16,
            name: *const u16,
            flags: u32,
            kind: *mut u32,
            data: *mut u16,
            bytes: *mut u32,
        ) -> i32;
    }
    let wide = |s: &str| s.encode_utf16().chain([0]).collect::<Vec<_>>();
    let mut buf = vec![0u16; 32768];
    let mut bytes = (buf.len() * 2) as u32;
    // HKEY_LOCAL_MACHINE, strings only. RegGetValueW includes the trailing NUL.
    let result = unsafe {
        RegGetValueW(
            -2147483646,
            wide(key).as_ptr(),
            wide(name).as_ptr(),
            6,
            std::ptr::null_mut(),
            buf.as_mut_ptr(),
            &mut bytes,
        )
    };
    if result != 0 || bytes < 4 {
        return None;
    }
    Some(OsString::from_wide(&buf[..bytes as usize / 2 - 1]).into())
}

pub fn detect(saved: Option<&std::path::Path>) -> Option<PathBuf> {
    if let Some(root) = saved.filter(|p| installed(p)) {
        return Some(root.into());
    }
    #[cfg(windows)]
    for (key, value) in [
        (
            r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 1174180",
            "InstallLocation",
        ),
        (
            r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 1174180",
            "InstallLocation",
        ),
        (
            r"SOFTWARE\Rockstar Games\Red Dead Redemption 2",
            "InstallFolder",
        ),
        (
            r"SOFTWARE\WOW6432Node\Rockstar Games\Red Dead Redemption 2",
            "InstallFolder",
        ),
        (
            r"SOFTWARE\WOW6432Node\Rockstar Games\Red Dead Redemption 2",
            "InstallFolderSteam",
        ),
    ] {
        if let Some(root) = registry_dir(key, value).filter(|p| installed(p)) {
            return Some(root);
        }
    }
    let mut dirs = Vec::new();
    if let Ok(exe) = std::env::current_exe()
        && let Some(dir) = exe.parent()
    {
        dirs.push(dir.to_owned());
    }
    for var in ["ProgramW6432", "ProgramFiles", "ProgramFiles(x86)"] {
        if let Some(base) = std::env::var_os(var).map(PathBuf::from) {
            for rel in [
                "Steam/steamapps/common/Red Dead Redemption 2",
                "Rockstar Games/Red Dead Redemption 2",
                "Epic Games/RedDeadRedemption2",
            ] {
                dirs.push(base.join(rel));
            }
        }
    }
    dirs.into_iter().find(|p| installed(p))
}

pub fn check_files(root: Option<&std::path::Path>, config: &std::path::Path) -> Result<()> {
    if !root.is_some_and(installed) {
        return Err(Error(
            "GAME_NOT_FOUND",
            "未找到游戏本体。请确认已安装游戏，或输入包含 RDR2.exe 的游戏根目录。".into(),
        ));
    }
    match config.metadata() {
        Ok(m) if m.is_file() => Ok(()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Err(Error(
            "SETTINGS_MISSING",
            format!(
                "未找到画面设置文件。请先启动一次游戏，进入主菜单后完全退出，再重新检测。\n{}",
                config.display()
            ),
        )),
        _ => Err(Error(
            "SETTINGS_ACCESS",
            format!(
                "无法访问画面设置文件，请检查文件和读取权限。\n{}",
                config.display()
            ),
        )),
    }
}
