use serde::{Deserialize,Serialize};
#[derive(Serialize,Deserialize)]
pub struct SystemInput { default_override:String,is_default:bool,autostart:bool }

#[cfg(target_os="windows")]
fn run(action:&str)->Result<SystemInput,String>{
    use std::{os::windows::process::CommandExt,process::{Command,Stdio},time::{Duration,Instant}};
    let root=std::env::var_os("SystemRoot").ok_or("无法定位 Windows 系统目录")?;
    let exe=std::path::PathBuf::from(root).join(r"System32\WindowsPowerShell\v1.0\powershell.exe");
    let modules=exe.parent().ok_or("无法定位系统模块")?.join("Modules");
    let mut child=Command::new(&exe).args(["-NoProfile","-NonInteractive","-Command",include_str!("../../scripts/system-input.ps1")])
        .env("PSModulePath",modules).env("CREE_SYSTEM_INPUT_ACTION",action)
        .creation_flags(0x08000000).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn()
        .map_err(|e|format!("Windows 输入法接口启动失败：{e}"))?;
    let start=Instant::now();
    loop {
        match child.try_wait() {
            Ok(Some(_))=>break,
            Ok(None) if start.elapsed()<Duration::from_secs(12)=>std::thread::sleep(Duration::from_millis(40)),
            Ok(None)=>{let _=child.kill();let _=child.wait();return Err("查询 Windows 输入法超时，请重试".into())},
            Err(e)=>{let _=child.kill();let _=child.wait();return Err(e.to_string())}
        }
    }
    let out=child.wait_with_output().map_err(|e|e.to_string())?;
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
#[cfg(target_os="windows")]
fn autostart(value:Option<bool>)->Result<bool,String>{
    use winreg::{RegKey,enums::*};
    let hkcu=RegKey::predef(HKEY_CURRENT_USER);
    let name=r"Software\CreeIME\SystemInput";
    if let Some(enabled)=value{
        let (key,_)=hkcu.create_subkey(name).map_err(|e|e.to_string())?;
        key.set_value("AutoStart",&u32::from(enabled)).map_err(|e|e.to_string())?;
    }
    let key=match hkcu.open_subkey(name){
        Ok(key)=>key,
        Err(e) if e.kind()==std::io::ErrorKind::NotFound=>return Ok(true),
        Err(e)=>return Err(e.to_string())
    };
    match key.get_value::<u32,_>("AutoStart"){
        Ok(n)=>Ok(n!=0),
        Err(e) if e.kind()==std::io::ErrorKind::NotFound=>Ok(true),
        Err(e)=>Err(e.to_string())
    }
}
#[cfg(not(target_os="windows"))]
fn autostart(_:Option<bool>)->Result<bool,String>{Err("仅支持 Windows".into())}
#[tauri::command]
pub async fn system_autostart_status()->Result<bool,String>{autostart(None)}
#[tauri::command]
pub async fn set_autostart(enabled:bool)->Result<bool,String>{autostart(Some(enabled))}
pub fn restore_for_uninstall()->Result<(),String>{run("uninstall").map(|_|())}

pub fn ci_test()->Result<(),String>{
    let before=run("read")?;
    let result=(||{
        if !run("enable")?.is_default{return Err("default input override not set".into())}
        if autostart(Some(false))? || autostart(None)? || run("read")?.autostart{return Err("autostart off not saved".into())}
        if !autostart(Some(true))? || !autostart(None)? || !run("read")?.autostart{return Err("autostart on not saved".into())}
        Ok(())
    })();
    let restored=if before.is_default{run("enable")}else{run("restore")};
    let startup=autostart(Some(before.autostart));
    let restored=restored?;
    startup?;
    if restored.default_override!=before.default_override{return Err("original default override not restored".into())}
    result
}
