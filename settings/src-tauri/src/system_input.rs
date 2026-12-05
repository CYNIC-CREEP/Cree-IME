use serde::{Deserialize,Serialize};
#[derive(Serialize,Deserialize)]
pub struct SystemInput { default_override:String,is_default:bool,autostart:bool }

#[cfg(target_os="windows")]
fn run(action:&str)->Result<SystemInput,String>{
    use std::{os::windows::process::CommandExt,process::Command};
    let root=std::env::var_os("SystemRoot").ok_or("无法定位 Windows 系统目录")?;
    let exe=std::path::PathBuf::from(root).join(r"System32\WindowsPowerShell\v1.0\powershell.exe");
    let out=Command::new(exe).args(["-NoProfile","-NonInteractive","-Command",include_str!("../../scripts/system-input.ps1")])
        .env("CREE_SYSTEM_INPUT_ACTION",action).creation_flags(0x08000000).output()
        .map_err(|e|format!("Windows 输入法接口启动失败：{e}"))?;
    if !out.status.success(){return Err(format!("Windows 输入法设置失败：{}",String::from_utf8_lossy(&out.stderr).trim()))}
    serde_json::from_slice(&out.stdout).map_err(|e|format!("无法读取 Windows 输入法状态：{e}"))
}
#[cfg(not(target_os="windows"))]
fn run(_: &str)->Result<SystemInput,String>{Err("仅支持 Windows".into())}
async fn execute(action:&'static str)->Result<SystemInput,String>{
    tauri::async_runtime::spawn_blocking(move||run(action)).await.map_err(|e|e.to_string())?
}
#[tauri::command]
pub async fn system_input_status()->Result<SystemInput,String>{execute("read").await}
#[tauri::command]
pub async fn set_system_default(enabled:bool)->Result<SystemInput,String>{execute(if enabled{"enable"}else{"restore"}).await}
#[tauri::command]
pub async fn set_autostart(enabled:bool)->Result<SystemInput,String>{execute(if enabled{"startup_on"}else{"startup_off"}).await}
pub fn restore_for_uninstall()->Result<(),String>{run("uninstall").map(|_|())}

pub fn ci_test()->Result<(),String>{
    let before=run("read")?;
    let result=(||{
        if !run("enable")?.is_default{return Err("default input override not set".into())}
        if run("startup_off")?.autostart{return Err("autostart off not saved".into())}
        if !run("startup_on")?.autostart{return Err("autostart on not saved".into())}
        Ok(())
    })();
    let restored=if before.is_default{run("enable")}else{run("restore")};
    let startup=run(if before.autostart{"startup_on"}else{"startup_off"});
    let restored=restored?;
    startup?;
    if restored.default_override!=before.default_override{return Err("original default override not restored".into())}
    result
}
