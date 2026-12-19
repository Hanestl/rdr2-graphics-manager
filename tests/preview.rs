use rdr2gm::{
    config::{Snapshot, parse},
    edit::preview,
};
#[test]
fn edit_only_the_requested_literal() {
    let raw="\u{feff}<rage__fwuiSystemSettingsCollection>\r\n<version value='37'/><!-- 注释 --><advancedGraphics><motionBlur flag='false' value = 'false'/><unknown value='0.300000'/></advancedGraphics></rage__fwuiSystemSettingsCollection>".to_string();
    let source = Snapshot {
        fields: parse(&raw).unwrap(),
        raw: raw.clone(),
        readonly: true,
    };
    let key = "advancedGraphics/motionBlur";
    let (same, none) = preview(&source, key, "false").unwrap();
    assert_eq!(same.raw, raw);
    assert_eq!(none["count"], 0);
    let (changed, result) = preview(&source, key, "true").unwrap();
    assert_eq!(result["count"], 1);
    assert_eq!(
        changed.raw,
        raw.replace("value = 'false'", "value = 'true'")
    );
    assert!(preview(&source, "graphics/dlssIndex", "true").is_err());
    assert!(preview(&source, key, "1").is_err());
}

#[test]
fn batch_is_all_or_nothing() {
    let raw="<rage__fwuiSystemSettingsCollection><version value='37'/><video><pauseOnFocusLoss value='false'/></video><advancedGraphics><motionBlur value='true'/></advancedGraphics></rage__fwuiSystemSettingsCollection>".to_owned();
    let src = Snapshot {
        fields: parse(&raw).unwrap(),
        raw: raw.clone(),
        readonly: true,
    };
    let edits = [
        "video/pauseOnFocusLoss=true",
        "advancedGraphics/motionBlur=false",
    ];
    let (draft, changes) = rdr2gm::edit::batch(&src, &edits).unwrap();
    assert_eq!(changes["count"], 2);
    assert_eq!(
        draft.raw,
        raw.replace("Loss value='false'", "Loss value='true'")
            .replace("Blur value='true'", "Blur value='false'")
    );
    for bad in [
        edits[0],
        "graphics/taa=true",
        "advancedGraphics/motionBlur=99",
    ] {
        assert!(rdr2gm::edit::batch(&src, &[edits[0], bad]).is_err());
        assert_eq!(src.raw, raw);
    }
}

#[test]
fn mixed_draft_preserves_literal_boundaries_and_custom_values() {
    let raw="<rage__fwuiSystemSettingsCollection>\r\n<version value='37'/><graphics><textureQuality extra='keep'>kSettingLevel_Ultra</textureQuality><!--kSettingLevel_Ultra--><shadowQuality>kSettingLevel_Future</shadowQuality><anisotropicFiltering value='4'/></graphics><video><tripleBuffered value='false'/></video></rage__fwuiSystemSettingsCollection>".to_string();
    let source = Snapshot {
        fields: parse(&raw).unwrap(),
        raw: raw.clone(),
        readonly: true,
    };
    let (result, changes) = rdr2gm::edit::batch(
        &source,
        &[
            "graphics/textureQuality=kSettingLevel_High",
            "video/tripleBuffered=true",
            "graphics/anisotropicFiltering=2",
        ],
    )
    .unwrap();
    assert_eq!(changes["count"], 3);
    assert_eq!(
        result.raw,
        raw.replacen("kSettingLevel_Ultra", "kSettingLevel_High", 1)
            .replace("value='4'", "value='2'")
            .replace("value='false'", "value='true'")
    );
    assert!(rdr2gm::edit::choices(&source.fields, "graphics/shadowQuality").is_empty());
    for (k, v) in [
        ("graphics/shadowQuality", "kSettingLevel_Low"),
        ("graphics/textureQuality", "true"),
        ("graphics/anisotropicFiltering", "16"),
        ("graphics/taa", "kSettingLevel_High"),
    ] {
        assert!(preview(&source, k, v).is_err());
    }
}
