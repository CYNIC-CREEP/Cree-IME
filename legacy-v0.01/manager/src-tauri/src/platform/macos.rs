use super::PlatformInfo;
// Future Squirrel adapter. No InputMethodKit registration in V0.01.
pub fn info() -> PlatformInfo { PlatformInfo { platform: "macos", adapter: "squirrel-reserved", production_access: false } }
