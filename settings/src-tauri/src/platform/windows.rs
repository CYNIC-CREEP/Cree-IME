use std::{path::{Path,PathBuf},process::Command};
use winreg::{RegKey,enums::*};
pub fn paths()->Result<(PathBuf,PathBuf),String>{
    let exe=std::env::current_exe().map_err(|e|e.to_string())?;
    let root=exe.parent().ok_or("安装目录不存在")?.to_path_buf();
    if !root.join("CreeIMEDeployer.exe").is_file() || !root.join("data/cree-manifest.json").is_file(){return Err("未检测到完整 Cree IME 安装".into())}
    let default=PathBuf::from(std::env::var_os("APPDATA").ok_or("APPDATA 不存在")?).join("CreeIME");
    let hkcu=RegKey::predef(HKEY_CURRENT_USER);
    for view in [KEY_WOW64_32KEY,KEY_WOW64_64KEY] {
        if let Ok(key)=hkcu.open_subkey_with_flags(r"Software\CreeIME\InputMethod",KEY_READ|view){
            if let Ok(dir)=key.get_value::<String,_>("RimeUserDir"){
                if !dir.is_empty() && !dir.eq_ignore_ascii_case(&default.to_string_lossy()) {return Err("检测到非默认用户数据目录，暂不支持此配置".into())}
            }
        }
    }
    Ok((root,default))
}
pub fn open_folder(path:&Path)->Result<(),String>{
    if !path.is_dir(){return Err("用户目录尚未创建，请先部署".into())}
    Command::new("explorer.exe").arg(path).spawn().map(|_|()).map_err(|e|e.to_string())
}
