//! Explain startup problems caused by a bridge from another Mluva release. Native
//! installs keep an installed bridge current; a copy elsewhere can fall behind.
use mluva_core::config::ConfigError;
use std::path::Path;

const BRIDGE: &str = env!("CARGO_PKG_VERSION");

/// Read the installed app's release from the inventory each native install writes.
/// `data` is Mluva's data directory; a source-run app has no inventory.
pub fn installed(data: &Path) -> Option<String> {
    let bytes = std::fs::read(data.join("app/.mluva-native.json")).ok()?;
    let inventory: serde_json::Value = serde_json::from_slice(&bytes).ok()?;
    inventory["version"].as_str().map(str::to_owned)
}

/// Name the unreadable settings file and, when its content was rejected, the
/// release mismatch that usually causes it.
pub fn settings_error(path: &Path, error: &ConfigError, installed: Option<&str>) -> String {
    let problem = format!(
        "Cannot read Mluva's settings in {}: {error}.",
        path.display()
    );
    match (error, installed) {
        (ConfigError::Io(_), _) => problem,
        (_, Some(app)) if app == BRIDGE => format!(
            "{problem} This phone bridge matches the installed Mluva app ({BRIDGE}), so the file itself needs repair; open Mluva to review it."
        ),
        (_, Some(app)) => format!(
            "{problem} This phone bridge is {BRIDGE} and the installed Mluva app is {app}; the bridge must match the installed Mluva version, so install the bridge from Mluva {app} and restart it."
        ),
        (_, None) => format!(
            "{problem} This phone bridge is {BRIDGE}; the bridge must match the installed Mluva version, so install the bridge from the same Mluva release and restart it."
        ),
    }
}

/// Warn when settings still load but the installed app is another release.
pub fn mismatch(installed: Option<&str>) -> Option<String> {
    installed.filter(|app| *app != BRIDGE).map(|app| {
        format!(
            "This phone bridge is {BRIDGE} but the installed Mluva app is {app}. Install the bridge from Mluva {app} and restart it."
        )
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn settings_errors_blame_a_release_only_when_one_can_differ() {
        let path = Path::new("/home/user/.config/mluva/config.json");
        let rejected = "Cannot read Mluva's settings in /home/user/.config/mluva/config.json: Mluva config is not valid JSON.";
        assert_eq!(
            settings_error(path, &ConfigError::Json, Some(BRIDGE)),
            format!(
                "{rejected} This phone bridge matches the installed Mluva app ({BRIDGE}), so the file itself needs repair; open Mluva to review it."
            )
        );
        assert_eq!(
            settings_error(path, &ConfigError::Json, None),
            format!(
                "{rejected} This phone bridge is {BRIDGE}; the bridge must match the installed Mluva version, so install the bridge from the same Mluva release and restart it."
            )
        );
        let denied = std::io::Error::from(std::io::ErrorKind::PermissionDenied);
        assert_eq!(
            settings_error(path, &ConfigError::Io(denied), Some("0.0.1")),
            "Cannot read Mluva's settings in /home/user/.config/mluva/config.json: permission denied."
        );
        assert_eq!(mismatch(Some(BRIDGE)), None);
        assert_eq!(mismatch(None), None);
    }
}
