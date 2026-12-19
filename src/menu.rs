use crate::{
    Error, Result,
    config::{Fields, val},
};
use serde_json::{Value, json};
use std::collections::BTreeMap;
pub type Preferences = BTreeMap<String, String>;
pub fn mode(cat: &Value, fields: &Fields) -> Value {
    let spec = &cat["upscaler"];
    let codes: Vec<_> = spec["paths"]
        .as_array()
        .unwrap()
        .iter()
        .map(|p| val(fields, p.as_str().unwrap()))
        .collect();
    let label = spec["tuples"]
        .as_array()
        .unwrap()
        .iter()
        .find(|tuple| {
            codes
                .iter()
                .enumerate()
                .all(|(i, v)| v.is_some() && *v == tuple[i].as_str())
        })
        .map(|t| &t[3]);
    let active = crate::edit::active(fields);
    let fallback = match active {
        Some("off") => Some("超分关闭"),
        Some("fsr2") => match val(fields, "graphics/fsr2Index") {
            Some("1") => Some("FSR 2 质量"),
            Some("2") => Some("FSR 2 平衡"),
            Some("3") => Some("FSR 2 性能"),
            _ => None,
        },
        Some("dlss") => match val(fields, "graphics/dlssQuality") {
            Some("0") => Some("DLSS 性能"),
            Some("1") => Some("DLSS 平衡"),
            Some("2") => Some("DLSS 质量"),
            Some("3") => Some("DLSS 超高性能"),
            Some("4") => Some("DLSS 超高质量"),
            Some("6") => Some("DLSS 自动"),
            _ => None,
        },
        _ => None,
    };
    json!({"codes":codes,"candidate":fallback.or_else(|| label.and_then(Value::as_str)),"active":active})
}
pub fn check(cat: &Value, id: &str, policy: &str) -> Result<()> {
    if !matches!(policy, "show" | "hide" | "auto") {
        return Err(Error("BAD_POLICY", policy.into()));
    }
    if !cat["menu"]
        .as_array()
        .unwrap()
        .iter()
        .any(|r| r["id"] == id)
    {
        return Err(Error("UNKNOWN_ITEM", id.into()));
    }
    Ok(())
}

// These are observations of menu transitions, never values to write into XML.
fn upscale_view(id: &str, mode: Option<&str>, simulate: bool) -> Value {
    let Some(mode) = mode else { return Value::Null };
    let on = mode != "off";
    let disabled = match id {
        "graphics/dlssIndex" => mode == "fsr2",
        "graphics/fsr2Index" => mode == "dlss",
        "graphics/dlssSharpen" => mode != "dlss",
        "graphics/fsr2Sharpen" => mode != "fsr2",
        "graphics/taa"
        | "graphics/fxaaEnabled"
        | "graphics/msaa"
        | "advancedGraphics/scalingMode" => on,
        "advancedGraphics/sharpenIntensity" => false,
        _ => return Value::Null,
    };
    let label = if simulate && on {
        match id {
            "graphics/taa" => Some("高"),
            "graphics/dlssIndex" | "graphics/fsr2Index" if !disabled => Some("开启"),
            "graphics/dlssIndex"
            | "graphics/fsr2Index"
            | "graphics/fxaaEnabled"
            | "graphics/msaa"
            | "advancedGraphics/scalingMode" => Some("关闭"),
            _ => None,
        }
    } else {
        None
    };
    json!({"disabled":disabled, "label":label})
}
pub fn menu(cat: &Value, fields: &Fields, prefs: &Preferences) -> Value {
    let present = fields.keys().cloned().collect();
    menu_with_baseline(cat, fields, prefs, &present)
}
pub fn menu_with_baseline(
    cat: &Value,
    fields: &Fields,
    prefs: &Preferences,
    baseline: &crate::store::Baseline,
) -> Value {
    let current = crate::edit::active(fields);
    let entries: Vec<_> = cat["menu"]
        .as_array()
        .unwrap()
        .iter()
        .map(|item| {
            let id = item["id"].as_str().unwrap();
            let policy = prefs.get(id).map(String::as_str).unwrap_or("auto");
            let paths = item["paths"].as_array().unwrap();
            let default = paths
                .iter()
                .filter_map(Value::as_str)
                .any(|p| baseline.contains(p));
            let reason = if default {
                "initial_config"
            } else if paths.is_empty() {
                "menu_only"
            } else {
                "not_in_initial_config"
            };
            let visible = match policy {
                "show" => true,
                "hide" => false,
                _ => default,
            };
            let raw: BTreeMap<_, _> = item["paths"]
                .as_array()
                .unwrap()
                .iter()
                .filter_map(Value::as_str)
                .map(|p| (p, val(fields, p)))
                .collect();
            let mut row = item.clone();
            crate::edit::describe(fields, id, &mut row);
            row["disabled"] = json!(
                upscale_view(id, current, false)["disabled"]
                    .as_bool()
                    .unwrap_or(false)
            );
            row["present"] = json!(raw.values().any(Option::is_some));
            row["raw"] = json!(raw);
            let dlss = upscale_view(id, Some("dlss"), true);
            if !dlss.is_null() {
                row["upscaleView"] = json!({
                    "source": upscale_view(id, current, false),
                    "off": upscale_view(id, Some("off"), true),
                    "dlss": dlss,
                    "fsr2": upscale_view(id, Some("fsr2"), true),
                });
            }
            row["policy"] = json!(policy);
            row["visible"] = json!(visible);
            row["defaultVisible"] = json!(default);
            row["autoReason"] = json!(reason);
            row
        })
        .collect();
    let bound: std::collections::BTreeSet<_> = entries
        .iter()
        .flat_map(|item| item["paths"].as_array().unwrap())
        .filter_map(Value::as_str)
        .collect();
    // Only known graphics fields without independent controls. Never surface device metadata.
    let hidden: Vec<_> = cat["fields"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|field| {
            let path = field["path"].as_str()?;
            if !path.starts_with("advancedGraphics/") || bound.contains(path) {
                return None;
            }
            let value = val(fields, path)?;
            Some(json!({"path": path, "zh": field["zh"], "value": value}))
        })
        .collect();
    json!({
        "visible": entries.iter().filter(|r| r["visible"] == true).count(),
        "total": entries.len(), "items": entries, "hiddenFields": hidden
    })
}
