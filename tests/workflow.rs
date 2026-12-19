#![cfg(windows)]
use rdr2gm::{
    config::{Snapshot, parse},
    deploy, edit, store,
};
use std::{
    fs,
    time::{SystemTime, UNIX_EPOCH},
};

#[test]
fn preview_matches_deployment_and_backup_is_exact() {
    let root = std::env::temp_dir().join(format!(
        "rdr2gm-cycle-{}-{}",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    fs::create_dir(&root).unwrap();
    let home = root.join("portable");
    let target = root.join("system.xml");
    let original = concat!(
        "﻿<rage__fwuiSystemSettingsCollection>",
        "<version value='37'/><!-- local -->",
        "<graphics><textureQuality future='keep'>kSettingLevel_Low</textureQuality><future value='9'/></graphics>",
        "<advancedGraphics><motionBlur value='false'/></advancedGraphics></rage__fwuiSystemSettingsCollection>"
    );
    fs::write(&target, original).unwrap();
    let live = Snapshot::load(&target).unwrap();
    let raw = original
        .replace("local", "profile")
        .replace("value='9'", "value='1'");
    let plan = Snapshot {
        fields: parse(&raw).unwrap(),
        raw,
        readonly: false,
    };
    let (draft, _) = edit::batch(
        &plan,
        &[
            "graphics/textureQuality=kSettingLevel_High",
            "advancedGraphics/motionBlur=true",
        ],
    )
    .unwrap();
    let saved = store::save_profile(&home, "影院 2", &draft).unwrap();
    let rev = edit::revision(original);
    let source = edit::revision(&draft.raw);
    let expected = deploy::merged(&live, &draft).unwrap();
    assert_eq!(
        expected.raw,
        original
            .replace("Level_Low", "Level_High")
            .replace("false", "true")
    );
    deploy::set_readonly(&home, &target, &rev, true).unwrap();
    fs::write(&saved, original).unwrap();
    assert_eq!(
        deploy::apply(&home, &target, "影院 2", &source, &rev)
            .unwrap_err()
            .0,
        "CONFLICT"
    );
    assert_eq!(fs::read(&target).unwrap(), original.as_bytes());
    fs::write(&saved, &draft.raw).unwrap();
    let backup = deploy::apply(&home, &target, "影院 2", &source, &rev).unwrap();
    assert_eq!(fs::read(backup).unwrap(), original.as_bytes());
    assert_eq!(fs::read(&target).unwrap(), expected.raw.as_bytes());
    assert!(target.metadata().unwrap().permissions().readonly());
    assert_eq!(
        deploy::apply(&home, &target, "影院 2", &source, &rev)
            .unwrap_err()
            .0,
        "CONFLICT"
    );
    let id = deploy::list(&home).unwrap().remove(0);
    let undo = deploy::restore(&home, &target, &id, &rev, &edit::revision(&expected.raw)).unwrap();
    assert_eq!(fs::read(undo).unwrap(), expected.raw.as_bytes());
    assert_eq!(fs::read(&target).unwrap(), original.as_bytes());
    assert!(target.metadata().unwrap().permissions().readonly());
    deploy::set_readonly(&home, &target, &rev, false).unwrap();
    fs::remove_dir_all(root).unwrap();
}

#[test]
fn recycle_preserves_both_versions_and_never_overwrites() {
    use store::PlanAction::{Recover, Rename, Trash};
    let home = std::env::temp_dir().join(format!(
        "rdr2gm-bin-{}-{}",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    fs::create_dir_all(home.join("profiles")).unwrap();
    let first = "<!-- original -->";
    let second = "<!-- next -->";
    let path = store::profile(&home, "雨夜 1").unwrap();
    fs::write(&path, first).unwrap();
    let rev = edit::revision(first);
    assert!(store::move_plan(&home, "雨夜 1", "stale", Trash).is_err());
    assert!(store::move_plan(&home, "雨夜 1", &rev, Rename("../bad")).is_err());
    let id = store::move_plan(&home, "雨夜 1", &rev, Trash).unwrap();
    assert!(store::list(&home).unwrap().is_empty());
    fs::write(&path, second).unwrap();
    assert!(store::move_plan(&home, &id, &rev, Recover("雨夜 1")).is_err());
    assert_eq!(fs::read_to_string(&path).unwrap(), second);
    let other = store::move_plan(&home, "雨夜 1", &edit::revision(second), Trash).unwrap();
    assert_eq!(store::recycled(&home).unwrap().len(), 2);
    assert!(store::move_plan(&home, &id, "stale", Recover("雨夜 1")).is_err());
    store::move_plan(&home, &id, &rev, Recover("雨夜 1")).unwrap();
    store::move_plan(&home, &other, &edit::revision(second), Recover("副本")).unwrap();
    assert!(store::move_plan(&home, "雨夜 1", &rev, Rename("副本")).is_err());
    store::move_plan(&home, "雨夜 1", &rev, Rename("原件")).unwrap();
    assert_eq!(
        fs::read_to_string(store::profile(&home, "原件").unwrap()).unwrap(),
        first
    );
    assert_eq!(
        fs::read_to_string(store::profile(&home, "副本").unwrap()).unwrap(),
        second
    );
    assert!(store::recycled(&home).unwrap().is_empty());
    fs::remove_dir_all(home).unwrap();
}

#[test]
fn recovery_preview_checks_both_files_and_handles_unreadable_live_xml() {
    let home = std::env::temp_dir().join(format!(
        "rdr2gm-preview-{}-{}",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    fs::create_dir(&home).unwrap();
    let live = home.join("system.xml");
    let raw = "<rage__fwuiSystemSettingsCollection><version value='37'/><graphics><textureQuality>kSettingLevel_Low</textureQuality></graphics></rage__fwuiSystemSettingsCollection>";
    let changed = raw.replace("Low", "High");
    fs::write(&live, raw).unwrap();
    let rev = edit::revision(raw);
    let backup = deploy::backup(&home, &live, &rev).unwrap();
    let ids = deploy::list(&home).unwrap();
    let id = ids[0].as_str();
    let same = deploy::restore_preview(&home, &live, id, &rev).unwrap();
    assert_eq!(same["identical"], true);
    let formatted = format!("{raw}\n");
    fs::write(&live, &formatted).unwrap();
    let pretty = deploy::restore_preview(&home, &live, id, &edit::revision(&formatted)).unwrap();
    assert_eq!(pretty["identical"], false);
    assert_eq!(pretty["diff"]["count"], 0);
    fs::write(&live, &changed).unwrap();
    let current = edit::revision(&changed);
    let p = deploy::restore_preview(&home, &live, id, &current).unwrap();
    assert_eq!(p["diff"]["count"], 1);
    let source = p["backupRevision"].as_str().unwrap();
    fs::write(&backup, &changed).unwrap();
    assert_eq!(
        deploy::restore(&home, &live, id, source, &current)
            .unwrap_err()
            .0,
        "CONFLICT"
    );
    assert_eq!(fs::read_to_string(&live).unwrap(), changed);
    fs::write(&backup, raw).unwrap();
    fs::write(&live, "<broken>").unwrap();
    assert_eq!(
        deploy::restore(&home, &live, id, source, &current)
            .unwrap_err()
            .0,
        "CONFLICT"
    );
    assert_eq!(deploy::list(&home).unwrap().len(), 1);
    let damaged = deploy::live_revision(&live).unwrap();
    let rescue = deploy::restore_preview(&home, &live, id, &damaged).unwrap();
    assert_eq!(rescue["currentReadable"], false);
    assert!(rescue["diff"].is_null());
    let copy = deploy::restore(&home, &live, id, source, &damaged).unwrap();
    assert_eq!(fs::read_to_string(copy).unwrap(), "<broken>");
    assert_eq!(fs::read_to_string(&live).unwrap(), raw);
    fs::remove_dir_all(home).unwrap();
}
