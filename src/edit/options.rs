use crate::config::{Fields, val};
use serde_json::{Value, json};

pub const OPTIONS: &[&str] = &[
    "video/tripleBuffered",
    "video/pauseOnFocusLoss",
    "video/constrainMousePointer",
    "graphics/fxaaEnabled",
    "advancedGraphics/locked",
    "advancedGraphics/volumetricsRaymarchResolutionUnclamped",
    "advancedGraphics/ssaoFullScreenEnabled",
    "advancedGraphics/motionBlur",
    "advancedGraphics/shadowLongShadows",
    "advancedGraphics/treeTessellationEnabled",
];

pub(super) const DLSS: &str = "graphics/dlssIndex";
pub(super) const QUALITY: &str = "graphics/dlssQuality";
pub(super) const FSR: &str = "graphics/fsr2Index";
pub(super) const AA: [(&str, &str); 3] = [
    ("graphics/taa", "kSettingLevel_High"),
    ("graphics/fxaaEnabled", "false"),
    ("graphics/msaa", "0"),
];

const LEVELS: &[&str] = &[
    "kSettingLevel_Low",
    "kSettingLevel_Medium",
    "kSettingLevel_High",
    "kSettingLevel_Ultra",
];
const FOUR_LEVELS: &[&str] = &[
    "graphics/textureQuality",
    "graphics/lightingQuality",
    "graphics/ambientLightingQuality",
    "graphics/shadowQuality",
    "graphics/farShadowQuality",
    "advancedGraphics/scatteringVolumeQuality",
    "advancedGraphics/volumetricsRaymarchQuality",
    "advancedGraphics/volumetricsLightingQuality",
    "advancedGraphics/particleLightingQuality",
    "graphics/reflectionQuality",
    "graphics/mirrorQuality",
    "graphics/particleQuality",
    "graphics/tessellation",
    "advancedGraphics/treeQuality",
    "advancedGraphics/decalQuality",
    "advancedGraphics/POMQuality",
];

// Exact decimal tokens keep choices() static, without floating point drift.
const SHARPEN: &[&str] = &[
    "0.000000", "0.050000", "0.100000", "0.150000", "0.200000", "0.250000", "0.300000", "0.350000",
    "0.400000", "0.450000", "0.500000", "0.550000", "0.600000", "0.650000", "0.700000", "0.750000",
    "0.800000", "0.850000", "0.900000", "0.950000", "1.000000", "1.050000", "1.100000", "1.150000",
    "1.200000", "1.250000", "1.300000", "1.350000", "1.400000", "1.450000", "1.500000", "1.550000",
    "1.600000", "1.650000", "1.700000", "1.750000", "1.800000", "1.850000", "1.900000", "1.950000",
    "2.000000", "2.050000", "2.100000", "2.150000", "2.200000", "2.250000", "2.300000", "2.350000",
    "2.400000", "2.450000", "2.500000", "2.550000", "2.600000", "2.650000", "2.700000", "2.750000",
    "2.800000", "2.850000", "2.900000", "2.950000", "3.000000", "3.050000", "3.100000", "3.150000",
    "3.200000", "3.250000", "3.300000", "3.350000", "3.400000", "3.450000", "3.500000", "3.550000",
    "3.600000", "3.650000", "3.700000", "3.750000", "3.800000", "3.850000", "3.900000", "3.950000",
    "4.000000",
];

pub(super) struct Spec {
    storage: &'static str,
    values: &'static [&'static str],
    labels: &'static [&'static str],
    step: Option<f64>,
}

impl Spec {
    fn new(
        storage: &'static str,
        values: &'static [&'static str],
        labels: &'static [&'static str],
    ) -> Self {
        Self {
            storage,
            values,
            labels,
            step: None,
        }
    }
    fn slider(values: &'static [&'static str], step: f64) -> Self {
        Self {
            step: Some(step),
            ..Self::new("@value", values, &[])
        }
    }
    pub fn canonical(&self, value: &str) -> Option<&'static str> {
        self.values
            .iter()
            .copied()
            .find(|v| *v == value || (self.step.is_some() && decimal(v) == decimal(value)))
    }
}

fn decimal(value: &str) -> &str {
    if let Some((_, fraction)) = value.split_once('.')
        && !fraction.is_empty()
        && fraction.bytes().all(|b| b.is_ascii_digit())
    {
        value.trim_end_matches('0').trim_end_matches('.')
    } else {
        value
    }
}

pub(super) fn spec(key: &str) -> Option<Spec> {
    let attr = "@value";
    Some(match key {
        "advancedGraphics/locked" => Spec::new(attr, &["true", "false"], &["锁定", "解除锁定"]),
        _ if OPTIONS.contains(&key) => Spec::new(attr, &["false", "true"], &["关闭", "开启"]),
        _ if FOUR_LEVELS.contains(&key) => Spec::new("text", LEVELS, &["低", "中", "高", "超高"]),
        "graphics/ssao" | "advancedGraphics/shadowSoftShadows" => {
            Spec::new("text", LEVELS, &["关闭", "中", "高", "超高"])
        }
        "advancedGraphics/shadowGrassShadows"
        | "advancedGraphics/waterRefractionQuality"
        | "advancedGraphics/waterReflectionQuality"
        | "advancedGraphics/furDisplayQuality" => {
            Spec::new("text", &LEVELS[..3], &["低", "中", "高"])
        }
        "graphics/taa" => Spec::new("text", &LEVELS[..3], &["关闭", "中", "高"]),
        "graphics/msaa" | "advancedGraphics/reflectionMSAA" => {
            Spec::new(attr, &["0", "1", "2"], &["关闭", "X2", "X4"])
        }
        "graphics/anisotropicFiltering" => Spec::new(
            attr,
            &["0", "1", "2", "3", "4"],
            &["关闭", "X2", "X4", "X8", "X16"],
        ),
        "video/vSync" => Spec::new(attr, &["0", "1", "2"], &["关闭", "开启", "一半"]),
        "video/windowed" => Spec::new(attr, &["0", "1", "2"], &["全屏", "窗口化", "无边框窗口化"]),
        "advancedGraphics/API" => Spec::new(
            "text",
            &["kSettingAPI_DX12", "kSettingAPI_Vulkan"],
            &["DirectX 12", "Vulkan"],
        ),
        "advancedGraphics/scalingMode" => Spec::new(
            "text",
            &[
                "kSettingScale_Mode1o1",
                "kSettingScale_Mode1o2",
                "kSettingScale_Mode2o3",
                "kSettingScale_Mode3o4",
                "kSettingScale_Mode4o5",
                "kSettingScale_Mode5o6",
                "kSettingScale_Mode7o8",
                "kSettingScale_Mode9o10",
                "kSettingScale_Mode11o12",
                "kSettingScale_Mode14o15",
                "kSettingScale_Mode29o30",
                "kSettingScale_Mode5o4",
                "kSettingScale_Mode3o2",
                "kSettingScale_Mode7o4",
                "kSettingScale_Mode2o1",
                "kSettingScale_Mode5o2",
            ],
            &[
                "关闭", "1/2", "2/3", "3/4", "4/5", "5/6", "7/8", "9/10", "11/12", "14/15",
                "29/30", "5/4", "3/2", "7/4", "2/1", "5/2",
            ],
        ),
        DLSS => Spec::new(
            attr,
            &["0", "1", "2", "3", "4", "5", "6"],
            &[
                "关闭",
                "自动",
                "超高质量",
                "质量",
                "平衡",
                "性能",
                "超高性能",
            ],
        ),
        FSR => Spec::new(
            attr,
            &["0", "1", "2", "3"],
            &["关闭", "质量", "平衡", "性能"],
        ),
        "graphics/dlssSharpen" | "graphics/fsr2Sharpen" => Spec::slider(&SHARPEN[..21], 0.05),
        "advancedGraphics/sharpenIntensity" => Spec::slider(SHARPEN, 0.05),
        "advancedGraphics/lodScale" => Spec::slider(
            &[
                "0.750000", "0.800000", "0.850000", "0.900000", "0.950000", "1.000000",
            ],
            0.05,
        ),
        "advancedGraphics/grassLod" => Spec::slider(
            &[
                "0.500000", "0.750000", "1.000000", "1.250000", "1.500000", "1.750000", "2.000000",
                "2.250000", "2.500000", "2.750000", "3.000000",
            ],
            0.25,
        ),
        "advancedGraphics/waterSimulationQuality" => Spec::slider(&["0", "1", "2", "3", "4"], 1.0),
        _ => return None,
    })
}

// B02: menu values are the saved indices. Only write the observed quality for each.
pub(super) fn dlss_quality(index: &str) -> Option<&'static str> {
    Some(match index {
        "0" => "5",
        "1" => "6",
        "2" => "4",
        "3" => "2",
        "4" => "1",
        "5" => "0",
        "6" => "3",
        _ => return None,
    })
}

// Older files can encode the same selection differently. Leave unchanged pairs intact.
fn dlss(fields: &Fields) -> Option<&'static str> {
    let d = val(fields, DLSS)?;
    let q = val(fields, QUALITY)?;
    if fields[DLSS]["storage"] != "@value" || fields[QUALITY]["storage"] != "@value" {
        return None;
    }
    match (d, q) {
        ("0" | "2", "2") => Some("3"),
        ("3", "1") => Some("4"),
        ("0" | "4", "0") => Some("5"),
        ("5", "3") => Some("6"),
        _ if dlss_quality(d)? == q => spec(DLSS)?.canonical(d),
        _ => None,
    }
}

pub(crate) fn active(fields: &Fields) -> Option<&'static str> {
    // B01: the game may leave a DLSS pair (notably 5/0) behind while using FSR.
    if let Some(fsr) = fields.get(FSR) {
        if fsr["storage"] != "@value" {
            return None;
        }
        if spec(FSR)?.canonical(val(fields, FSR)?)? != "0" {
            return Some("fsr2");
        }
    }
    if fields.contains_key(DLSS) || fields.contains_key(QUALITY) {
        return Some(if dlss(fields)? == "0" { "off" } else { "dlss" });
    }
    fields.contains_key(FSR).then_some("off")
}

pub(super) fn current(fields: &Fields, key: &str) -> Option<&'static str> {
    let rule = spec(key)?;
    let value = val(fields, key)?;
    if fields[key]["storage"] != rule.storage {
        return None;
    }
    if key == DLSS {
        let index = dlss(fields)?;
        return Some(if active(fields)? == "fsr2" {
            "0"
        } else {
            index
        });
    }
    if key == FSR {
        active(fields)?;
    }
    rule.canonical(value)
}

pub fn choices(fields: &Fields, key: &str) -> &'static [&'static str] {
    current(fields, key)
        .and_then(|_| spec(key))
        .map_or(&[], |rule| rule.values)
}

pub(crate) fn describe(fields: &Fields, key: &str, row: &mut Value) {
    if let Some((_, forced)) = AA.iter().find(|(id, _)| *id == key) {
        row["forcedAA"] = json!(forced);
    }
    let choices = choices(fields, key);
    row["choices"] = json!(choices);
    let selected: Option<&str> = current(fields, key);
    row["current"] = json!(selected.or_else(|| val(fields, key)));
    row["slider"] = Value::Null;
    row["choiceLabels"] = json!([]);
    if let Some(rule) = spec(key)
        && !choices.is_empty()
    {
        if let Some(step) = rule.step {
            let min = choices[0].parse::<f64>().unwrap();
            let max = choices[choices.len() - 1].parse::<f64>().unwrap();
            row["slider"] = json!({"min":min,"max":max,"step":step});
            row["choiceLabels"] = json!(choices.iter().map(|v| decimal(v)).collect::<Vec<_>>());
        } else {
            row["choiceLabels"] = json!(rule.labels);
        }
    }
}
