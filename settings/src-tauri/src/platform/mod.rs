#[cfg(not(windows))]
use std::path::PathBuf;
#[cfg(windows)] mod windows;
#[cfg(windows)] pub use windows::*;
#[cfg(not(windows))]
pub fn paths() -> Result<(PathBuf,PathBuf),String> { Err("此平台尚未接入原生输入法".into()) }
#[cfg(not(windows))]
pub fn open_folder(_: &std::path::Path) -> Result<(),String> { Err("此平台暂不支持".into()) }
