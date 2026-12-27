//! Keep one application's language, punctuation and display options independent.
use crate::{
    platform,
    settings::{app_name, edit_patch, safe_patch_many, yaml},
};
use serde::{Deserialize, Serialize};
use serde_yaml::Value;
use std::path::Path;

const OPTIONS: [&str; 4] = [
    "ascii_punct",
    "inline_preedit",
    "cree_english_completion",
    "cree_theme",
];

#[derive(Serialize, Deserialize, Default, Debug, PartialEq)]
#[serde(deny_unknown_fields)]
pub struct Options {
    // Absent fields are not edited. "default" explicitly removes an override.
    pub punctuation: Option<String>,
    pub preedit: Option<String>,
    pub completion: Option<String>,
    pub theme: Option<String>,
}

fn options(user: &Path, shared: &Path, app: &str) -> Result<Options, String> {
    let path = user.join("cree.custom.yaml");
    let doc = if path.try_exists().map_err(|e| e.to_string())? {
        yaml(&path)?
    } else {
        Value::Null
    };
    let patch = &doc["patch"];
    if !patch.is_null() && !patch.is_mapping() {
        return Err("请检查应用配置中的 patch 格式".into());
    }
    let base = yaml(&shared.join("cree.yaml"))?;
    let value = |field: &str| {
        let key = format!("app_options/{app}/{field}");
        // A missing override inherits the bundled app option. Explicit null
        // means follow the global option even for a bundled application.
        patch
            .get(key.as_str())
            .unwrap_or(&base["app_options"][app][field])
    };
    let flag = |key: &str, on: &str, off: &str| {
        Some(
            match value(key).as_bool() {
                Some(true) => on,
                Some(false) => off,
                None => "default",
            }
            .to_string(),
        )
    };
    Ok(Options {
        punctuation: flag("ascii_punct", "english", "chinese"),
        preedit: flag("inline_preedit", "inline", "external"),
        completion: flag("cree_english_completion", "on", "off"),
        theme: Some(
            value("cree_theme")
                .as_str()
                .unwrap_or("default")
                .to_string(),
        ),
    })
}

#[tauri::command]
pub fn app_options(name: String) -> Result<Options, String> {
    let app = app_name(&name)?;
    let (root, user) = platform::paths()?;
    options(&user, &root.join("data"), &app)
}

fn save(user: &Path, name: &str, english: bool, changes: Options) -> Result<(), String> {
    let app = app_name(name)?;
    let key = |field: &str| format!("app_options/{app}/{field}");
    let mut updates = vec![(key("ascii_mode"), Value::Bool(english))];
    for (field, choice, on, off) in [
        ("ascii_punct", changes.punctuation, "english", "chinese"),
        ("inline_preedit", changes.preedit, "inline", "external"),
        ("cree_english_completion", changes.completion, "on", "off"),
    ] {
        if let Some(choice) = choice {
            let value = match choice.as_str() {
                "default" => Value::Null,
                s if s == on => Value::Bool(true),
                s if s == off => Value::Bool(false),
                _ => return Err("选项无效，请重新打开应用规则".into()),
            };
            updates.push((key(field), value));
        }
    }
    if let Some(theme) = changes.theme {
        let value = match theme.as_str() {
            "default" => Value::Null,
            "cree_light" | "cree_dark" | "cree_custom" => Value::String(theme),
            _ => return Err("主题无效，请重新选择".into()),
        };
        updates.push((key("cree_theme"), value));
    }
    safe_patch_many(user, "cree.custom.yaml", updates)
}

#[tauri::command]
pub fn set_app_rule(name: String, english: bool, changes: Options) -> Result<(), String> {
    let (_, user) = platform::paths()?;
    save(&user, &name, english, changes)
}

fn remove(user: &Path, name: &str) -> Result<(), String> {
    let app = app_name(name)?;
    let key = |field: &str| format!("app_options/{app}/{field}");
    // Mask the bundled language and restore built-in compatibility defaults.
    // Never erase unknown per-app keys or settings of other processes.
    edit_patch(
        user,
        "cree.custom.yaml",
        vec![(key("ascii_mode"), Value::Null)],
        OPTIONS.iter().map(|field| key(field)).collect(),
    )
}
#[tauri::command]
pub fn remove_app_rule(name: String) -> Result<(), String> {
    let (_, user) = platform::paths()?;
    remove(&user, &name)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    #[test]
    fn independent_english_punctuation_and_atomic_rollback() {
        let tmp = tempfile::tempdir().unwrap();
        let user = tmp.path();
        let p = user.join("cree.custom.yaml");
        let old = if let Some(fixture) = std::env::var_os("CREE38_CUSTOM_FIXTURE") {
            fs::read(fixture).unwrap()
        } else {
            b"patch:\n  style/horizontal: false\n  app_options/other.exe/ascii_punct: false\n"
                .to_vec()
        };
        fs::write(&p, &old).unwrap();
        fs::write(
            user.join("cree.yaml"),
            "app_options:\n  demo.exe:\n    inline_preedit: false\n",
        )
        .unwrap();
        let before = yaml(&p).unwrap();
        let app = "Demo.EXE";
        save(
            user,
            app,
            false,
            Options {
                punctuation: Some("english".into()),
                ..Default::default()
            },
        )
        .unwrap();
        let read = options(user, user, "demo.exe").unwrap();
        assert_eq!(read.preedit.as_deref(), Some("external"));
        assert_eq!(read.punctuation.as_deref(), Some("english"));
        let after = yaml(&p).unwrap();
        for (key, v) in before["patch"].as_mapping().unwrap() {
            assert!(after["patch"].get(key) == Some(v));
        }
        assert_eq!(after["patch"]["app_options/demo.exe/ascii_mode"], false);
        let recovered = fs::read(user.join(".cree-recovery/cree.custom.yaml")).unwrap();
        assert!(recovered == old);
        let current = fs::read(&p).unwrap();
        assert!(save(
            user,
            app,
            true,
            Options {
                punctuation: Some("chinese".into()),
                theme: Some("invalid".into()),
                ..Default::default()
            }
        )
        .is_err());
        assert!(fs::read(&p).unwrap() == current);
        assert!(save(user, "../bad.exe", false, Options::default()).is_err());
        fs::write(&p, &recovered).unwrap();
        assert!(fs::read(&p).unwrap() == old);
    }
    #[test]
    fn notepad_rule_respects_explicit_user_mode() {
        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path();
        fs::write(
            dir.join("cree.yaml"),
            "app_options:\n  notepad.exe:\n    inline_preedit: false\n",
        )
        .unwrap();
        let app = "notepad.exe";
        assert_eq!(
            options(dir, dir, app).unwrap().preedit.as_deref(),
            Some("external")
        );
        for mode in ["inline", "default", "external"] {
            save(
                dir,
                app,
                false,
                Options {
                    preedit: Some(mode.into()),
                    ..Default::default()
                },
            )
            .unwrap();
            assert_eq!(
                options(dir, dir, app).unwrap().preedit.as_deref(),
                Some(mode)
            );
        }
    }
    #[test]
    fn explicit_default_delete_and_readd() {
        let tmp = tempfile::tempdir().unwrap();
        let user = tmp.path();
        let p = user.join("cree.custom.yaml");
        fs::write(
            user.join("cree.yaml"),
            "app_options:\n  weixin.exe:\n    inline_preedit: false\n",
        )
        .unwrap();
        fs::write(&p, "patch:\n  app_options/weixin.exe/vim_mode: true\n").unwrap();
        let app = "weixin.exe";
        save(
            user,
            app,
            true,
            Options {
                punctuation: Some("chinese".into()),
                preedit: Some("default".into()),
                completion: Some("on".into()),
                theme: Some("cree_dark".into()),
            },
        )
        .unwrap();
        assert_eq!(
            yaml(&p).unwrap()["patch"]["app_options/weixin.exe/ascii_punct"],
            false
        );
        assert_eq!(
            options(user, user, app).unwrap().preedit.as_deref(),
            Some("default")
        );
        save(
            user,
            app,
            false,
            Options {
                punctuation: Some("default".into()),
                ..Default::default()
            },
        )
        .unwrap();
        let r = options(user, user, app).unwrap();
        assert_eq!(r.punctuation.as_deref(), Some("default"));
        assert_eq!(r.completion.as_deref(), Some("on"));
        assert_eq!(r.theme.as_deref(), Some("cree_dark"));
        remove(user, app).unwrap();
        let doc = yaml(&p).unwrap();
        assert_eq!(doc["patch"]["app_options/weixin.exe/vim_mode"], true);
        assert!(doc["patch"]["app_options/weixin.exe/ascii_mode"].is_null());
        for field in OPTIONS {
            assert!(doc["patch"]
                .get(format!("app_options/{app}/{field}"))
                .is_none())
        }
        save(user, app, false, Options::default()).unwrap();
        assert_eq!(
            options(user, user, app).unwrap().preedit.as_deref(),
            Some("external")
        );
    }
}
