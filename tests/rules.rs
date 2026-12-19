use rdr2gm::{
    catalog,
    config::{Snapshot, parse, val},
    edit::{batch, batch_with_baseline, choices, preview, transfer_entries},
    menu,
};

fn sample(d: &str, q: &str, f: &str) -> Snapshot {
    let raw = format!(
        r#"<rage__fwuiSystemSettingsCollection><version value="37"/>
    <graphics><dlssIndex value="{d}"/><dlssQuality value="{q}"/><fsr2Index value="{f}"/>
    <fsr2Sharpen value="0.000000"/><dlssSharpen value="1.000000"/>
    <taa>kSettingLevel_Low</taa><fxaaEnabled value="true"/><msaa value="2"/></graphics>
    <advancedGraphics><API>kSettingAPI_Vulkan</API><sharpenIntensity value="0.000000"/>
    <reflectionMSAA value="1"/><grassLod value="1.5"/><lodScale value="0.750000"/>
    <motionBlur value="true"/></advancedGraphics><!--keep--></rage__fwuiSystemSettingsCollection>"#
    );
    Snapshot {
        fields: parse(&raw).unwrap(),
        raw,
        readonly: true,
    }
}

#[test]
fn restores_only_known_pre_upscale_aa() {
    let src = sample("0", "5", "0");
    let (on, changes) =
        batch(&src, &["graphics/fsr2Sharpen=0.05", "graphics/fsr2Index=3"]).unwrap();
    assert_eq!(changes["count"], 5);
    for (key, v) in [
        ("graphics/taa", "kSettingLevel_High"),
        ("graphics/fxaaEnabled", "false"),
        ("graphics/msaa", "0"),
        ("graphics/dlssQuality", "5"),
        ("graphics/dlssIndex", "0"),
    ] {
        assert_eq!(val(&on.fields, key), Some(v));
    }
    assert!(preview(&on, "graphics/msaa", "2").is_err());
    assert!(preview(&on, "advancedGraphics/sharpenIntensity", "4").is_ok());
    let (back, changed) =
        batch(&src, &["graphics/fsr2Sharpen=0.05", "graphics/fsr2Index=0"]).unwrap();
    assert_eq!(changed["count"], 1);
    assert_eq!(val(&back.fields, "graphics/fsr2Sharpen"), Some("0.050000"));
    let off = ["graphics/fsr2Index=0"];
    let (unknown, delta) = batch(&on, &off).unwrap();
    assert_eq!(delta["count"], 1);
    assert_eq!(val(&unknown.fields, "graphics/msaa"), Some("0"));
    let (restored, _) = batch_with_baseline(&on, &off, Some(&src.fields)).unwrap();
    assert_eq!(restored.raw, src.raw.replacen("0.000000", "0.050000", 1));
}

#[test]
fn dlss_uses_pair_and_preserves_manual_or_unknown_literals() {
    for (q, index) in [("0", "5"), ("2", "3")] {
        let src = sample("0", q, "0");
        assert_eq!(menu::mode(&catalog(), &src.fields)["active"], "dlss");
        assert_eq!(
            preview(&src, "graphics/dlssIndex", index).unwrap().0.raw,
            src.raw
        );
        assert!(preview(&src, "graphics/fsr2Index", "2").is_err());
        let (off, _) = preview(&src, "graphics/dlssIndex", "0").unwrap();
        assert_eq!(val(&off.fields, "graphics/dlssQuality"), Some("5"));
    }
    let src = sample("7", "9", "0");
    assert!(choices(&src.fields, "graphics/dlssIndex").is_empty());
    assert!(preview(&src, "graphics/fsr2Index", "1").is_err());
    let (draft, changes) = preview(&src, "advancedGraphics/motionBlur", "false").unwrap();
    assert_eq!(changes["count"], 1);
    assert_eq!(
        draft.raw,
        src.raw
            .replace(r#"motionBlur value="true""#, r#"motionBlur value="false""#)
    );
}

#[test]
fn hidden_graphics_are_read_only_and_independent_of_list_preferences() {
    let src = sample("0", "5", "0");
    let raw = src.raw.replace(
        "</advancedGraphics>",
        "<waterLightingQuality>kSettingLevel_Ultra</waterLightingQuality><unknown value='private'/></advancedGraphics>",
    );
    let source = Snapshot {
        fields: parse(&raw).unwrap(),
        raw,
        readonly: true,
    };
    let prefs = [("graphics/taa".into(), "hide".into())].into();
    let model = menu::menu(&catalog(), &source.fields, &prefs);
    let fields = model["hiddenFields"].as_array().unwrap();
    assert_eq!(fields.len(), 1);
    let key = "advancedGraphics/waterLightingQuality";
    assert_eq!(fields[0]["path"], key);
    assert_eq!(fields[0]["value"], "kSettingLevel_Ultra");
    assert!(preview(&source, key, "kSettingLevel_High").is_err());
}

#[test]
fn only_listed_ticks_are_writable() {
    let src = sample("0", "5", "0");
    for (key, n, bad) in [
        ("graphics/msaa", 3, "3"),
        ("advancedGraphics/reflectionMSAA", 3, "3"),
        ("advancedGraphics/grassLod", 11, "0.6"),
        ("advancedGraphics/lodScale", 6, "1.01"),
        ("advancedGraphics/sharpenIntensity", 81, "0.051"),
        ("graphics/fsr2Index", 4, "4"),
    ] {
        assert_eq!(choices(&src.fields, key).len(), n);
        assert!(preview(&src, key, bad).is_err());
    }
    let (same, _) = preview(&src, "advancedGraphics/grassLod", "1.500000").unwrap();
    assert_eq!(same.raw, src.raw);
}

#[test]
fn transfer_keeps_local_api_and_inactive_sharpening() {
    let src = sample("0", "5", "0");
    let (profile, _) = batch(
        &src,
        &[
            "advancedGraphics/API=kSettingAPI_DX12",
            "graphics/dlssIndex=3",
            "graphics/dlssSharpen=0.75",
        ],
    )
    .unwrap();
    let entries = transfer_entries(&src, &profile).unwrap();
    let (merged, _) = batch(
        &src,
        &entries.iter().map(String::as_str).collect::<Vec<_>>(),
    )
    .unwrap();
    assert_eq!(
        merged.raw,
        profile
            .raw
            .replace("kSettingAPI_DX12", "kSettingAPI_Vulkan")
    );
    assert_eq!(val(&merged.fields, "graphics/dlssQuality"), Some("2"));
    assert_eq!(
        val(&merged.fields, "graphics/fsr2Sharpen"),
        Some("0.000000")
    );
}
