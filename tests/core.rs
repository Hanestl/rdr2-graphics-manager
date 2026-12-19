use rdr2gm::{
    catalog,
    config::{diff, parse, val},
    menu, store,
};
fn sample(body: &str) -> String {
    format!(
        "<rage__fwuiSystemSettingsCollection><version value='37'/>{body}</rage__fwuiSystemSettingsCollection>"
    )
}
#[test]
fn fields_survive() {
    let left = parse(&sample(
        "<future><v extra='yes' value='0.350000'/><x>abc&amp;def</x></future>",
    ))
    .unwrap();
    assert_eq!(val(&left, "future/x"), Some("abc&def"));
    assert_eq!(left["future/v"]["attributes"]["extra"], "yes");
    let right = parse(&sample("<future><v>0.350000</v><z/></future>")).unwrap();
    let changes = diff(&left, &right);
    assert_eq!(changes["count"], 3);
    for (i, k) in ["changed", "removed", "added"].iter().enumerate() {
        assert_eq!(changes["changes"][i]["kind"], *k)
    }
}
#[test]
fn reject_ambiguous_or_unsupported() {
    for (input, code) in [
        (sample("<x/><x/>"), "DUPLICATE_PATH"),
        (sample("<x value='a'>b</x>"), "AMBIGUOUS_VALUE"),
        (sample("").replace("37", "38"), "UNSUPPORTED_VERSION"),
        ("<something/>".into(), "WRONG_ROOT"),
        ("<unclosed>".into(), "INVALID_XML"),
        (
            format!(
                "<!DOCTYPE foo [<!ENTITY x SYSTEM 'file:///nonexistent'>]>{}",
                sample("<x>&x;</x>")
            ),
            "INVALID_XML",
        ),
    ] {
        assert_eq!(parse(&input).unwrap_err().0, code)
    }
}
#[test]
fn preferences_do_not_mutate_xml() {
    let c = catalog();
    let f=parse(&sample("<videoCardDescription>AMD Radeon</videoCardDescription><graphics><dlssIndex value='2'/></graphics>")).unwrap();
    let before = f.clone();
    let mut p = menu::Preferences::new();
    let dl = "graphics/dlssIndex";
    let r = "video/ReflexSettings";
    let visible = |prefs: &menu::Preferences, id: &str| {
        menu::menu(&c, &f, prefs)["items"]
            .as_array()
            .unwrap()
            .iter()
            .find(|m| m["id"] == id)
            .unwrap()["visible"]
            == true
    };
    assert!(visible(&p, dl));
    assert!(!visible(&p, r));
    p.insert(dl.into(), "hide".into());
    p.insert(r.into(), "show".into());
    assert!(!visible(&p, dl));
    assert!(visible(&p, r));
    assert_eq!(f, before);
    assert_eq!(menu::mode(&c, &f)["candidate"], serde_json::Value::Null);
}
#[test]
fn profile_and_preference_ids_are_validated() {
    for name in ["../oops", "a/b", "..", "", r"D:data", "test:bad"] {
        assert!(store::profile(std::path::Path::new("data"), name).is_err())
    }
    let c = catalog();
    assert!(menu::check(&c, "graphics/taa", "oops").is_err());
    assert!(menu::check(&c, "unknown", "hide").is_err());
    let ids: std::collections::BTreeSet<_> = c["menu"]
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v["id"].as_str().unwrap())
        .collect();
    assert_eq!(ids.len(), 57);
}

#[test]
fn upscaling_preserves_manual_values_and_separates_mouse_quirks() {
    for (d, q, f, active) in [
        ("2", "2", "0", "dlss"),
        ("0", "5", "1", "fsr2"),
        ("0", "5", "0", "off"),
        ("9", "9", "9", "unknown"),
    ] {
        let fields = parse(&sample(&format!(r#"<graphics><dlssIndex value="{d}"/><dlssQuality value="{q}"/><fsr2Index value="{f}"/><taa>kSettingLevel_Low</taa><fxaaEnabled value="true"/><msaa value="2"/></graphics>"#))).unwrap();
        let before = fields.clone();
        let prefs = [
            ("graphics/taa".into(), "hide".into()),
            ("graphics/fsr2Sharpen".into(), "show".into()),
        ]
        .into();
        let model = menu::menu(&catalog(), &fields, &prefs);
        let item = |id: &str| {
            model["items"]
                .as_array()
                .unwrap()
                .iter()
                .find(|i| i["id"] == id)
                .unwrap()
        };
        let taa = item("graphics/taa");
        assert_eq!(taa["visible"], false);
        assert_eq!(taa["raw"]["graphics/taa"], "kSettingLevel_Low");
        let source = &taa["upscaleView"]["source"];
        assert!(source["label"].is_null());
        if active == "unknown" {
            assert!(source.is_null());
        } else {
            assert_eq!(source["disabled"], active != "off");
            assert_eq!(
                item("graphics/fsr2Sharpen")["upscaleView"]["source"]["disabled"],
                active != "fsr2"
            );
        }
        for mode in ["dlss", "fsr2"] {
            assert_eq!(taa["upscaleView"][mode]["label"], "高");
            assert_eq!(taa["upscaleView"][mode]["disabled"], true);
            for id in [
                "graphics/msaa",
                "graphics/fxaaEnabled",
                "advancedGraphics/scalingMode",
            ] {
                assert_eq!(item(id)["upscaleView"][mode]["label"], "关闭");
            }
            assert_eq!(
                item("graphics/dlssSharpen")["upscaleView"][mode]["disabled"],
                mode != "dlss"
            );
            assert_eq!(
                item("graphics/fsr2Sharpen")["upscaleView"][mode]["disabled"],
                mode != "fsr2"
            );
            assert_eq!(
                item("advancedGraphics/sharpenIntensity")["upscaleView"][mode]["disabled"],
                false
            );
        }
        assert_eq!(before, fields);
    }
}

#[test]
fn first_config_controls_menu_across_profiles_and_restarts() {
    let base=parse(&sample("<video><ReflexSettings>kSettingReflex_Off</ReflexSettings><screenWidth value='1920'/></video><graphics><dlssIndex value='0'/></graphics><videoCardDescription>AMD Radeon</videoCardDescription>")).unwrap();
    let profile = parse(&sample(
        "<graphics><taa>kSettingLevel_High</taa></graphics>",
    ))
    .unwrap();
    let keys = base.keys().cloned().collect();
    let cat = catalog();
    let render = |p| menu::menu_with_baseline(&cat, &profile, &p, &keys);
    let model = render(Default::default());
    let shown: Vec<_> = model["items"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|r| r["visible"] == true)
        .map(|r| r["zh"].as_str().unwrap())
        .collect();
    assert_eq!(shown, ["分辨率", "NVIDIA Reflex 低延迟", "NVIDIA DLSS"]);
    let changed = render(
        [
            ("graphics/taa".into(), "show".into()),
            ("graphics/dlssIndex".into(), "hide".into()),
        ]
        .into(),
    );
    assert_ne!(changed, model);
    assert_eq!(render(Default::default()), model);
}
#[test]
fn installation_precedes_settings_and_rejects_a_directory_as_exe() {
    let dir = std::env::temp_dir().join(format!("rdr2gm startup {}", std::process::id()));
    std::fs::create_dir(&dir).unwrap();
    let file = dir.join("system.xml");
    let exe = dir.join("RDR2.exe");
    let probe = || rdr2gm::paths::check_files(Some(&dir), &file);
    std::fs::create_dir(&exe).unwrap();
    assert_eq!(probe().unwrap_err().0, "GAME_NOT_FOUND");
    std::fs::remove_dir(&exe).unwrap();
    std::fs::write(&exe, []).unwrap();
    assert_eq!(probe().unwrap_err().0, "SETTINGS_MISSING");
    std::fs::write(&file, sample("")).unwrap();
    probe().unwrap();
    std::fs::remove_file(file).unwrap();
    std::fs::remove_file(exe).unwrap();
    std::fs::remove_dir(dir).unwrap();
}
