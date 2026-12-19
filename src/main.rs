#![cfg_attr(windows, windows_subsystem = "windows")]

use rdr2gm::{
    Error, Result, catalog,
    config::{Snapshot, diff},
    menu, paths, store,
};
use serde_json::{Value, json};
use std::path::PathBuf;
fn startup(
    home: &std::path::Path,
    manual: Option<&str>,
) -> Result<(PathBuf, store::Baseline, Snapshot)> {
    let discovery = (|| -> Result<_> {
        let saved = store::startup_data(home)?;
        let root = match manual {
            Some(p) => Some(PathBuf::from(p.trim().trim_matches('"'))),
            None => paths::detect(saved.as_ref().map(|s| s.0.as_path())),
        };
        let file = paths::game()?;
        paths::check_files(root.as_deref(), &file)?;
        Ok((saved, root, file))
    })();
    // Never expose setup or read game settings before checking the process snapshot.
    rdr2gm::guard::ensure_idle()?;
    let (saved, root, file) = discovery?;
    let root = root.unwrap();
    let snap = Snapshot::load(&file).map_err(|e| {
        Error(
            "SETTINGS_INVALID",
            format!("无法读取画面设置（{}）：{}\n{}", e.0, e.1, file.display()),
        )
    })?;
    let baseline = match &saved {
        Some((_, b)) => b.clone(),
        None => snap.fields.keys().cloned().collect(),
    };
    if saved.as_ref().is_none_or(|(old, _)| *old != root) {
        store::remember(home, &root, &baseline)?;
    }
    Ok((root, baseline, snap))
}

// These commands never accept an arbitrary target. Recovery must work even
// when the game XML can no longer be parsed by normal startup.
fn deployment(home: &std::path::Path, args: &[&str]) -> Result<Value> {
    use rdr2gm::deploy;
    rdr2gm::guard::ensure_idle()?;
    let target = paths::game()?;
    match args {
        ["backup", "list"] => Ok(json!({
            "backups":deploy::list(home)?,
            "liveRevision":deploy::live_revision(&target)?,
            "liveReadonly":target.metadata()?.permissions().readonly(),
        })),
        ["backup", "create", revision] => {
            let file = deploy::backup(home, &target, revision)?;
            Ok(json!({"ok":true, "backup":file}))
        }
        ["restore", "preview", id, revision] => {
            deploy::restore_preview(home, &target, id, revision)
        }
        ["restore", id, revision, source_revision] => {
            let backup = deploy::restore(home, &target, id, source_revision, revision)?;
            Ok(json!({"ok":true, "backup":backup}))
        }
        ["restore", ..] => Err(Error(
            "PREVIEW_REQUIRED",
            "请先运行 restore preview BACKUP_ID LIVE_REV，再使用返回的 backupRevision 确认恢复。"
                .into(),
        )),
        ["protection", revision, action @ ("lock" | "unlock")] => {
            deploy::set_readonly(home, &target, revision, *action == "lock")?;
            Ok(json!({"ok":true,"readonly":*action == "lock"}))
        }
        ["profile", "matches", live] => {
            let current = Snapshot::load(&target)?;
            if rdr2gm::edit::revision(&current.raw) != *live {
                return Err(store::conflict());
            }
            let report = deploy::profile_matches(home, &current)?;
            rdr2gm::guard::ensure_idle()?;
            if deploy::live_revision(&target)? != *live {
                return Err(store::conflict());
            }
            Ok(report)
        }
        ["apply", "preview", name, live, source] => {
            let current = Snapshot::load(&target)?;
            let plan = Snapshot::load(&store::profile(home, name)?)?;
            if rdr2gm::edit::revision(&current.raw) != *live
                || rdr2gm::edit::revision(&plan.raw) != *source
            {
                return Err(store::conflict());
            }
            let result = deploy::merged(&current, &plan)?;
            Ok(diff(&current.fields, &result.fields))
        }
        ["apply", name, live, source, "keep"] => {
            let saved = store::startup_data(home)?;
            let root = paths::detect(saved.as_ref().map(|s| s.0.as_path()));
            paths::check_files(root.as_deref(), &target)?;
            let backup = deploy::apply(home, &target, name, source, live)?;
            Ok(json!({"ok":true, "backup":backup}))
        }
        _ => Err(Error("USAGE", "操作参数无效，请运行 rdr2gm help。".into())),
    }
}

fn run() -> Result<Value> {
    let mut args = std::env::args().skip(1);
    let mut words = Vec::new();
    let mut path = None;
    let mut data = None;
    let mut input = None;
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--json" => (),
            "--file" | "--data-dir" | "--profile" => {
                let slot = match arg.as_str() {
                    "--file" => &mut path,
                    "--profile" => &mut input,
                    _ => &mut data,
                };
                if slot.is_some() {
                    return Err(Error("DUPLICATE_OPTION", arg));
                }
                *slot = Some(
                    args.next()
                        .ok_or_else(|| Error("MISSING_ARGUMENT", arg.clone()))?,
                );
            }
            _ => words.push(arg),
        }
    }
    if path.is_some() && input.is_some() {
        return Err(Error("SOURCE_CONFLICT", "选择一个来源".into()));
    }
    let args: Vec<_> = words.iter().map(String::as_str).collect();
    let cat = catalog();
    let home = data.map(PathBuf::from).map_or_else(paths::home, Ok)?;
    let manual = match args.as_slice() {
        ["startup", root] | ["workspace", root] => Some(*root),
        _ => None,
    };
    // Help is independent of installation discovery and never writes startup data.
    if matches!(
        args.as_slice(),
        ["version"] | ["--version"] | ["agent", "help"]
    ) {
        let mut info = json!({
            "version":env!("CARGO_PKG_VERSION"),
            "repository":env!("CARGO_PKG_REPOSITORY"),
            "slug":env!("CARGO_PKG_REPOSITORY").trim_start_matches("https://github.com/")
        });
        if args.as_slice() == ["agent", "help"] {
            info["guide"] = json!(include_str!("../AGENT-CLI.md"));
        }
        return Ok(info);
    }
    if matches!(args.as_slice(), ["help"] | ["--help"]) {
        return Ok(json!({
            "version":env!("CARGO_PKG_VERSION"),
            "commands":[
                "version", "agent help",
                "workspace [ROOT]", "startup [ROOT]", "status", "summary",
                "settings list", "settings get [PATH]", "menu", "diff OTHER_XML",
                "visibility list|reset", "visibility set ID auto|show|hide",
                "profile list", "profile matches LIVE_REV", "profile save NAME", "profile diff NAME",
                "profile note NAME REV text:NOTE",
                "profile rename NAME REV NEW_NAME", "profile trash NAME REV",
                "profile recycled", "profile recover ID REV NEW_NAME",
                "preview PATH VALUE", "rehearse PATH VALUE", "profile derive NAME PATH VALUE",
                "draft model|preview|rehearse REV [PATH=VALUE ...]",
                "draft compare REV live [PATH=VALUE ...]",
                "draft compare REV profile NAME [PATH=VALUE ...]",
                "draft save REV [PATH=VALUE ...] --profile NAME",
                "draft save-as REV NAME [PATH=VALUE ...]",
                "apply preview NAME LIVE_REV PROFILE_REV", "apply NAME LIVE_REV PROFILE_REV keep",
                "backup list", "backup create LIVE_REV", "restore preview BACKUP_ID LIVE_REV", "restore BACKUP_ID LIVE_REV BACKUP_REV",
                "protection LIVE_REV lock|unlock"
            ],
            "choices":"menu.items[].choices",
            "revisions":"workspace --profile NAME: model.liveRevision and model.revision",
            "switches":rdr2gm::edit::OPTIONS,
            "options":["--file XML | --profile NAME","--data-dir DIR","--json"]
        }));
    }
    if matches!(
        args.first(),
        Some(&"backup" | &"restore" | &"protection" | &"apply")
    ) || matches!(args.as_slice(), ["profile", "matches", ..])
    {
        if path.is_some() || input.is_some() {
            return Err(Error(
                "SOURCE_CONFLICT",
                "生效操作不接受 --file 或 --profile。".into(),
            ));
        }
        return deployment(&home, &args);
    }
    let ready = startup(&home, manual);
    if matches!(args.first(), Some(&"startup" | &"workspace"))
        && let Err(Error(
            code @ ("GAME_NOT_FOUND" | "SETTINGS_MISSING" | "SETTINGS_ACCESS" | "SETTINGS_INVALID"),
            message,
        )) = &ready
    {
        return Ok(json!({"idle":true,"issue":code,"message":message}));
    }
    let (root, baseline, initial) = ready?;
    let source = || -> Result<PathBuf> {
        match (&path, &input) {
            (Some(p), _) => Ok(p.into()),
            (_, Some(name)) => store::profile(&home, name),
            _ => paths::game(),
        }
    };
    let load = || Snapshot::load(&source()?);
    match args.as_slice() {
        ["startup"] | ["startup", _] => {
            Ok(json!({"root":root,"settings":paths::game()?,"idle":true}))
        }
        ["draft", "compare", rev, target @ ..] => {
            let before = load()?;
            if rdr2gm::edit::revision(&before.raw) != *rev {
                return Err(store::conflict());
            }
            let (reference, edits) = match target {
                ["live", edits @ ..] => (initial, edits),
                ["profile", name, edits @ ..] => {
                    (Snapshot::load(&store::profile(&home, name)?)?, edits)
                }
                _ => return Err(Error("USAGE", "请选择游戏当前配置或指定方案。".into())),
            };
            let current = if edits.is_empty() {
                before
            } else {
                rdr2gm::edit::batch(&before, edits)?.0
            };
            Ok(diff(&reference.fields, &current.fields))
        }
        ["draft", action, rev, entries @ ..] => {
            let (name, edits) = match *action {
                "save-as" => entries
                    .split_first()
                    .map(|(name, rest)| (Some(*name), rest))
                    .ok_or_else(|| Error("MISSING_ARGUMENT", "需要新方案名".into()))?,
                "save" => (
                    Some(input.as_deref().ok_or_else(|| {
                        Error("PROFILE_REQUIRED", "请选择离线方案，或使用另存为".into())
                    })?),
                    entries,
                ),
                "model" | "preview" | "rehearse" => (None, entries),
                _ => return Err(Error("USAGE", "未知草稿操作".into())),
            };
            let origin = source()?;
            let before = Snapshot::load(&origin)?;
            if rdr2gm::edit::revision(&before.raw) != *rev {
                return Err(store::conflict());
            }
            let (draft, changes) = rdr2gm::edit::batch(&before, edits)?;
            if *action == "model" {
                let mut model =
                    menu::menu_with_baseline(&cat, &draft.fields, &store::prefs(&home)?, &baseline);
                model["revision"] = json!(rev);
                model["liveRevision"] = json!(rdr2gm::edit::revision(&initial.raw));
                model["liveReadonly"] = json!(initial.readonly);
                model["upscaler"] = menu::mode(&cat, &draft.fields);
                model["api"] = json!(rdr2gm::config::val(&draft.fields, "advancedGraphics/API"));
                model["diff"] = changes;
                return Ok(model);
            }
            if let Some(name) = name {
                let saved =
                    store::save_batch(&home, &origin, &before, &draft, name, *action == "save")?;
                return Ok(
                    json!({"saved":saved,"diff":changes,"revision":rdr2gm::edit::revision(&draft.raw)}),
                );
            }
            if *action == "rehearse" {
                let trial = rdr2gm::rehearsal::Rehearsal::create(&home.join("trials"), &before)?;
                let backup = trial.run(&draft)?;
                return Ok(json!({"sandbox":true,"backup":backup,"restored":true,"diff":changes}));
            }
            Ok(changes)
        }
        ["preview", key, value] => Ok(rdr2gm::edit::preview(&load()?, key, value)?.1),
        ["profile", "derive", name, key, value] => {
            let (draft, changes) = rdr2gm::edit::preview(&load()?, key, value)?;
            let saved = store::save_profile(&home, name, &draft)?;
            Ok(json!({"saved":saved,"diff":changes}))
        }
        ["rehearse", key, value] => {
            let source = load()?;
            let (draft, changes) = rdr2gm::edit::preview(&source, key, value)?;
            let trial = rdr2gm::rehearsal::Rehearsal::create(&home.join("trials"), &source)?;
            let backup = trial.run(&draft)?;
            Ok(
                json!({"sandbox":true,"backup":backup,"changes":changes,"restored":true,"readonly":source.readonly}),
            )
        }
        ["status"] => Ok(json!({"idle":true})),
        ["settings", "list"] => Ok(cat),
        ["settings", "get"] => {
            let snap = load()?;
            Ok(json!({"count":snap.fields.len(),"fields":snap.fields,"readonly":snap.readonly}))
        }
        ["settings", "get", key] => load()?
            .fields
            .remove(*key)
            .ok_or_else(|| Error("UNKNOWN_PATH", key.to_string())),
        ["menu"] | ["visibility", "list"] | ["workspace"] | ["workspace", _] => {
            let live_revision = rdr2gm::edit::revision(&initial.raw);
            let live_readonly = initial.readonly;
            let game_api = json!(rdr2gm::config::val(&initial.fields, "advancedGraphics/API"));
            let snap = if path.is_none() && input.is_none() {
                initial
            } else {
                load()?
            };
            let mut model =
                menu::menu_with_baseline(&cat, &snap.fields, &store::prefs(&home)?, &baseline);
            model["revision"] = json!(rdr2gm::edit::revision(&snap.raw));
            model["liveRevision"] = json!(live_revision);
            model["liveReadonly"] = json!(live_readonly);
            model["gameApi"] = game_api;
            if input.is_some() {
                model["note"] = json!(store::profile_note(&snap.raw));
                let modified = source()?
                    .metadata()
                    .and_then(|m| m.modified())
                    .ok()
                    .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok());
                model["modifiedMs"] = json!(modified.map(|d| d.as_millis() as u64));
            }
            model["upscaler"] = menu::mode(&cat, &snap.fields);
            model["api"] = json!(rdr2gm::config::val(&snap.fields, "advancedGraphics/API"));
            if args[0] == "workspace" {
                return Ok(
                    json!({"fields":cat["fields"],"menu":cat["menu"],"model":model,"profiles":store::list(&home)?}),
                );
            }
            Ok(model)
        }
        ["visibility", "set", id, policy] => {
            menu::check(&cat, id, policy)?;
            let mut p = store::prefs(&home)?;
            if *policy == "auto" {
                p.remove(*id);
            } else {
                p.insert(id.to_string(), policy.to_string());
            }
            store::save_prefs(&home, &p)?;
            Ok(json!({"id":id,"policy":policy}))
        }
        ["visibility", "reset"] => {
            store::save_prefs(&home, &Default::default())?;
            Ok(json!({"reset":true}))
        }
        ["profile", "note", name, rev, text] if path.is_none() && input.is_none() => {
            let revision = store::annotate(&home, name, rev, text)?;
            Ok(json!({"revision": revision}))
        }
        ["profile", "list"] => Ok(json!(store::list(&home)?)),
        ["profile", "recycled"] => Ok(json!({"items":store::recycled(&home)?})),
        [
            "profile",
            op @ ("rename" | "trash" | "recover"),
            key,
            rev,
            tail @ ..,
        ] => {
            if path.is_some() || input.is_some() {
                return Err(Error(
                    "SOURCE_CONFLICT",
                    "方案管理不接受 --file 或 --profile。".into(),
                ));
            }
            let action = match (*op, tail) {
                ("rename", [name]) => store::PlanAction::Rename(name),
                ("trash", []) => store::PlanAction::Trash,
                ("recover", [name]) => store::PlanAction::Recover(name),
                _ => return Err(Error("USAGE", "请核对方案管理命令参数。".into())),
            };
            let key = store::move_plan(&home, key, rev, action)?;
            Ok(json!({"ok":true,"key":key}))
        }
        ["profile", "save", name] => Ok(json!({"saved":store::save_profile(&home,name,&load()?)?})),
        ["diff", other] => Ok(diff(
            &load()?.fields,
            &Snapshot::load(other.as_ref())?.fields,
        )),
        ["profile", "diff", name] => Ok(diff(
            &Snapshot::load(&store::profile(&home, name)?)?.fields,
            &load()?.fields,
        )),
        [] | ["summary"] => {
            let snap = load()?;
            let f = &snap.fields;
            let unknown: Vec<_> = f
                .keys()
                .filter(|k| {
                    !cat["fields"]
                        .as_array()
                        .unwrap()
                        .iter()
                        .any(|x| x["path"] == k.as_str())
                })
                .collect();
            Ok(
                json!({"source":source()?,"fields":f.len(),"readonly":snap.readonly,"unknown":unknown,"upscaler":menu::mode(&cat,f),"api":rdr2gm::config::val(f,"advancedGraphics/API")}),
            )
        }
        _ => Err(Error("USAGE", "请运行 rdr2gm help".into())),
    }
}
#[cfg(windows)]
fn desktop() -> Result<()> {
    use std::{
        io::Write,
        os::windows::process::CommandExt,
        process::{Command, Stdio},
    };
    let ps = PathBuf::from(
        std::env::var_os("SystemRoot").ok_or_else(|| Error("WINDOWS", "SystemRoot".into()))?,
    )
    .join("System32/WindowsPowerShell/v1.0/powershell.exe");
    let mut child=Command::new(ps).env("RDR2GM_APP",std::env::current_exe()?).args(["-NoLogo","-NoProfile","-NonInteractive","-STA","-Command","$s=[System.IO.StreamReader]::new([Console]::OpenStandardInput(),[Text.Encoding]::UTF8); & ([scriptblock]::Create($s.ReadToEnd()))"]).creation_flags(0x08000000).stdin(Stdio::piped()).spawn()?;
    let result = child
        .stdin
        .take()
        .unwrap()
        .write_all(include_bytes!("desktop.ps1"));
    let status = child.wait()?;
    result?;
    if !status.success() {
        return Err(Error("DESKTOP", "窗口启动失败".into()));
    }
    Ok(())
}
fn main() {
    #[cfg(windows)]
    if std::env::args_os().len() == 1
        || std::env::args_os().nth(1).as_deref() == Some(std::ffi::OsStr::new("desktop"))
    {
        if let Err(err) = desktop() {
            if std::env::var_os("RDR2GM_TEST_MODE").as_deref()
                == Some(std::ffi::OsStr::new("render"))
            {
                eprintln!("{err:?}");
            } else {
                rdr2gm::guard::notify(&err.1);
            }
            std::process::exit(1)
        }
        return;
    }
    match run() {
        Ok(value) => println!("{value}"),
        Err(Error(code, message)) => {
            eprintln!("{}", json!({"error":code,"message":message}));
            std::process::exit(1)
        }
    }
}
