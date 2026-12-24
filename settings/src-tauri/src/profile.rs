//! Migration is restricted to Cree's profile. Never scan other Rime profiles.
use crate::settings::check_regular;
use std::{
    fs, io,
    path::{Path, PathBuf},
};

const RENAMES: [(&str, &str); 2] = [
    ("weasel.custom.yaml", "cree.custom.yaml"),
    ("cree-template-history.json", "cree-template-index.json"),
];

fn exists(path: &Path) -> Result<bool, String> {
    match fs::symlink_metadata(path) {
        Ok(_) => Ok(true),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(false),
        Err(e) => Err(e.to_string()),
    }
}

#[cfg(windows)]
fn move_new(from: &Path, to: &Path) -> io::Result<()> {
    use std::os::windows::ffi::OsStrExt;
    #[link(name = "kernel32")]
    extern "system" {
        fn MoveFileW(from: *const u16, to: *const u16) -> i32;
    }
    let wide = |p: &Path| {
        p.as_os_str()
            .encode_wide()
            .chain(Some(0))
            .collect::<Vec<_>>()
    };
    // Same directory, no replace flag. A concurrent writer can never be overwritten.
    if unsafe { MoveFileW(wide(from).as_ptr(), wide(to).as_ptr()) } == 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(())
}
#[cfg(not(windows))]
fn move_new(from: &Path, to: &Path) -> io::Result<()> {
    fs::hard_link(from, to)?;
    fs::remove_file(from)
}

pub(crate) fn migrate(user: &Path) -> Result<(), String> {
    check_regular(user, true)?;
    let mut pending = Vec::new();
    for (old, new) in RENAMES {
        let (from, to) = (user.join(old), user.join(new));
        if exists(&to)? {
            check_regular(&to, false)?;
            if exists(&from)? {
                return Err(format!("同时存在 {old} 和 {new}，请先合并配置"));
            }
        } else if exists(&from)? {
            check_regular(&from, false)?;
            pending.push((from, to));
        }
    }
    for (i, (from, to)) in pending.iter().enumerate() {
        if let Err(e) = move_new(from, to) {
            for (old, new) in pending[..i].iter().rev() {
                move_new(new, old).map_err(|_| "迁移未完成，请核对配置文件名，原始文件已保留")?;
            }
            return Err(format!("配置迁移失败，未覆盖已有文件。{e}"));
        }
    }
    Ok(())
}

// Only retire recognized build artifacts once their replacement exists.
pub(crate) fn retire_cache(user: &Path) -> Result<(), String> {
    check_regular(user, true)?;
    let build = user.join("build");
    check_regular(&build, true)?;
    check_regular(&build.join("cree.yaml"), false)?;
    let obsolete = build.join("weasel.yaml");
    if exists(&obsolete)? {
        check_regular(&obsolete, false)?;
        if fs::metadata(&obsolete).map_err(|e| e.to_string())?.len() <= 4 * 1024 * 1024 {
            let text = fs::read_to_string(&obsolete).map_err(|e| e.to_string())?;
            let compiled = text.lines().any(|s| {
                s.trim_start_matches('\u{feff}')
                    .starts_with("__build_info:")
            }) && text.lines().any(|s| s.trim_start().starts_with("weasel:"));
            if compiled {
                fs::remove_file(obsolete).map_err(|e| e.to_string())?;
            }
        }
    }
    let marker = user.join("cree-applied-weasel-v024");
    if exists(&marker)? {
        check_regular(&marker, false)?;
        if fs::metadata(&marker).map_err(|e| e.to_string())?.len() == 64
            && fs::read(&marker)
                .map_err(|e| e.to_string())?
                .iter()
                .all(u8::is_ascii_hexdigit)
        {
            fs::remove_file(marker).map_err(|e| e.to_string())?;
        }
    }
    Ok(())
}

// Keep one immediately preceding revision per edited file, outside the deployed
// tree. Test profiles use a private subdirectory and never touch the real profile.
fn recovery(user: &Path) -> Result<PathBuf, String> {
    check_regular(user, true)?;
    let installed = std::env::var_os("APPDATA").map(|p| PathBuf::from(p).join("CreeIME"));
    let dir = if installed.as_deref() == Some(user) {
        let local = PathBuf::from(std::env::var_os("LOCALAPPDATA").ok_or("未找到本地应用目录")?);
        let base = local.join("CreeIME");
        fs::create_dir_all(&base).map_err(|e| e.to_string())?;
        check_regular(&base, true)?;
        base.join("Recovery")
    } else {
        user.join(".cree-recovery")
    };
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    check_regular(&dir, true)?;
    Ok(dir)
}

pub(crate) fn preserve(user: &Path, path: &Path) -> Result<(), String> {
    if path.parent() != Some(user) {
        return Err("备份路径越界".into());
    }
    check_regular(path, false)?;
    let dir = recovery(user)?;
    let target = dir.join(path.file_name().ok_or("文件名无效")?);
    if exists(&target)? {
        check_regular(&target, false)?;
    }
    let mut tmp = tempfile::NamedTempFile::new_in(&dir).map_err(|e| e.to_string())?;
    let mut source = fs::File::open(path).map_err(|e| e.to_string())?;
    io::copy(&mut source, tmp.as_file_mut()).map_err(|e| e.to_string())?;
    tmp.as_file().sync_all().map_err(|e| e.to_string())?;
    tmp.persist(target).map_err(|e| e.to_string())?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn exact_bytes_and_idempotent_migration() {
        let tmp = tempfile::tempdir().unwrap();
        let user = tmp.path();
        let copy = std::env::var_os("CREE_TEST_PROFILE_COPY").map(PathBuf::from);
        for (old, _) in RENAMES {
            let bytes = match &copy {
                Some(src) => fs::read(src.join(old)).unwrap(),
                None => b"\xef\xbb\xbf# user\r\npatch: {}\r\n".to_vec(),
            };
            fs::write(user.join(old), bytes).unwrap();
        }
        let original = RENAMES.map(|(old, _)| fs::read(user.join(old)).unwrap());
        migrate(user).unwrap();
        migrate(user).unwrap();
        for (i, (old, new)) in RENAMES.iter().enumerate() {
            assert!(!user.join(old).exists());
            assert!(fs::read(user.join(new)).unwrap() == original[i]);
        }
    }
    #[test]
    fn conflict_stops_before_any_moves() {
        let tmp = tempfile::tempdir().unwrap();
        let user = tmp.path();
        for (old, _) in RENAMES {
            fs::write(user.join(old), "old").unwrap();
        }
        let destination = user.join(RENAMES[1].1);
        fs::write(&destination, "mine").unwrap();
        assert!(migrate(user).is_err());
        for (old, _) in RENAMES {
            assert_eq!(fs::read(user.join(old)).unwrap(), b"old");
        }
        assert_eq!(fs::read(destination).unwrap(), b"mine");
    }
    #[test]
    fn cache_requires_new_build_and_generated_source() {
        let tmp = tempfile::tempdir().unwrap();
        let user = tmp.path();
        let build = user.join("build");
        fs::create_dir(&build).unwrap();
        let old = build.join("weasel.yaml");
        fs::write(&old, "personal").unwrap();
        assert!(retire_cache(user).is_err());
        fs::write(build.join("cree.yaml"), "new").unwrap();
        retire_cache(user).unwrap();
        assert!(old.exists());
        fs::write(&old, "__build_info:\n  timestamps:\n    weasel: 0").unwrap();
        retire_cache(user).unwrap();
        assert!(!old.exists());
    }
    #[test]
    fn rolling_backup_only_retains_last_revision() {
        let tmp = tempfile::tempdir().unwrap();
        let user = tmp.path();
        let path = user.join("cree.custom.yaml");
        for i in 0..100 {
            fs::write(&path, i.to_string()).unwrap();
            preserve(user, &path).unwrap();
        }
        let dir = recovery(user).unwrap();
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 1);
        assert_eq!(fs::read(dir.join("cree.custom.yaml")).unwrap(), b"99");
        assert!(preserve(user, &user.join("subdir/unknown")).is_err());
    }
}
