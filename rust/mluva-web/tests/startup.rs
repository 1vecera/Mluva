//! Start the actual bridge against a disposable home. Both cases stop before
//! credentials, the network listener or any History write.
use std::{fs, path::Path, process::Command};

fn bridge(home: &Path, settings: &str, installed: Option<&str>) -> (bool, String) {
    let config = home.join(".config/mluva");
    fs::create_dir_all(&config).unwrap();
    fs::write(config.join("config.json"), settings).unwrap();
    if let Some(version) = installed {
        let app = home.join(".local/share/mluva/app");
        fs::create_dir_all(&app).unwrap();
        fs::write(
            app.join(".mluva-native.json"),
            format!(r#"{{"schema":1,"application":"com.mluva.Linux","implementation":"rust","version":"{version}"}}"#),
        )
        .unwrap();
    }
    let output = Command::new(env!("CARGO_BIN_EXE_mluva-web"))
        .env_clear()
        .env("HOME", home)
        .env("PATH", "/usr/bin:/bin")
        .output()
        .unwrap();
    (
        output.status.success(),
        String::from_utf8(output.stderr).unwrap(),
    )
}

#[test]
fn outdated_bridge_names_the_settings_file_and_both_releases() {
    let home = tempfile::tempdir().unwrap();
    let (success, stderr) = bridge(
        home.path(),
        r#"{"language_code":"ces","setting_from_a_newer_release":true}"#,
        Some("99.0.0"),
    );
    assert!(!success);
    let settings = home.path().join(".config/mluva/config.json");
    assert_eq!(
        stderr.trim_end(),
        format!(
            "mluva-web: Cannot read Mluva's settings in {}: Mluva config contains unknown or incorrectly typed settings. This phone bridge is {} and the installed Mluva app is 99.0.0; the bridge must match the installed Mluva version, so install the bridge from Mluva 99.0.0 and restart it.",
            settings.display(),
            env!("CARGO_PKG_VERSION")
        )
    );
}

#[test]
fn readable_settings_from_another_release_warn_before_later_startup_errors() {
    let home = tempfile::tempdir().unwrap();
    let (success, stderr) = bridge(home.path(), r#"{"language_code":"ces"}"#, Some("99.0.0"));
    assert!(!success);
    assert_eq!(
        stderr.lines().collect::<Vec<_>>(),
        [
            format!(
                "mluva-web: This phone bridge is {} but the installed Mluva app is 99.0.0. Install the bridge from Mluva 99.0.0 and restart it.",
                env!("CARGO_PKG_VERSION")
            )
            .as_str(),
            "mluva-web: Set MLUVA_WEB_ORIGIN to your HTTPS recorder URL.",
        ]
    );
}
