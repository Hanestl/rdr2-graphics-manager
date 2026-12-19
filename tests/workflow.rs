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
fn matches_rank_only_applicable_changes_and_isolate_bad_profiles() {
    let dir = std::env::temp_dir().join(format!(
        "rdr2gm-match-{}-{}",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let raw = concat!(
        "<rage__fwuiSystemSettingsCollection><version value='37'/>",
        "<graphics><textureQuality>kSettingLevel_Low</textureQuality></graphics>",
        "<advancedGraphics><API>kSettingAPI_DX12</API></advancedGraphics>",
        "</rage__fwuiSystemSettingsCollection>"
    );
    let live = Snapshot {
        fields: parse(raw).unwrap(),
        raw: raw.into(),
        readonly: true,
    };
    let report = || deploy::profile_matches(&dir, &live).unwrap();
    assert_eq!(report()["items"], serde_json::json!([]));
    fs::create_dir_all(dir.join("profiles")).unwrap();
    let profile = |name| store::profile(&dir, name).unwrap();
    fs::write(profile("A"), raw.replace("Low", "High")).unwrap();
    fs::write(profile("B"), raw.replace("DX12", "Vulkan")).unwrap();
    fs::write(profile("C"), raw).unwrap();
    fs::write(profile("D"), "<broken").unwrap();
    fs::write(profile("E"), raw.replace("textureQuality", "other")).unwrap();
    let result = report();
    assert_eq!(result["matched"], 2);
    assert_eq!(result["unavailable"], 2);
    let rows = &result["items"];
    assert_eq!(rows[0]["name"], "B");
    assert!(rows[0]["modifiedMs"].is_u64());
    assert_eq!(rows[1]["name"], "C");
    assert_eq!(rows[2]["count"], 1);
    let change = &rows[2]["changes"][0];
    assert_eq!(change["before"]["value"], "kSettingLevel_Low");
    assert_eq!(change["after"]["value"], "kSettingLevel_High");
    assert_eq!(rows[3]["issue"], "INVALID_XML");
    assert_eq!(rows[4]["issue"], "NO_SHARED_SETTINGS");
    assert!(!dir.join("backups").exists());
    fs::remove_dir_all(dir).unwrap();
}

#[test]
fn notes_follow_the_file_and_never_change_graphics() {
    use store::PlanAction::{Recover, Rename, Trash};
    let dir = std::env::temp_dir().join(format!(
        "rdr2gm-note-{}-{}",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let raw = concat!(
        "<rage__fwuiSystemSettingsCollection><version value='37'/>",
        "<graphics><textureQuality>kSettingLevel_Low</textureQuality></graphics>",
        "<advancedGraphics><API>kSettingAPI_DX12</API></advancedGraphics>",
        "</rage__fwuiSystemSettingsCollection><!-- keep -->\r\n"
    );
    fs::create_dir_all(dir.join("profiles")).unwrap();
    let path = store::profile(&dir, "A").unwrap();
    fs::write(&path, raw).unwrap();
    let rev = edit::revision(raw);
    let text = "雨夜 -- <街景> & 拍照";
    let r = store::annotate(&dir, "A", &rev, &format!("text:{text}")).unwrap();
    assert!(store::annotate(&dir, "A", &rev, "text:old").is_err());
    assert!(store::annotate(&dir, "A", &r, &format!("text:{}", "a".repeat(121))).is_err());
    let plan = Snapshot::load(&path).unwrap();
    assert_eq!(store::profile_note(&plan.raw), text);
    assert_eq!(plan.fields, parse(raw).unwrap());
    let copy = store::save_profile(&dir, "copy", &plan).unwrap();
    store::move_plan(&dir, "A", &r, Rename("B")).unwrap();
    let id = store::move_plan(&dir, "B", &r, Trash).unwrap();
    assert_eq!(store::recycled(&dir).unwrap()[0]["note"], text);
    fs::write(&path, raw).unwrap();
    store::move_plan(&dir, &id, &r, Recover("C")).unwrap();
    assert_eq!(store::annotate(&dir, "C", &r, "text:").unwrap(), rev);
    assert_eq!(
        fs::read_to_string(store::profile(&dir, "C").unwrap()).unwrap(),
        raw
    );
    assert_eq!(fs::read_to_string(copy).unwrap(), plan.raw);
    assert_eq!(fs::read_to_string(path).unwrap(), raw);
    fs::remove_dir_all(dir).unwrap();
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

fn upscale(index: &str, quality: &str, fsr: &str) -> Snapshot {
    let raw = format!(
        r#"<rage__fwuiSystemSettingsCollection><version value="37"/><graphics>
        <dlssIndex value="{index}"/><dlssQuality value="{quality}"/><fsr2Index value="{fsr}"/>
        <dlssSharpen value="0.250000"/><taa>kSettingLevel_High</taa>
        <fxaaEnabled value="false"/><msaa value="0"/></graphics></rage__fwuiSystemSettingsCollection>"#
    );
    Snapshot {
        fields: parse(&raw).unwrap(),
        raw,
        readonly: false,
    }
}

fn dlss_row(source: &Snapshot) -> serde_json::Value {
    let model = rdr2gm::menu::menu(&rdr2gm::catalog(), &source.fields, &Default::default());
    model["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|row| row["id"] == "graphics/dlssIndex")
        .unwrap()
        .clone()
}

#[test]
fn b02_menu_round_trips_through_saved_profiles() {
    let home = std::env::temp_dir().join(format!(
        "rdr2gm-b02-{}-{}",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let mut source = upscale("0", "5", "0");
    let row = dlss_row(&source);
    assert_eq!(
        row["choices"],
        serde_json::json!(["0", "1", "2", "3", "4", "5", "6"])
    );
    for (index, quality, label) in [
        ("1", "6", "自动"),
        ("2", "4", "超高质量"),
        ("3", "2", "质量"),
        ("4", "1", "平衡"),
        ("5", "0", "性能"),
        ("6", "3", "超高性能"),
        ("0", "5", "关闭"),
    ] {
        assert_eq!(row["choiceLabels"][index.parse::<usize>().unwrap()], label);
        let (draft, _) = edit::preview(&source, "graphics/dlssIndex", index).unwrap();
        assert_eq!(draft.raw, upscale(index, quality, "0").raw);
        let saved = store::save_profile(&home, &format!("B02-{index}"), &draft).unwrap();
        let profile = Snapshot::load(&saved).unwrap();
        assert_eq!(dlss_row(&profile)["current"], index);
        assert_eq!(deploy::merged(&source, &profile).unwrap().raw, draft.raw);
        source = profile;
    }
    fs::remove_dir_all(home).unwrap();
}

#[test]
fn dlss_legacy_pairs_are_not_rewritten_until_the_selection_changes() {
    let off = upscale("0", "5", "0");
    for (d, q, logical) in [
        ("2", "2", "3"),
        ("0", "2", "3"),
        ("0", "0", "5"),
        ("3", "1", "4"),
        ("4", "0", "5"),
        ("5", "3", "6"),
    ] {
        let old = upscale(d, q, "0");
        assert_eq!(dlss_row(&old)["current"], logical);
        let (same, _) = edit::preview(&old, "graphics/dlssIndex", logical).unwrap();
        assert_eq!(same.raw, old.raw);
        assert_eq!(
            deploy::merged(&off, &old).unwrap().raw,
            upscale(logical, q, "0").raw
        );
    }
}

#[test]
fn fsr_masks_dormant_dlss_and_switches_without_reviving_it() {
    let fsr = upscale("5", "0", "2");
    let off = upscale("0", "5", "0");
    let performance = upscale("5", "0", "0");
    assert_eq!(dlss_row(&fsr)["current"], "0");
    assert_eq!(
        rdr2gm::menu::mode(&rdr2gm::catalog(), &fsr.fields)["active"],
        "fsr2"
    );
    assert_eq!(deploy::merged(&fsr, &off).unwrap().raw, off.raw);
    assert_eq!(
        deploy::merged(&fsr, &performance).unwrap().raw,
        performance.raw
    );
    assert_eq!(
        deploy::merged(&performance, &fsr).unwrap().raw,
        upscale("0", "5", "2").raw
    );
    assert!(edit::batch(&off, &["graphics/fsr2Index=2", "graphics/dlssIndex=5"]).is_err());
    let (draft, _) = edit::batch(
        &performance,
        &["graphics/dlssIndex=0", "graphics/dlssSharpen=0.75"],
    )
    .unwrap();
    assert_eq!(draft.raw, off.raw.replace("0.250000", "0.750000"));
}
