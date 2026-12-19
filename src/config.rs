use crate::{Error, Result};
use roxmltree::{Document, ParsingOptions};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet},
    fs::File,
    io::Read,
    path::Path,
};
pub type Fields = BTreeMap<String, Value>;
pub struct Snapshot {
    pub raw: String,
    pub fields: Fields,
    pub readonly: bool,
}
const LIMIT: u64 = 4 * 1024 * 1024;
pub fn read(path: &Path) -> Result<String> {
    let file = File::open(path)?;
    if !file.metadata()?.is_file() {
        return Err(Error("NOT_FILE", path.display().to_string()));
    }
    let mut raw = Vec::new();
    file.take(LIMIT + 1).read_to_end(&mut raw)?;
    if raw.len() as u64 > LIMIT {
        return Err(Error("TOO_LARGE", "文件超过 4 MiB".into()));
    }
    String::from_utf8(raw).map_err(|_| Error("ENCODING", "仅支持 UTF-8".into()))
}
impl Snapshot {
    pub fn load(path: &Path) -> Result<Self> {
        let raw = read(path)?;
        let fields = parse(&raw)?;
        Ok(Self {
            raw,
            fields,
            readonly: path.metadata()?.permissions().readonly(),
        })
    }
}
pub fn parse(raw: &str) -> Result<Fields> {
    let options = ParsingOptions {
        allow_dtd: false,
        nodes_limit: 50000,
        ..Default::default()
    };
    let doc = Document::parse_with_options(raw, options)
        .map_err(|e| Error("INVALID_XML", e.to_string()))?;
    let root = doc.root_element();
    if root.tag_name().name() != "rage__fwuiSystemSettingsCollection" {
        return Err(Error("WRONG_ROOT", root.tag_name().name().into()));
    }
    let mut fields = Fields::new();
    let mut seen = BTreeSet::new();
    for el in root.descendants().filter(|n| n.is_element()) {
        if el.tag_name().namespace().is_some() || el.attributes().any(|a| a.namespace().is_some()) {
            return Err(Error("UNSUPPORTED_NAMESPACE", el.tag_name().name().into()));
        }
        let mut parts: Vec<_> = el
            .ancestors()
            .take_while(|n| *n != root)
            .map(|n| n.tag_name().name())
            .collect();
        if parts.len() > 32 {
            return Err(Error("DEPTH", "XML 层级过深".into()));
        }
        parts.reverse();
        let path = parts.join("/");
        if !seen.insert(path.clone()) {
            return Err(Error("DUPLICATE_PATH", path));
        }
        let text: String = el
            .children()
            .filter(|c| c.is_text())
            .filter_map(|c| c.text())
            .collect();
        let attr = el.attribute("value");
        if el.children().any(|c| c.is_element()) {
            if attr.is_some() || !text.trim().is_empty() {
                return Err(Error("AMBIGUOUS_VALUE", path));
            }
            continue;
        }
        if attr.is_some() && !text.trim().is_empty() {
            return Err(Error("AMBIGUOUS_VALUE", path));
        }
        let storage = if attr.is_some() { "@value" } else { "text" };
        let value = attr.unwrap_or(&text);
        let attributes: BTreeMap<_, _> = el
            .attributes()
            .filter(|a| a.name() != "value")
            .map(|a| (a.name(), a.value()))
            .collect();
        let mut field = json!({"storage":storage,"value":value});
        if !attributes.is_empty() {
            field["attributes"] = json!(attributes)
        }
        fields.insert(path, field);
    }
    match val(&fields, "version") {
        Some("37") => Ok(fields),
        Some(v) => Err(Error("UNSUPPORTED_VERSION", v.into())),
        None => Err(Error("MISSING_VERSION", "version".into())),
    }
}
pub fn val<'a>(fields: &'a Fields, key: &str) -> Option<&'a str> {
    fields.get(key)?["value"].as_str()
}
pub fn diff(left: &Fields, right: &Fields) -> Value {
    let keys: BTreeSet<_> = left.keys().chain(right.keys()).collect();
    let changes: Vec<_> = keys
        .into_iter()
        .filter_map(|key| {
            let a = left.get(key);
            let b = right.get(key);
            if a == b {
                return None;
            }
            let kind = if a.is_none() {
                "added"
            } else if b.is_none() {
                "removed"
            } else {
                "changed"
            };
            Some(json!({"path":key,"kind":kind,"before":a,"after":b}))
        })
        .collect();
    json!({"count":changes.len(),"changes":changes})
}
