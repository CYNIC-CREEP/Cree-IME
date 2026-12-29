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

    struct Editor {
        dirty: bool,
        draft: Option<Marker>,
        auto: Option<Marker>,
        committed: bool,
    }

    static EDITOR: Mutex<Editor> = Mutex::new(Editor {
        dirty: false,
        draft: None,
        auto: None,
        committed: false,
    });

    fn marker_exists(name: &str) -> bool {
        let name: Vec<_> = name.encode_utf16().chain([0]).collect();
        let handle = unsafe { OpenMutexW(0x0010_0000, 0, name.as_ptr()) };
        if handle == 0 {
            // Elevated installer may deny SYNCHRONIZE to its user's GUI.
            return std::io::Error::last_os_error().raw_os_error() == Some(5);
        }
        drop(Marker(handle));
        true
    }

    fn create(prefix: &str) -> Option<Marker> {
        let name: Vec<_> = format!("{prefix}{}", std::process::id())
            .encode_utf16()
            .chain([0])
            .collect();
        let handle = unsafe { CreateMutexW(std::ptr::null(), 0, name.as_ptr()) };
        (handle != 0).then(|| Marker(handle))
    }

    pub fn installing() -> bool {
        marker_exists("CreeIMEUpgradeInProgress")
    }

    pub fn mark(dirty: bool, ready: bool) {
        let mut state = EDITOR.lock().unwrap_or_else(|err| err.into_inner());
        state.dirty = dirty;
        state.committed = false;
        // Publish capability only after the WebView subscribed. Old installers
        // still see exactly the same draft veto. No draft contents cross IPC.
        if !ready {
            state.auto = None;
        } else if state.auto.is_none() {
            state.auto = create("CreeIMESettingsAutoDraft-");
        }
        if !dirty {
            state.draft = None;
        } else if state.draft.is_none() {
            state.draft = create("CreeIMESettingsDraft-");
        }
    }

    pub fn commit() -> bool {
        let mut state = EDITOR.lock().unwrap_or_else(|err| err.into_inner());
        state.committed = state.dirty
            && state.auto.is_some()
            && installing()
            && marker_exists("CreeIMEUpgradeSaveDraft");
        state.committed
    }

    pub fn close_action(busy: bool) -> super::Close {
        let mut state = EDITOR.lock().unwrap_or_else(|err| err.into_inner());
        let saved = std::mem::take(&mut state.committed);
        let upgrade = installing();
        let save = upgrade && state.auto.is_some() && marker_exists("CreeIMEUpgradeSaveDraft");
        super::decide(busy, state.dirty, upgrade, save, saved)
    }
}

#[derive(Debug, PartialEq)]
pub(crate) enum Close {
    Allow,
    Block,
    Save,
}

fn decide(busy: bool, dirty: bool, upgrade: bool, save: bool, committed: bool) -> Close {
    if busy {
        return Close::Block;
    }
    if !upgrade || !dirty {
        return Close::Allow;
    }
    if !save {
        return Close::Block;
    }
    if committed {
        Close::Allow
    } else {
        Close::Save
    }
}

#[cfg(windows)]
pub(crate) use windows::{close_action, installing};

#[cfg(not(windows))]
pub fn installing() -> bool {
    false
}

#[cfg(not(windows))]
pub(crate) fn close_action(busy: bool) -> Close {
    decide(busy, false, false, false, false)
}

#[tauri::command]
pub fn set_upgrade_draft(dirty: bool, ready: bool) {
    #[cfg(windows)]
    windows::mark(dirty, ready);
    #[cfg(not(windows))]
    let _ = (dirty, ready);
}

// The frontend requests a second, normal close only after a durable commit.
// Never bypass the native activity checks, even on the second request.
#[tauri::command]
pub async fn finish_upgrade_draft(window: tauri::Window) -> Result<(), ()> {
    #[cfg(windows)]
    if window.label() == "main" && windows::commit() {
        return window.close().map_err(|_| ());
    }
    #[cfg(not(windows))]
    let _ = window;
    Err(())
}

#[test]
fn save_only_on_supported_update() {
    use Close::*;
    assert_eq!(decide(false, true, false, false, false), Allow);
    assert_eq!(decide(false, false, true, true, false), Allow);
    assert_eq!(decide(false, true, true, false, true), Block);
    assert_eq!(decide(false, true, true, true, false), Save);
    assert_eq!(decide(false, true, true, true, true), Allow);
    assert_eq!(decide(true, true, true, true, true), Block);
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
        let marker = |kind: &str| {
            let name: Vec<_> = format!("CreeIMESettings{kind}-{}\0", std::process::id())
                .encode_utf16()
                .collect();
            let handle = unsafe { OpenMutexW(0x0010_0000, 0, name.as_ptr()) };
            if handle != 0 {
                unsafe { CloseHandle(handle) };
            }
            handle != 0
        };
        set_upgrade_draft(false, false);
        assert!(!marker("Draft"));
        set_upgrade_draft(true, false);
        assert!(marker("Draft"));
        assert!(!marker("AutoDraft"));
        set_upgrade_draft(true, true);
        assert!(marker("Draft") && marker("AutoDraft"));
        set_upgrade_draft(false, false);
        assert!(!marker("Draft") && !marker("AutoDraft"));
    }
}
