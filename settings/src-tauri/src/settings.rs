use serde::Serialize;
use serde_yaml::{Mapping,Value};
use std::{collections::BTreeMap,fs,path::{Path,PathBuf},io::Write,process::Command,sync::Mutex};
use crate::platform;
static WRITE_LOCK: Mutex<()> = Mutex::new(());
#[derive(Serialize)]
pub struct Status { installed:bool,horizontal:bool,page_size:u32,rules:BTreeMap<String,bool>,user_dir:String }
fn err(e:impl std::fmt::Display)->String{e.to_string()}
fn yaml(path:&Path)->Result<Value,String>{
    let text=fs::read_to_string(path).map_err(err)?;
    serde_yaml::from_str(text.trim_start_matches('\u{feff}')).map_err(err)
}
fn patch_value(path:&Path,key:&str)->Result<Option<Value>,String>{
    if !path.exists(){return Ok(None)}
    let doc=yaml(path)?;
    if doc.is_null(){return Ok(None)}
    let p=doc.get("patch");
    if let Some(p)=p {if !p.is_mapping(){return Err("配置 patch 格式不支持".into())}}
    Ok(p.and_then(|p|p.get(key)).cloned())
}
fn config(root:&Path,user:&Path,name:&str)->Result<Value,String>{
    let deployed=user.join("build").join(name);
    if deployed.is_file(){yaml(&deployed)}else{yaml(&root.join("data").join(name))}
}
#[tauri::command]
pub fn read_status()->Result<Status,String>{
    let (root,user)=platform::paths()?;
    let w=config(&root,&user,"weasel.yaml")?;
    let d=config(&root,&user,"default.yaml")?;
    let horizontal=patch_value(&user.join("weasel.custom.yaml"),"style/horizontal")?.and_then(|x|x.as_bool()).or_else(||w["style"]["horizontal"].as_bool()).unwrap_or(true);
    let page_size=patch_value(&user.join("default.custom.yaml"),"menu/page_size")?.and_then(|x|x.as_u64()).or_else(||d["menu"]["page_size"].as_u64()).unwrap_or(6).clamp(1,9) as u32;
    let mut rules=BTreeMap::new();
    if let Some(m)=w["app_options"].as_mapping(){for(k,v)in m{if let(Some(name),Some(b))=(k.as_str(),v["ascii_mode"].as_bool()){rules.insert(name.to_owned(),b);}}}
    Ok(Status{installed:true,horizontal,page_size,rules,user_dir:user.to_string_lossy().into_owned()})
}
fn safe_patch(user:&Path,file:&str,key:&str,value:Value)->Result<(),String>{
    let _lock=WRITE_LOCK.lock().map_err(err)?;
    if !user.is_dir(){return Err("用户目录不存在，请先部署".into())}
    let meta=fs::symlink_metadata(user).map_err(err)?;
    #[cfg(windows)] {use std::os::windows::fs::MetadataExt;if meta.file_attributes()&0x400!=0{return Err("不修改重解析点目录".into())}}
    if meta.file_type().is_symlink(){return Err("不修改链接目录".into())}
    let path=user.join(file);
    let mut doc=if path.exists(){
        let meta=fs::symlink_metadata(&path).map_err(err)?;
        if !meta.is_file()||meta.file_type().is_symlink(){return Err("配置不是普通文件".into())}
        #[cfg(windows)] {use std::os::windows::fs::MetadataExt;if meta.file_attributes()&0x400!=0{return Err("不修改重解析点文件".into())}}
        yaml(&path)?
    }else{Value::Mapping(Mapping::new())};
    if doc.is_null(){doc=Value::Mapping(Mapping::new())}
    let m=doc.as_mapping_mut().ok_or("配置不是 YAML 对象")?;
    let p=m.entry(Value::String("patch".into())).or_insert(Value::Mapping(Mapping::new()));
    let pm=p.as_mapping_mut().ok_or("patch 不是 YAML 对象")?;
    pm.insert(Value::String(key.into()),value);
    let contents=serde_yaml::to_string(&doc).map_err(err)?;
    // Save original bytes in a uniquely named backup before atomic replacement.
    if path.exists(){
        let mut backup=tempfile::Builder::new().prefix(&format!("{file}.")).suffix(".bak").tempfile_in(user).map_err(err)?;
        backup.write_all(&fs::read(&path).map_err(err)?).map_err(err)?;
        backup.as_file().sync_all().map_err(err)?;
        backup.keep().map_err(err)?;
    }
    let mut tmp=tempfile::NamedTempFile::new_in(user).map_err(err)?;
    tmp.write_all(contents.as_bytes()).map_err(err)?;
    tmp.as_file().sync_all().map_err(err)?;
    tmp.persist(&path).map_err(err)?;
    Ok(())
}
#[tauri::command]
pub fn set_horizontal(value:bool)->Result<(),String>{let(_,u)=platform::paths()?;safe_patch(&u,"weasel.custom.yaml","style/horizontal",Value::Bool(value))}
#[tauri::command]
pub fn set_page_size(value:u32)->Result<(),String>{if !(1..=9).contains(&value){return Err("候选数量必须为 1–9".into())}let(_,u)=platform::paths()?;safe_patch(&u,"default.custom.yaml","menu/page_size",serde_yaml::to_value(value).map_err(err)?)}
fn deployer(root:PathBuf)->PathBuf{root.join("CreeIMEDeployer.exe")}
#[tauri::command]
pub async fn deploy()->Result<(),String>{
    tauri::async_runtime::spawn_blocking(||{
        let(root,_)=platform::paths()?;
        let status=Command::new(deployer(root)).arg("/deploy").status().map_err(err)?;
        if status.success(){Ok(())}else{Err(format!("部署失败：{status}"))}
    }).await.map_err(err)?
}
#[tauri::command]
pub fn open_user_dir()->Result<(),String>{let(_,u)=platform::paths()?;platform::open_folder(&u)}
#[tauri::command]
pub fn open_legacy_settings()->Result<(),String>{let(r,_)=platform::paths()?;Command::new(deployer(r)).spawn().map(|_|()).map_err(err)}
#[tauri::command]
pub fn copy_phrase(value:String)->Result<(),String>{if value.len()>32768{return Err("内容过长".into())}arboard::Clipboard::new().map_err(err)?.set_text(value).map_err(err)}
#[cfg(test)]
mod tests {
 use super::*;
 #[test] fn patch_keeps_other_keys_and_backup(){let dir=tempfile::tempdir().unwrap();let p=dir.path().join("default.custom.yaml");fs::write(&p,"patch:\n  other: yes\n  menu/page_size: 6\n").unwrap();safe_patch(dir.path(),"default.custom.yaml","menu/page_size",serde_yaml::to_value(8).unwrap()).unwrap();let v=yaml(&p).unwrap();assert_eq!(v["patch"]["menu/page_size"].as_u64(),Some(8));assert!(v["patch"].get("other").is_some());assert_eq!(fs::read_dir(dir.path()).unwrap().count(),2);}
 #[test] fn refuses_invalid_patch(){let dir=tempfile::tempdir().unwrap();let p=dir.path().join("default.custom.yaml");fs::write(&p,"patch: false").unwrap();assert!(safe_patch(dir.path(),"default.custom.yaml","menu/page_size",Value::Bool(true)).is_err());assert_eq!(fs::read_to_string(p).unwrap(),"patch: false");}
}
