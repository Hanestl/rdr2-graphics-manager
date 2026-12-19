use crate::{Error, Result};
fn is_game(name: &str) -> bool {
    ["RDR2.exe", "PlayRDR2.exe"]
        .iter()
        .any(|n| name.eq_ignore_ascii_case(n))
}
fn blocked() -> Error {
    Error(
        "GAME_RUNNING",
        "《荒野大镖客 2》正在运行或启动。请完全退出游戏后再使用画质管理器。".into(),
    )
}
#[cfg(windows)]
pub fn ensure_idle() -> Result<()> {
    use std::{io, mem::size_of};
    #[repr(C)]
    struct Entry {
        size: u32,
        usage: u32,
        pid: u32,
        heap: usize,
        module: u32,
        threads: u32,
        parent: u32,
        priority: i32,
        flags: u32,
        name: [u16; 260],
    }
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn CreateToolhelp32Snapshot(flags: u32, pid: u32) -> isize;
        fn Process32FirstW(snapshot: isize, out: *mut Entry) -> i32;
        fn Process32NextW(snapshot: isize, out: *mut Entry) -> i32;
        fn CloseHandle(handle: isize) -> i32;
    }
    let failure = |err: io::Error| {
        Error(
            "PROCESS_CHECK_FAILED",
            format!("无法确认游戏是否已退出，已暂停操作。{err}"),
        )
    };
    // SAFETY: PROCESSENTRY32W layout and size match Windows, and the snapshot is closed after enumeration.
    unsafe {
        let handle = CreateToolhelp32Snapshot(2, 0);
        if handle == -1 {
            return Err(failure(io::Error::last_os_error()));
        }
        let mut e: Entry = std::mem::zeroed();
        e.size = size_of::<Entry>() as u32;
        let result = if Process32FirstW(handle, &mut e) == 0 {
            Err(failure(io::Error::last_os_error()))
        } else {
            loop {
                let end = e.name.iter().position(|u| *u == 0).unwrap_or(e.name.len());
                if is_game(&String::from_utf16_lossy(&e.name[..end])) {
                    break Err(blocked());
                }
                if Process32NextW(handle, &mut e) == 0 {
                    let err = io::Error::last_os_error();
                    break if err.raw_os_error() == Some(18) {
                        Ok(())
                    } else {
                        Err(failure(err))
                    };
                }
            }
        };
        CloseHandle(handle);
        result
    }
}
#[cfg(not(windows))]
pub fn ensure_idle() -> Result<()> {
    Err(Error(
        "PROCESS_CHECK_FAILED",
        "需要 Windows 运行环境".into(),
    ))
}
#[cfg(windows)]
pub fn notify(message: &str) {
    #[link(name = "user32")]
    unsafe extern "system" {
        fn MessageBoxW(parent: usize, text: *const u16, caption: *const u16, flags: u32) -> i32;
    }
    let text: Vec<_> = message.encode_utf16().chain([0]).collect();
    let title: Vec<_> = "画质管理器 · 已暂停".encode_utf16().chain([0]).collect();
    // SAFETY: both strings are NUL terminated and live through the synchronous call.
    unsafe {
        MessageBoxW(0, text.as_ptr(), title.as_ptr(), 0x30);
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn match_exact_image_names() {
        assert!(is_game("rdr2.EXE"));
        assert!(is_game("PlayRDR2.exe"));
        for n in ["RDR2GM.exe", "Launcher.exe", "RDR2-log.exe", "MyRDR2.exe"] {
            assert!(!is_game(n));
        }
    }
}
