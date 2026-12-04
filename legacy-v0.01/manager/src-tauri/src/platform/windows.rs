use super::PlatformInfo;
// Future Weasel adapter. V0.01 deliberately cannot access the installed IME.
pub fn info() -> PlatformInfo { PlatformInfo { platform: "windows", adapter: "weasel-reserved", production_access: false } }
