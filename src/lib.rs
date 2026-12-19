pub mod config;
pub mod deploy;
pub mod edit;
pub mod guard;
pub mod menu;
pub mod paths;
pub mod rehearsal;
pub mod store;
#[derive(Debug)]
pub struct Error(pub &'static str, pub String);
impl From<std::io::Error> for Error {
    fn from(e: std::io::Error) -> Self {
        Self(
            match e.kind() {
                std::io::ErrorKind::NotFound => "NOT_FOUND",
                std::io::ErrorKind::AlreadyExists => "ALREADY_EXISTS",
                std::io::ErrorKind::PermissionDenied => "ACCESS_DENIED",
                _ => "IO",
            },
            e.to_string(),
        )
    }
}
pub type Result<T> = std::result::Result<T, Error>;
pub fn catalog() -> serde_json::Value {
    serde_json::from_str(include_str!("../catalog.json")).expect("validated embedded catalog")
}
