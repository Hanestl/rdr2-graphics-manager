use std::{env, fs, path::PathBuf, process::Command};

fn compiler() -> PathBuf {
    if let Some(rc) = env::var_os("RC") {
        return rc.into();
    }
    let kits = PathBuf::from(env::var_os("ProgramFiles(x86)").unwrap_or_default())
        .join("Windows Kits/10/bin");
    let host = if cfg!(target_arch = "aarch64") {
        "arm64"
    } else {
        "x64"
    };
    fs::read_dir(kits)
        .into_iter()
        .flatten()
        .flatten()
        .map(|dir| dir.path().join(host).join("rc.exe"))
        .filter(|path| path.is_file())
        .max()
        .unwrap_or_else(|| "rc.exe".into())
}

fn main() {
    println!("cargo:rerun-if-changed=assets/rdr2gm.ico");
    println!("cargo:rerun-if-env-changed=RC");
    if env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let script = out.join("app.rc");
    let resource = out.join("app.res");
    let version = env!("CARGO_PKG_VERSION");
    let tuple = version.replace('.', ",");
    let rc = format!(
        r#"1 ICON "assets/rdr2gm.ico"
1 VERSIONINFO
FILEVERSION {tuple},0
PRODUCTVERSION {tuple},0
FILEOS 0x40004
FILETYPE 1
BEGIN
 BLOCK "StringFileInfo"
 BEGIN
  BLOCK "040904B0"
  BEGIN
   VALUE "FileDescription", "RDR2 Graphics Manager"
   VALUE "ProductName", "RDR2GM"
   VALUE "FileVersion", "{version}"
   VALUE "ProductVersion", "{version}"
  END
 END
 BLOCK "VarFileInfo"
 BEGIN
  VALUE "Translation", 0x409, 1200
 END
END
"#
    );
    fs::write(&script, rc).unwrap();
    let status = Command::new(compiler())
        .args(["/nologo", "/fo"])
        .arg(&resource)
        .arg(&script)
        .status()
        .expect("Install the Windows SDK or set RC to the path to rc.exe");
    assert!(status.success(), "Failed to compile Windows resources");
    println!("cargo:rustc-link-arg-bin=rdr2gm={}", resource.display());
}
