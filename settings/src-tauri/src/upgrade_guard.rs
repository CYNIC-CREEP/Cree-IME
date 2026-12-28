//! Session-local installer coordination. No input, paths or editor contents
//! are copied into the named objects. Global editing state dies with the GUI.
#[cfg(windows)]
mod windows {
    use std::sync::Mutex;

    #[link(name = "kernel32")]
    extern "system" {
        fn OpenMutexW(access: u32, inherit: i32, name: *const u16) -> isize;
        fn CreateMutexW(attrs: *const std::ffi::c_void, owner: i32, name: *const u16) -> isize;
        fn CloseHandle(handle: isize) -> i32;
    }

    struct Marker(isize);
    impl Drop for Marker {
        fn drop(&mut self) {
            unsafe { CloseHandle(self.0) };
        }
    }

    // Keep the dirty bit even if the optional cross-process marker fails.
    static EDITOR: Mutex<(bool, Option<Marker>)> = Mutex::new((false, None));

    pub fn installing() -> bool {
        let name: Vec<_> = "CreeIMEUpgradeInProgress\0".encode_utf16().collect();
        let handle = unsafe { OpenMutexW(0x0010_0000, 0, name.as_ptr()) };
        if handle == 0 {
            // Standard users may lack SYNCHRONIZE on an elevated installer.
            return std::io::Error::last_os_error().raw_os_error() == Some(5);
        }
        drop(Marker(handle));
        true
    }

    pub fn mark(dirty: bool) {
        let mut state = EDITOR.lock().unwrap_or_else(|err| err.into_inner());
        state.0 = dirty;
        if !dirty {
            state.1 = None;
        } else if state.1.is_none() {
            let name: Vec<_> = format!("CreeIMESettingsDraft-{}\0", std::process::id())
                .encode_utf16()
                .collect();
            let handle = unsafe { CreateMutexW(std::ptr::null(), 0, name.as_ptr()) };
            if handle != 0 {
                state.1 = Some(Marker(handle));
            }
        }
    }

    pub fn veto_close() -> bool {
        EDITOR.lock().unwrap_or_else(|err| err.into_inner()).0 && installing()
    }
}

#[cfg(windows)]
pub(crate) use windows::{installing, veto_close};

#[cfg(not(windows))]
pub fn installing() -> bool {
    false
}

#[cfg(not(windows))]
pub fn veto_close() -> bool {
    false
}

#[tauri::command]
pub fn set_upgrade_draft(dirty: bool) {
    #[cfg(windows)]
    windows::mark(dirty);
    #[cfg(not(windows))]
    let _ = dirty;
}

#[cfg(all(windows, test))]
mod tests {
    use super::*;
    // Only the current cargo test process's marker, never the installer lock.
    #[test]
    fn editor_signal_is_scoped_and_reversible() {
        #[link(name = "kernel32")]
        extern "system" {
            fn OpenMutexW(access: u32, inherit: i32, name: *const u16) -> isize;
            fn CloseHandle(handle: isize) -> i32;
        }
        let marker = |id: u32| {
            let name: Vec<_> = format!("CreeIMESettingsDraft-{id}\0")
                .encode_utf16()
                .collect();
            let handle = unsafe { OpenMutexW(0x0010_0000, 0, name.as_ptr()) };
            if handle != 0 {
                unsafe { CloseHandle(handle) };
            }
            handle != 0
        };
        let pid = std::process::id();
        set_upgrade_draft(false);
        assert!(!marker(pid));
        set_upgrade_draft(true);
        set_upgrade_draft(true);
        assert!(marker(pid));
        set_upgrade_draft(false);
        assert!(!marker(pid));
    }
}
