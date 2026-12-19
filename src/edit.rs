mod options;
use crate::{
    Error, Result,
    config::{Fields, Snapshot, diff, parse, val},
};
use options::{AA, DLSS, FSR, QUALITY, current, spec};
pub use options::{OPTIONS, choices};
pub(crate) use options::{active, describe};
use serde_json::Value;
use std::collections::BTreeMap;

fn literal(
    doc: &roxmltree::Document<'_>,
    raw: &str,
    key: &str,
    storage: &str,
    current: &str,
) -> Result<std::ops::Range<usize>> {
    let (section, name) = key.split_once('/').unwrap();
    let node = doc
        .root_element()
        .children()
        .find(|n| n.has_tag_name(section))
        .and_then(|p| p.children().find(|n| n.has_tag_name(name)))
        .ok_or_else(|| Error("MISSING_VALUE", key.into()))?;
    let range = if storage == "text" {
        let mut content = node
            .children()
            .filter(|n| n.is_text() && n.text().is_some_and(|t| !t.trim().is_empty()));
        let text = content
            .next()
            .ok_or_else(|| Error("NON_LITERAL", key.into()))?;
        if content.next().is_some() {
            return Err(Error("NON_LITERAL", key.into()));
        }
        let span = text.range();
        let token = &raw[span.clone()];
        if token.trim() != current {
            return Err(Error("NON_LITERAL", key.into()));
        }
        let start = span.start + token.len() - token.trim_start().len();
        start..start + current.len()
    } else {
        node.attribute_node("value")
            .ok_or_else(|| Error("MISSING_VALUE", key.into()))?
            .range_value()
    };
    if raw.get(range.clone()) != Some(current) {
        return Err(Error("NON_LITERAL", key.into()));
    }

    Ok(range)
}

pub fn preview(source: &Snapshot, key: &str, value: &str) -> Result<(Snapshot, Value)> {
    apply(source, &[(key, value)].into(), None)
}
/// Opaque change detector for the exact source bytes, including unmodelled XML.
pub fn revision(raw: &str) -> String {
    use std::hash::{DefaultHasher, Hash, Hasher};
    let mut h = DefaultHasher::new();
    raw.hash(&mut h);
    format!("{:016x}", h.finish())
}

pub fn batch(source: &Snapshot, entries: &[&str]) -> Result<(Snapshot, Value)> {
    batch_with_baseline(source, entries, None)
}

/// Supply only a known pre-upscale snapshot from this draft, never the visibility baseline.
pub fn batch_with_baseline(
    source: &Snapshot,
    entries: &[&str],
    baseline: Option<&Fields>,
) -> Result<(Snapshot, Value)> {
    let mut edits = BTreeMap::new();
    for entry in entries {
        let (key, value) = entry
            .split_once('=')
            .ok_or_else(|| Error("BAD_EDIT", entry.to_string()))?;
        if edits.insert(key, value).is_some() {
            return Err(Error("DUPLICATE_EDIT", key.into()));
        }
    }
    apply(source, &edits, baseline)
}

fn apply(
    source: &Snapshot,
    edits: &BTreeMap<&str, &str>,
    baseline: Option<&Fields>,
) -> Result<(Snapshot, Value)> {
    let fields = &source.fields;
    let mut writes = BTreeMap::new();
    for (&key, &value) in edits {
        let allowed = spec(key).ok_or_else(|| Error("UNSUPPORTED_EDIT", key.into()))?;
        let value = allowed
            .canonical(value)
            .ok_or_else(|| Error("UNSUPPORTED_EDIT", key.into()))?;
        if !fields.contains_key(key) {
            return Err(Error("UNKNOWN_PATH", key.into()));
        }
        let old = current(fields, key).ok_or_else(|| Error("CUSTOM_VALUE", key.into()))?;
        if value != old {
            writes.insert(key, value);
        }
    }
    let switching = writes.contains_key(DLSS) || writes.contains_key(FSR);
    // Leaving FSR must not accidentally activate its dormant DLSS pair.
    if writes.get(FSR) == Some(&"0") && current(fields, DLSS) == Some("0") {
        writes.entry(DLSS).or_insert("0");
    }
    if let Some(index) = writes.get(DLSS) {
        let quality =
            options::dlss_quality(index).ok_or_else(|| Error("UNSUPPORTED_EDIT", DLSS.into()))?;
        writes.insert(QUALITY, quality);
    }
    let mut planned = fields.clone();
    for (&key, value) in &writes {
        planned
            .get_mut(key)
            .ok_or_else(|| Error("UNKNOWN_PATH", key.into()))?["value"] = Value::from(*value);
    }
    let mode = active(&planned);
    // FSR takes precedence when reading, but a draft must not enable both modes.
    let conflict = mode == Some("fsr2")
        && (writes.get(DLSS).is_some_and(|index| *index != "0")
            || (!writes.contains_key(DLSS) && active(fields) == Some("dlss")));
    if switching && (mode.is_none() || conflict) {
        return Err(Error("CONFLICTING_EDIT", "超分模式冲突或未知".into()));
    }
    let on = matches!(mode, Some("fsr2" | "dlss"));
    if switching && on {
        for (key, forced) in AA {
            current(fields, key).ok_or_else(|| Error("CUSTOM_VALUE", key.into()))?;
            writes.insert(key, forced);
        }
    } else if switching
        && mode == Some("off")
        && let Some(base) = baseline
        && active(base) == Some("off")
        && AA
            .iter()
            .all(|(k, _)| current(base, k).is_some() && current(fields, k).is_some())
    {
        for (key, _) in AA {
            if !edits.contains_key(key) {
                writes.insert(key, current(base, key).unwrap());
            }
        }
    } else if on && AA.iter().any(|(key, _)| writes.contains_key(key)) {
        return Err(Error("DISABLED_EDIT", "超分期间抗锯齿不可调整".into()));
    }
    // A batch represents the final draft, not the sequence of UI events. A slider
    // adjusted before leaving a mode must survive the round trip (B01 step 12).
    // Disabled controls are locked in the menu; direct XML choices stay validated.
    writes.retain(|key, value| val(fields, key) != Some(*value));
    let doc =
        roxmltree::Document::parse(&source.raw).map_err(|e| Error("INVALID_XML", e.to_string()))?;
    let mut replacements = Vec::new();
    for (&key, &value) in &writes {
        let storage = fields[key]["storage"]
            .as_str()
            .ok_or_else(|| Error("MISSING_VALUE", key.into()))?;
        let old = val(fields, key).ok_or_else(|| Error("MISSING_VALUE", key.into()))?;
        replacements.push((literal(&doc, &source.raw, key, storage, old)?, value));
    }
    replacements.sort_unstable_by_key(|(range, _)| range.start);
    let mut raw = source.raw.clone();
    for (range, value) in replacements.into_iter().rev() {
        raw.replace_range(range, value);
    }
    let fields = parse(&raw)?;
    let changes = diff(&source.fields, &fields);
    if changes["count"] != writes.len()
        || writes
            .iter()
            .any(|(key, value)| val(&fields, key) != Some(*value))
    {
        return Err(Error("VERIFY_FAILED", "草稿差异不匹配".into()));
    }
    Ok((
        Snapshot {
            raw,
            fields,
            readonly: false,
        },
        changes,
    ))
}

/// Use exactly the same eligible fields for matching and applying profiles.
fn portable_values<'a>(
    live: &'a Snapshot,
    profile: &'a Snapshot,
) -> impl Iterator<Item = (&'a str, &'static str, &'static str)> {
    let target = active(&profile.fields);
    profile.fields.keys().filter_map(move |key| {
        let key = key.as_str();
        if matches!(key, "advancedGraphics/API" | "video/windowed") {
            return None;
        }
        if key == "graphics/dlssSharpen" && target != Some("dlss")
            || key == "graphics/fsr2Sharpen" && target != Some("fsr2")
            || (AA.iter().any(|(k, _)| *k == key) || key == "advancedGraphics/scalingMode")
                && matches!(target, Some("dlss" | "fsr2"))
        {
            return None;
        }
        Some((
            key,
            current(&live.fields, key)?,
            current(&profile.fields, key)?,
        ))
    })
}

pub(crate) fn has_shared_setting(live: &Snapshot, profile: &Snapshot) -> bool {
    portable_values(live, profile).next().is_some()
}

pub fn transfer_entries(live: &Snapshot, profile: &Snapshot) -> Result<Vec<String>> {
    Ok(portable_values(live, profile)
        .filter(|(_, from, to)| from != to)
        .map(|(key, _, to)| format!("{key}={to}"))
        .collect())
}
