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
