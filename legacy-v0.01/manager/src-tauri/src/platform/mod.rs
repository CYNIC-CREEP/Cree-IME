use serde::Serialize;
#[derive(Serialize)]
pub struct PlatformInfo { pub platform: &'static str, pub adapter: &'static str, pub production_access: bool }
#[cfg(target_os = "windows")] mod windows;
#[cfg(target_os = "macos")] mod macos;
pub fn info() -> PlatformInfo {
    #[cfg(target_os = "windows")] { windows::info() }
    #[cfg(target_os = "macos")] { macos::info() }
    #[cfg(not(any(target_os = "windows", target_os = "macos")))] { PlatformInfo { platform: std::env::consts::OS, adapter: "unsupported", production_access: false } }
}
