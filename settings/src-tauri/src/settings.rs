use serde::Serialize;
use serde_yaml::{Mapping,Value};
use std::{collections::BTreeMap,fs,path::{Path,PathBuf},io::Write,process::Command,sync::Mutex};
use crate::platform;
pub(crate) static WRITE_LOCK: Mutex<()> = Mutex::new(());
#[derive(Serialize)]
pub struct Status { installed:bool,horizontal:bool,page_size:u32,font_point:u32,corner_radius:u32,font_face:String,label_font_face:String,comment_font_face:String,label_font_point:u32,comment_font_point:u32,round_corner:u32,candidate_spacing:u32,margin_x:u32,margin_y:u32,shadow_radius:u32,shift_l:String,shift_r:String,global_ascii:bool,remember_app_language:bool,english_completion:bool,cree_uv:Option<bool>,cree_emoji:bool,cree_kaomoji:bool,cree_extra_count:u32,typora_inline:bool,rules:BTreeMap<String,bool>,user_dir:String }
fn err(e:impl std::fmt::Display)->String{e.to_string()}
pub(crate) fn yaml(path:&Path)->Result<Value,String>{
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
    let w=config(&root,&user,"cree.yaml")?;
    let d=config(&root,&user,"default.yaml")?;
    let horizontal=patch_value(&user.join("cree.custom.yaml"),"style/horizontal")?.and_then(|x|x.as_bool()).or_else(||w["style"]["horizontal"].as_bool()).unwrap_or(true);
    let page_size=patch_value(&user.join("default.custom.yaml"),"menu/page_size")?.and_then(|x|x.as_u64()).or_else(||d["menu"]["page_size"].as_u64()).unwrap_or(6).clamp(1,9) as u32;
    let mut rules=BTreeMap::new();
    if let Some(m)=w["app_options"].as_mapping(){for(k,v)in m{if let(Some(name),Some(b))=(k.as_str(),v["ascii_mode"].as_bool()){rules.insert(name.to_owned(),b);}}}
    let custom=user.join("cree.custom.yaml");
    if custom.exists(){
      let doc=yaml(&custom)?;
      if let Some(p)=doc.get("patch").and_then(Value::as_mapping){
        for (k,v) in p {
          if let Some(key)=k.as_str(){
            if let Some(name)=key.strip_prefix("app_options/").and_then(|x|x.strip_suffix("/ascii_mode")){
              if let Some(b)=v.as_bool(){rules.insert(name.to_owned(),b);}else if v.is_null(){rules.remove(name);}
            }
          }
        }
      }
    }
    let p=user.join("cree.custom.yaml");
    let font_point=patch_value(&p,"style/font_point")?.and_then(|v|v.as_u64()).or_else(||w["style"]["font_point"].as_u64()).unwrap_or(13).clamp(8,36) as u32;
    let corner_radius=patch_value(&p,"style/layout/corner_radius")?.and_then(|v|v.as_u64()).or_else(||w["style"]["layout"]["corner_radius"].as_u64()).unwrap_or(14).clamp(0,30) as u32;
    let font_face=patch_value(&p,"style/font_face")?.and_then(|v|v.as_str().map(str::to_owned)).or_else(||w["style"]["font_face"].as_str().map(str::to_owned)).unwrap_or_else(||"Microsoft YaHei UI".into());
    let str_style=|key:&str,fallback:&str|->Result<String,String>{Ok(patch_value(&p,&format!("style/{key}"))?.and_then(|v|v.as_str().map(str::to_owned)).or_else(||w["style"][key].as_str().map(str::to_owned)).filter(|x|!x.is_empty()).unwrap_or_else(||fallback.into()))};
    let num_style=|key:&str,fallback:u32,max:u32|->Result<u32,String>{
      let path=format!("style/{key}");
      let mut node=&w;for part in path.split('/'){node=node.get(part).unwrap_or(&Value::Null);}
      Ok(patch_value(&p,&path)?.and_then(|v|v.as_u64()).or_else(||node.as_u64()).unwrap_or(fallback as u64).min(max as u64) as u32)
    };
    let label_font_face=str_style("label_font_face","Segoe UI")?;
    let comment_font_face=str_style("comment_font_face",&font_face)?;
    let label_font_point=num_style("label_font_point",10,36)?;
    let comment_font_point=num_style("comment_font_point",10,36)?;
    let round_corner=num_style("layout/round_corner",8,30)?;
    let candidate_spacing=num_style("layout/candidate_spacing",14,40)?;
    let margin_x=num_style("layout/margin_x",10,40)?;
    let margin_y=num_style("layout/margin_y",8,40)?;
    let shadow_radius=num_style("layout/shadow_radius",8,30)?;
    let dc=user.join("default.custom.yaml");
    let shift=|key:&str,fallback:&str|->Result<String,String>{
        let mode=patch_value(&dc,&format!("cree_shift/{key}"))?.and_then(|v|v.as_str().map(str::to_owned)).or_else(||d["cree_shift"][key].as_str().map(str::to_owned));
        if let Some(v)=mode{if valid_shift(&v){return Ok(v)}}
        let legacy=patch_value(&dc,&format!("ascii_composer/switch_key/{key}"))?.and_then(|v|v.as_str().map(str::to_owned)).or_else(||d["ascii_composer"]["switch_key"][key].as_str().map(str::to_owned));
        Ok(match legacy.as_deref(){
            Some("inline_ascii")=>"temporary".into(),
            Some("noop") if key=="Shift_R"=>"temporary".into(),
            Some(v) if valid_shift(v)=>v.into(),
            _=>fallback.into()
        })
    };
    let shift_l=shift("Shift_L","commit_code")?;
    let shift_r=shift("Shift_R","temporary")?;
    let global_ascii=patch_value(&p,"global_ascii")?.and_then(|v|v.as_bool()).or_else(||w["global_ascii"].as_bool()).unwrap_or(false);
    let remember_app_language=patch_value(&p,"cree_remember_app_language")?.and_then(|v|v.as_bool()).or_else(||w["cree_remember_app_language"].as_bool()).unwrap_or(false);
    let english_completion=patch_value(&p,"cree_english_completion")?.and_then(|v|v.as_bool()).or_else(||w["cree_english_completion"].as_bool()).unwrap_or(false);
    let chinese_custom=user.join("wanxiang.custom.yaml");
    let cree_uv=uv_status(&chinese_custom)?;
    let cree_emoji=patch_value(&chinese_custom,"cree_extras/emoji")?.and_then(|v|v.as_bool()).unwrap_or(true);
    let cree_kaomoji=patch_value(&chinese_custom,"cree_extras/kaomoji")?.and_then(|v|v.as_bool()).unwrap_or(true);
    let cree_extra_count=if patch_value(&chinese_custom,"cree_extras/count")?.and_then(|v|v.as_u64())==Some(1){1}else{2};
    let typora_inline=patch_value(&p,"app_options/typora.exe/inline_preedit")?.and_then(|v|v.as_bool()).or_else(||w["app_options"]["typora.exe"]["inline_preedit"].as_bool()).or_else(||w["style"]["inline_preedit"].as_bool()).unwrap_or(true);
    Ok(Status{installed:true,horizontal,page_size,font_point,corner_radius,font_face,label_font_face,comment_font_face,label_font_point,comment_font_point,round_corner,candidate_spacing,margin_x,margin_y,shadow_radius,shift_l,shift_r,global_ascii,remember_app_language,english_completion,cree_uv,cree_emoji,cree_kaomoji,cree_extra_count,typora_inline,rules,user_dir:user.to_string_lossy().into_owned()})
}
pub(crate) fn safe_patch(user:&Path,file:&str,key:&str,value:Value)->Result<(),String>{
    safe_patch_many(user,file,vec![(key.to_owned(),value)])
}
pub(crate) fn safe_patch_many(user:&Path,file:&str,updates:Vec<(String,Value)>)->Result<(),String>{
    edit_patch(user,file,updates,Vec::new())
}
pub(crate) fn edit_patch(user:&Path,file:&str,updates:Vec<(String,Value)>,remove:Vec<String>)->Result<(),String>{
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
    let mut changed=false;
    for key in remove{changed |= pm.remove(Value::String(key)).is_some();}
    for (key,value) in updates{let key=Value::String(key);if pm.get(&key)!=Some(&value){pm.insert(key,value);changed=true;}}
    if !changed{return Ok(())}
    let contents=serde_yaml::to_string(&doc).map_err(err)?;
    if path.exists(){crate::profile::preserve(user,&path)?;}
    let mut tmp=tempfile::NamedTempFile::new_in(user).map_err(err)?;
    tmp.write_all(contents.as_bytes()).map_err(err)?;
    if let Ok(old)=fs::metadata(&path).and_then(|m|m.modified()){
        let now=std::time::SystemTime::now();
        let sec=|t:std::time::SystemTime|t.duration_since(std::time::UNIX_EPOCH).ok().map(|d|d.as_secs());
        if sec(old)>=sec(now){
            tmp.as_file().set_modified(old+std::time::Duration::from_secs(1)).map_err(err)?;
        }
    }
    tmp.as_file().sync_all().map_err(err)?;
    tmp.persist(&path).map_err(err)?;
    Ok(())
}
#[tauri::command]
pub fn set_horizontal(value:bool)->Result<(),String>{let(_,u)=platform::paths()?;safe_patch(&u,"cree.custom.yaml","style/horizontal",Value::Bool(value))}
#[tauri::command]
pub fn set_page_size(value:u32)->Result<(),String>{if !(1..=9).contains(&value){return Err("候选数量必须为 1–9".into())}let(_,u)=platform::paths()?;safe_patch(&u,"default.custom.yaml","menu/page_size",serde_yaml::to_value(value).map_err(err)?)}
#[tauri::command]
pub fn set_candidate_style(key:String,value:Value)->Result<(),String>{
    let path=match key.as_str(){
        "font_point" if value.as_u64().is_some_and(|v|(8..=36).contains(&v))=>"style/font_point",
        "corner_radius" if value.as_u64().is_some_and(|v|v<=30)=>"style/layout/corner_radius",
        "font_face"|"label_font_face"|"comment_font_face" if value.as_str().is_some_and(|v|!v.trim().is_empty()&&v.len()<=200&&!v.chars().any(char::is_control))=>match key.as_str(){"font_face"=>"style/font_face","label_font_face"=>"style/label_font_face",_=>"style/comment_font_face"},
        "label_font_point"|"comment_font_point" if value.as_u64().is_some_and(|v|(8..=36).contains(&v))=>if key=="label_font_point"{"style/label_font_point"}else{"style/comment_font_point"},
        "round_corner"|"shadow_radius" if value.as_u64().is_some_and(|v|v<=30)=>if key=="round_corner"{"style/layout/round_corner"}else{"style/layout/shadow_radius"},
        "candidate_spacing"|"margin_x"|"margin_y" if value.as_u64().is_some_and(|v|v<=40)=>match key.as_str(){"candidate_spacing"=>"style/layout/candidate_spacing","margin_x"=>"style/layout/margin_x",_=>"style/layout/margin_y"},
        _=>return Err("不支持的候选栏设置".into())
    };
    let (_,u)=platform::paths()?;safe_patch(&u,"cree.custom.yaml",path,value)
}
fn valid_shift(v:&str)->bool{matches!(v,"toggle"|"temporary"|"commit_code"|"commit_text"|"clear"|"noop")}
fn native_shift(v:&str)->&str{if matches!(v,"toggle"|"temporary"){"noop"}else{v}}
#[tauri::command]
pub fn set_input_option(key:String,value:Value)->Result<(),String>{
    if key=="cree_uv" {
        let enabled=value.as_bool().ok_or("U/V 兼容开关无效")?;
        let (_,user)=platform::paths()?;
        return set_uv(&user,enabled);
    }
    if matches!(key.as_str(),"Shift_L"|"Shift_R"){
        let v=value.as_str().filter(|v|valid_shift(v)).ok_or("不支持的 Shift 行为")?;
        let(_,u)=platform::paths()?;
        return safe_patch_many(&u,"default.custom.yaml",vec![
            (format!("cree_shift/{key}"),Value::String(v.into())),
            (format!("ascii_composer/switch_key/{key}"),Value::String(native_shift(v).into()))]);
    }
    let (file,path): (&str,&str)=match key.as_str(){
        "global_ascii" if value.as_bool().is_some()=>("cree.custom.yaml","global_ascii"),
        "remember_app_language" if value.as_bool().is_some()=>("cree.custom.yaml","cree_remember_app_language"),
        "english_completion" if value.as_bool().is_some()=>("cree.custom.yaml","cree_english_completion"),
        "cree_emoji" if value.as_bool().is_some()=>("wanxiang.custom.yaml","cree_extras/emoji"),
        "cree_kaomoji" if value.as_bool().is_some()=>("wanxiang.custom.yaml","cree_extras/kaomoji"),
        "cree_extra_count" if matches!(value.as_u64(),Some(1)|Some(2))=>("wanxiang.custom.yaml","cree_extras/count"),
        "typora_inline" if value.as_bool().is_some()=>("cree.custom.yaml","app_options/typora.exe/inline_preedit"),
        _=>return Err("不支持的输入设置".into())
    };
    let(_,u)=platform::paths()?;safe_patch(&u,file,path,value)
}
fn deployer(root:PathBuf)->PathBuf{root.join("CreeIMEDeployer.exe")}
// A fast deployment is permitted only after a verified full deployment of the
// same input sources and compiled workspace. Unknown/changed inputs fall back.
fn deploy_fingerprint(root:&Path,user:&Path)->Result<String,String>{
    use sha2::{Digest,Sha256};
    use std::io::Read;
    fn walk(dir:&Path,prefix:&str,user_side:bool,hash:&mut Sha256,depth:usize)->Result<(),String>{
        if depth>20{return Err("目录层级过深".into())}
        let mut entries=fs::read_dir(dir).map_err(err)?.collect::<Result<Vec<_>,_>>().map_err(err)?;
        entries.sort_by_key(|e|e.file_name());
        for e in entries{
            let name=e.file_name().into_string().map_err(|_|"非 Unicode 文件名")?;
            let rel=format!("{prefix}{name}");
            let path=e.path();
            let meta=fs::symlink_metadata(&path).map_err(err)?;
            if user_side {
                if name.ends_with(".bak")||name.ends_with(".userdb")||name.ends_with(".userdb.txt")||name.ends_with(".part")||name.ends_with(".lock")||name.starts_with(".tmp")||name=="cree-deploy-fingerprint-v011"||name=="cree-applied-v037"||name.starts_with("cree-learning-backup-")||name=="user.yaml"||name=="installation.yaml"||name=="trash"||name=="sync"||rel=="cree.custom.yaml"||rel=="build/cree.yaml" {continue}
            }
            // The fast path cannot safely follow user-supplied links.
            if meta.file_type().is_symlink(){return Err("含链接，使用完整部署".into())}
            #[cfg(windows)] {use std::os::windows::fs::MetadataExt;if meta.file_attributes()&0x400!=0{return Err("含重解析点，使用完整部署".into())}}
            if meta.is_dir(){walk(&path,&format!("{rel}/"),user_side,hash,depth+1)?;continue}
            if !meta.is_file(){return Err("非普通文件".into())}
            hash.update((rel.len() as u64).to_le_bytes());hash.update(rel.as_bytes());
            hash.update(meta.len().to_le_bytes());
            // Compiled binary outputs and the fixed grammar model are large.
            // Include their metadata; fully hash source text and other resources.
            if (user_side&&rel.starts_with("build/")&&name.ends_with(".bin"))||name.ends_with(".gram"){
                let modified=meta.modified().map_err(err)?.duration_since(std::time::UNIX_EPOCH).map_err(err)?;
                hash.update(modified.as_nanos().to_le_bytes());
            }else{
                let mut file=fs::File::open(path).map_err(err)?;let mut buffer=[0u8;65536];
                loop{let n=file.read(&mut buffer).map_err(err)?;if n==0{break}hash.update(&buffer[..n]);}
            }
        }
        Ok(())
    }
    let mut h=Sha256::new();h.update(b"cree-v011-deploy-v1");
    walk(&root.join("data"),"shared/",false,&mut h,0)?;
    walk(user,"",true,&mut h,0)?;
    Ok(format!("{:x}",h.finalize()))
}
static DEPLOY_PHASE:std::sync::atomic::AtomicU8=std::sync::atomic::AtomicU8::new(0);
fn phase(n:u8){DEPLOY_PHASE.store(n,std::sync::atomic::Ordering::Release)}
#[tauri::command]
pub fn deployment_progress()->String{
 match DEPLOY_PHASE.load(std::sync::atomic::Ordering::Acquire){
  1=>"正在检查配置",2=>"正在快速更新配置",3=>"正在部署输入方案",4=>"正在验证配置",
  5=>"正在重启并检查输入服务",_=>"正在修改配置中"
 }.into()
}
struct DeployPhase;
impl Drop for DeployPhase{fn drop(&mut self){phase(0)}}
fn cree_apply_digest(user:&Path)->Result<String,String>{
    use sha2::{Digest,Sha256};
    let mut hash=Sha256::new();
    for name in ["cree.custom.yaml","build/cree.yaml"]{
        let file=user.join(name);
        if name=="cree.custom.yaml" && !file.exists(){hash.update(b"absent");continue}
        check_regular(&file,false)?;
        let meta=fs::metadata(&file).map_err(err)?;
        if meta.len()>8*1024*1024{return Err("外观配置超过限制".into())}
        hash.update(meta.len().to_le_bytes());hash.update(fs::read(file).map_err(err)?);
    }
    Ok(format!("{:x}",hash.finalize()))
}
fn write_cache(user:&Path,path:&Path,value:&str){
    if let Ok(mut temp)=tempfile::NamedTempFile::new_in(user){
        if temp.write_all(value.as_bytes()).is_ok(){let _=temp.persist_noclobber(path);}
    }
}
fn run_deploy(full:bool)->Result<String,String>{
    let _lock=WRITE_LOCK.lock().map_err(err)?;
    let _phase=DeployPhase;
    deploy_locked(full)
}
fn deploy_locked(full:bool)->Result<String,String>{
    let(root,user)=platform::paths()?;
    let timer=std::time::Instant::now();
    phase(1);
    let cache=user.join("cree-deploy-fingerprint-v011");
    let before=if full{None}else{deploy_fingerprint(&root,&user).ok()};
    let fast=!full && before.is_some() && check_regular(&cache,false).is_ok() && fs::read_to_string(&cache).ok().as_ref()==before.as_ref();
    let applied=user.join("cree-applied-v037");
    let same=cree_apply_digest(&user).ok();
    if fast && same.is_some() && check_regular(&applied,false).is_ok() &&
        fs::read_to_string(&applied).ok().as_ref()==same.as_ref() && verify_deployed(&user).is_ok(){
        return Ok("配置未变化，无需部署".into())
    }
    // Invalidate both verified markers before any deployment, including failures.
    let _=fs::remove_file(&cache);
    let _=fs::remove_file(&applied);
    let run=|arg:&str|->Result<(),String>{
        phase(if arg=="/deploy-cree"{2}else{3});
        let status=Command::new(deployer(root.clone())).arg(arg).status().map_err(err)?;
        if !status.success(){return Err(format!("部署失败：{status}"))}
        phase(4);verify_deployed(&user)
    };
    let used_fast=if fast && run("/deploy-cree").is_ok(){true}else{run("/deploy")?;false};
    if std::env::var("GITHUB_ACTIONS").ok().as_deref()==Some("true"){
        if let Some(dir)=std::env::var_os("RUNNER_TEMP"){
            use std::io::Write as _;
            if let Ok(mut log)=fs::OpenOptions::new().create(true).append(true).open(PathBuf::from(dir).join("cree-deploy-timing.txt")){
                let _=writeln!(log,"fast={used_fast} elapsed_ms={}",timer.elapsed().as_millis());
            }
        }
    }
    if let Ok(after)=deploy_fingerprint(&root,&user){
        // For fast deployments only retain the baseline if unrelated files
        // stayed unchanged. Never overwrite arbitrary existing links.
        if !used_fast||before.as_ref()==Some(&after){
            write_cache(&user,&cache,&after);
            if let Ok(digest)=cree_apply_digest(&user){write_cache(&user,&applied,&digest);}
        }
    }
    Ok(format!("{} · {:.1} 秒",if used_fast{"配置已更新"}else{"完整部署完成"},timer.elapsed().as_secs_f64()))
}
#[tauri::command]
pub async fn deploy()->Result<String,String>{
    tauri::async_runtime::spawn_blocking(||run_deploy(false)).await.map_err(err)?
}
#[tauri::command]
pub async fn deploy_full()->Result<String,String>{
    tauri::async_runtime::spawn_blocking(||run_deploy(true)).await.map_err(err)?
}

// Quick Word, dictionary and CI callers keep the existing deployment semantics.
// Only an explicit Apply requests a fresh service, even after a verified no-op.
#[cfg(windows)]
fn apply_locked(full: bool) -> Result<String, String> {
    let _lock = WRITE_LOCK.try_lock().map_err(|_| "正在写入配置，请稍后重试")?;
    let _applying = crate::service_restart::begin_apply()?;
    let _phase = DeployPhase;
    let (root, _) = platform::paths()?;
    deploy_locked(full)?;
    phase(5);
    crate::service_restart::restart(&root)
        .map_err(|e| format!("配置已保存，未能确认输入服务重启。{e}"))?;
    Ok("配置已应用，输入服务已重启".into())
}

#[tauri::command]
pub async fn apply_and_restart(full: bool) -> Result<String, String> {
    #[cfg(windows)]
    return tauri::async_runtime::spawn_blocking(move || apply_locked(full)).await.map_err(err)?;
    #[cfg(not(windows))]
    {
        let _ = full;
        Err("仅支持 Windows".into())
    }
}
#[tauri::command]
pub fn open_user_dir()->Result<(),String>{let(_,u)=platform::paths()?;platform::open_folder(&u)}
#[tauri::command]
pub fn copy_phrase(value:String)->Result<(),String>{if value.len()>32768{return Err("内容过长".into())}arboard::Clipboard::new().map_err(err)?.set_text(value).map_err(err)}
#[cfg(test)]
mod tests {
 use super::*;
 #[test] fn patch_keeps_other_keys_and_backup(){let dir=tempfile::tempdir().unwrap();let p=dir.path().join("default.custom.yaml");fs::write(&p,"patch:\n  other: yes\n  menu/page_size: 6\n").unwrap();safe_patch(dir.path(),"default.custom.yaml","menu/page_size",serde_yaml::to_value(8).unwrap()).unwrap();let v=yaml(&p).unwrap();assert_eq!(v["patch"]["menu/page_size"].as_u64(),Some(8));assert!(v["patch"].get("other").is_some());assert_eq!(fs::read_dir(dir.path()).unwrap().count(),2);}
 #[test] fn refuses_invalid_patch(){let dir=tempfile::tempdir().unwrap();let p=dir.path().join("default.custom.yaml");fs::write(&p,"patch: false").unwrap();assert!(safe_patch(dir.path(),"default.custom.yaml","menu/page_size",Value::Bool(true)).is_err());assert_eq!(fs::read_to_string(p).unwrap(),"patch: false");}
}

pub(crate) fn app_name(name:&str)->Result<String,String>{
    let name=name.trim().to_lowercase();
    if name.len()>128 || name.len()<=4 || !name.ends_with(".exe") || !name.chars().all(|c|c.is_alphanumeric()||"._- +()".contains(c)) || name.contains(".."){return Err("请输入有效的 .exe 进程名".into())}
    Ok(name)
}
#[derive(Serialize)]
pub struct RunningApp {name:String,path:String}
#[tauri::command]
pub async fn running_apps()->Result<Vec<RunningApp>,String>{
    #[cfg(windows)] {
        tauri::async_runtime::spawn_blocking(||{
            let system=sysinfo::System::new_all();
            let mut items=BTreeMap::new();
            for p in system.processes().values(){
                if let Some(exe)=p.exe(){
                    if let Some(n)=exe.file_name().and_then(|x|x.to_str()){
                        if let Ok(name)=app_name(n){
                            items.entry(name.clone()).or_insert(RunningApp{name,path:exe.to_string_lossy().into_owned()});
                        }
                    }
                }
            }
            Ok(items.into_values().collect())
        }).await.map_err(err)?
    }
    #[cfg(not(windows))] {Err("此平台尚未支持应用选择".into())}
}
#[tauri::command]
pub async fn choose_exe()->Result<Option<String>,String>{
    #[cfg(windows)] {
        let result=rfd::AsyncFileDialog::new().add_filter("Windows 应用", &["exe"]).pick_file().await;
        result.map(|f|f.path().file_name().and_then(|n|n.to_str()).ok_or("文件名无效".to_string()).and_then(app_name)).transpose()
    }
    #[cfg(not(windows))] {Err("此平台尚未支持应用选择".into())}
}

// The actual Rime dictionary is the source of truth, not a separate UI database.
// Preserve header, all untouched rows, and raw Rime escapes.
#[derive(Serialize)]
pub struct PhraseRow {pub code:String,pub rime_text:String,pub weight:String,pub group:Option<String>}
pub(crate) fn check_regular(path:&Path, directory:bool)->Result<(),String>{
    let meta=fs::symlink_metadata(path).map_err(err)?;
    if meta.file_type().is_symlink() || (directory && !meta.is_dir()) || (!directory && !meta.is_file()){return Err("不修改链接或非普通文件".into())}
    #[cfg(windows)] {use std::os::windows::fs::MetadataExt;if meta.file_attributes()&0x400!=0{return Err("不修改重解析点".into())}}
    Ok(())
}
fn phrase_source(root:&Path,user:&Path)->Result<String,String>{
    let local=user.join("custom_phrase.dict.yaml");
    check_regular(user,true)?;
    let p=match fs::symlink_metadata(&local){Ok(_)=>{check_regular(&local,false)?;local},Err(e) if e.kind()==std::io::ErrorKind::NotFound=>root.join("data/custom_phrase.dict.yaml"),Err(e)=>return Err(err(e))};
    let text=fs::read_to_string(p).map_err(err)?;
    if text.len()>4*1024*1024{return Err("词典超过 4 MB，请使用原生词典管理".into())}
    if !text.lines().any(|l|l.trim()=="..."){return Err("词典头格式不支持".into())}
    Ok(text)
}
fn phrase_rows(text:&str)->Vec<PhraseRow>{
    let mut body=false;let mut rows=Vec::new();let mut group=None;
    for l in text.lines(){
        if !body {if l.trim()=="..."{body=true;}continue}
        if let Some(g)=l.strip_prefix("# cree-category: "){group=Some(g.to_owned());continue}
        if l.trim().is_empty()||l.starts_with('#'){group=None;continue}
        let a:Vec<_>=l.split('\t').collect();
        if a.len()==3{rows.push(PhraseRow{rime_text:a[0].into(),code:a[1].into(),weight:a[2].into(),group:group.take()});}else{group=None;}
    }rows
}
#[tauri::command]
pub fn read_phrases()->Result<Vec<PhraseRow>,String>{let(r,u)=platform::paths()?;Ok(phrase_rows(&phrase_source(&r,&u)?))}
fn edit_dictionary(text:&str,old_code:&str,old_text:&str,code:&str,value:&str,weight:u32,group:&str,remove:bool)->Result<String,String>{
    let editing=!old_code.is_empty();
    if remove&&!editing{return Err("缺少原词条".into())}
    if !remove {
        if code.trim().is_empty()||code.len()>80||!code.chars().all(|c|c.is_ascii_lowercase()||c.is_ascii_digit()||c=='\''||c==' '){return Err("编码仅支持小写字母、数字、空格及单引号".into())}
        if value.trim().is_empty()||value.len()>16384||value.contains(['\t','\r','\n','\0'])||value.starts_with('#')||weight>100000{return Err("请使用单行 Rime 原始内容；换行用 \\n，制表符用 \\t".into())}
        if group.trim().is_empty()||group.trim()=="全部"||group.len()>100||group.chars().any(char::is_control){return Err("分类名称无效".into())}
    }
    let rows=phrase_rows(text);
    if editing&&rows.iter().filter(|r|r.code==old_code&&r.rime_text==old_text).count()!=1{return Err("原词条不存在或重复，请刷新".into())}
    if !remove&&rows.iter().any(|r|r.code==code&&r.rime_text==value&&!(editing&&r.code==old_code&&r.rime_text==old_text)){return Err("词条已存在".into())}
    let new=format!("# cree-category: {}\n{value}\t{code}\t{weight}\n",group.trim());
    let mut out=String::new();let mut body=false;let mut pending="";
    for line in text.split_inclusive('\n'){
        let l=line.trim_end_matches(['\r','\n']);
        if !body&&l.trim()=="..."{body=true;out.push_str(line);continue}
        if body&&l.starts_with("# cree-category: "){out.push_str(pending);pending=line;continue}
        let a:Vec<_>=l.split('\t').collect();
        if body&&editing&&a.len()==3&&a[0]==old_text&&a[1]==old_code{
            if !remove{out.push_str(&new);}
        }else{out.push_str(pending);out.push_str(line);}
        pending="";
    }
    out.push_str(pending);
    if !editing{if !out.ends_with('\n'){out.push('\n');}out.push_str(&new);}
    Ok(out)
}
fn write_phrase_change(old_code:&str,old_text:&str,code:&str,value:&str,weight:u32,group:&str,remove:bool)->Result<(),String>{
    let _lock=WRITE_LOCK.lock().map_err(err)?;
    let (r,u)=platform::paths()?;
    let source=phrase_source(&r,&u)?;
    let output=edit_dictionary(&source,old_code,old_text,code,value,weight,group,remove)?;
    let path=u.join("custom_phrase.dict.yaml");
    if path.exists(){crate::profile::preserve(&u,&path)?;}
    let mut tmp=tempfile::NamedTempFile::new_in(&u).map_err(err)?;
    tmp.write_all(output.as_bytes()).map_err(err)?;tmp.as_file().sync_all().map_err(err)?;tmp.persist(&path).map_err(err)?;
    Ok(())
}
#[tauri::command]
pub fn save_phrase(old_code:String,old_text:String,code:String,value:String,weight:u32,group:String)->Result<(),String>{
    write_phrase_change(&old_code,&old_text,&code,&value,weight,&group,false)
}
#[tauri::command]
pub fn remove_phrase(code:String,value:String)->Result<(),String>{
    write_phrase_change(&code,&value,"","",0,"",true)
}
#[cfg(test)]
mod phrase_tests {
    use super::*;
    #[test]fn preserves_other_rows(){let a="---\nname: custom_phrase\n...\n甲\tjia\t100\n乙\tyi\t100\n";let b=edit_dictionary(a,"jia","甲","jia","新",99,"代码",false).unwrap();assert!(b.contains("乙\tyi\t100"));assert!(b.contains("新\tjia\t99"));assert!(!b.contains("甲\tjia"));assert!(edit_dictionary(&b,"","","yi","乙",100,"代码",false).is_err());}
    #[test]fn category_and_delete(){let a="...\n# cree-category: 数学\n甲\tjia\t100\n乙\tyi\t100\n";let b=edit_dictionary(a,"jia","甲","","",0,"",true).unwrap();assert_eq!(phrase_rows(&b).len(),1);assert!(!b.contains("数学"));assert_eq!(phrase_rows(a)[0].group.as_deref(),Some("数学"));}
    #[test]fn valid_process_names(){assert_eq!(app_name("Notepad++.EXE").unwrap(),"notepad++.exe");assert!(app_name("C:\\bad.exe").is_err());}
    #[test]fn rejects_injection(){assert!(edit_dictionary("...\n","","","abc","x\ny",100,"代码",false).is_err());}
}

#[tauri::command]
pub async fn maintenance(action:String)->Result<(),String>{
    tauri::async_runtime::spawn_blocking(move||{
        let (root,_)=platform::paths()?;
        match action.as_str(){
          "program" => platform::open_folder(&root),
          "logs" => platform::open_folder(&std::env::temp_dir().join("rime.cree-ime")),
          "restart" => {
            #[cfg(windows)]
            {
              let _lock=WRITE_LOCK.try_lock().map_err(|_|"正在写入配置，请稍后重试")?;
              let _applying=crate::service_restart::begin_apply()?;
              crate::service_restart::restart(&root)
            }
            #[cfg(not(windows))]
            Err("仅支持 Windows".into())
          },
          _=>Err("未知维护操作".into())
        }
    }).await.map_err(err)?
}

fn verify_deployed(user:&Path)->Result<(),String>{
    for name in ["cree","default","wanxiang","wanxiang_english"]{
        let custom=user.join(format!("{name}.custom.yaml"));
        if !custom.exists(){continue}
        let doc=yaml(&custom)?;
        let Some(patch)=doc.get("patch").and_then(Value::as_mapping) else {continue};
        let actual=yaml(&user.join("build").join(if name=="wanxiang"||name=="wanxiang_english"{format!("{name}.schema.yaml")}else{format!("{name}.yaml")}))?;
        for (k,v) in patch{
            let Some(key)=k.as_str() else {continue};
            if name=="wanxiang" && key=="speller/algebra" {
                if let Some(mode)=uv_profile(&doc["patch"]) {
                    let rules=actual["speller"]["algebra"].as_sequence().ok_or("无法读取已部署的拼音规则")?;
                    let compatible=rules.iter().any(|line|line.as_str()==Some("fuzz/^([nl])u$/$1v/"));
                    if compatible==mode.ends_with("_strict") {return Err("U/V 兼容设置未生效".into())}
                }
            }
            let tracked=match name{
                "cree"=>matches!(key,"style/color_scheme"|"style/color_scheme_dark"|"style/horizontal"|"style/font_point"|"style/font_face"|"style/layout/corner_radius"|"style/label_font_face"|"style/comment_font_face"|"style/label_font_point"|"style/comment_font_point"|"style/layout/round_corner"|"style/layout/candidate_spacing"|"style/layout/margin_x"|"style/layout/margin_y"|"style/layout/shadow_radius"|"global_ascii"|"cree_remember_app_language"|"cree_english_completion"|"app_options/typora.exe/inline_preedit") || (key.starts_with("app_options/")&&(key.ends_with("/ascii_mode")||key.ends_with("/inline_preedit")||key.ends_with("/cree_english_completion")||key.ends_with("/cree_theme"))),
                "wanxiang"=>matches!(key,"translator/enable_user_dict"|"translator/contextual_suggestions"|"cree_rank/chinese"|"cree_extras/emoji"|"cree_extras/kaomoji"|"cree_extras/count"),
                "wanxiang_english"=>matches!(key,"cree_rank/high_frequency"|"cree_rank/common_only"),
                _=>matches!(key,"switcher/hotkeys"|"menu/page_size"|"ascii_composer/switch_key/Shift_L"|"ascii_composer/switch_key/Shift_R"|"cree_shift/Shift_L"|"cree_shift/Shift_R")
            };
            if !tracked{continue}
            let mut cur=&actual;
            for part in key.split('/'){cur=cur.get(part).unwrap_or(&Value::Null);}
            // Rime serializes booleans either as YAML bool or textual bool.
            let equal=cur==v || (v.as_bool().is_some()&&cur.as_str()==v.as_bool().map(|x|if x{"true"}else{"false"})) ||
                (v.as_u64().is_some()&&cur.as_str().and_then(|x|x.parse::<u64>().ok())==v.as_u64());
            if !equal{return Err(format!("部署后配置未匹配：{key}"))}
        }
    }
    Ok(())
}
pub fn ci_config_test()->Result<(),String>{
    if std::env::var("GITHUB_ACTIONS").ok().as_deref()!=Some("true") || std::env::var("RUNNER_ENVIRONMENT").ok().as_deref()!=Some("github-hosted"){return Err("仅限云端测试".into())}
    let(root,user)=platform::paths()?;
    let deploy_once=||->Result<(),String>{
      let p=Command::new(deployer(root.clone())).arg("/deploy").status().map_err(err)?;
      if !p.success(){return Err(format!("deploy exit {p}"))}
      verify_deployed(&user)
    };
    verify_grave(&user)?;
    crate::app_icons::ci_icon_test()?;
    crate::lexicon::ci_preview_test()?;
    crate::lexicon::ci_pack_test()?;
    crate::lexicon::ci_add_word()?;
    let external="---\nname: demo\ncolumns: [text, code, weight]\n...\n你你你你你你\tnǐ nǐ nǐ nǐ nǐ nǐ\t10000\n".to_string();
    crate::lexicon::inspect_import(external.clone())?;
    crate::lexicon::import_words(external)?;
    let numeric="---\nname: numeric\ncolumns: [code, text, weight]\n...\nni3 ni3 ni3 ni3 ni3\t你你你你你\t100\n".to_string();
    crate::lexicon::inspect_import(numeric.clone())?;
    crate::lexicon::import_words(numeric)?;
    crate::lexicon::set_learning(true)?;
    use crate::app_rules::{set_app_rule,remove_app_rule,Options};
    set_app_rule("notepad++.exe".into(),false,Options{punctuation:Some("english".into()),..Default::default()})?;
    set_app_rule("cree-ci-check.exe".into(),true,Options{punctuation:Some("chinese".into()),..Default::default()})?;
    set_page_size(8)?;
    set_input_option("Shift_L".into(),Value::String("commit_text".into()))?;
    set_input_option("Shift_R".into(),Value::String("noop".into()))?;
    set_input_option("global_ascii".into(),Value::Bool(false))?;
    set_input_option("remember_app_language".into(),Value::Bool(true))?;
    set_input_option("english_completion".into(),Value::Bool(true))?;
    set_input_option("cree_uv".into(),Value::Bool(false))?;
    set_input_option("cree_emoji".into(),Value::Bool(false))?;
    set_input_option("cree_kaomoji".into(),Value::Bool(true))?;
    set_input_option("cree_extra_count".into(),serde_yaml::to_value(1).map_err(err)?)?;
    set_input_option("typora_inline".into(),Value::Bool(false))?;
    set_candidate_style("font_point".into(),serde_yaml::to_value(16).map_err(err)?)?;
    set_candidate_style("round_corner".into(),serde_yaml::to_value(16).map_err(err)?)?;
    set_candidate_style("label_font_face".into(),Value::String("Segoe UI".into()))?;
    save_phrase("".into(),"".into(),"zzcreecitest".into(),"Cree CI".into(),100,"测试".into())?;
    deploy_once()?;
    crate::lexicon::ci_verify_word()?;
    let compiled=config(&root,&user,"cree.yaml")?;
    for (name,english,punctuation) in [("notepad++.exe",false,true),("cree-ci-check.exe",true,false)]{
        let options=&compiled["app_options"][name];
        if options["ascii_mode"].as_bool()!=Some(english)||options["ascii_punct"].as_bool()!=Some(punctuation){
            return Err("应用语言或标点部署未生效".into())
        }
    }
    if read_status()?.shift_l!="commit_text" || read_status()?.shift_r!="noop" || read_status()?.typora_inline {return Err("输入设置读取不一致".into())}
    let extras=read_status()?;
    if !extras.remember_app_language{return Err("应用记忆设置读取不一致".into())}
    if extras.cree_uv!=Some(false){return Err("U/V 兼容关闭状态不一致".into())}
    if extras.cree_emoji || !extras.cree_kaomoji || extras.cree_extra_count!=1 {return Err("排序或表情设置读取不一致".into())}
    set_input_option("cree_uv".into(),Value::Bool(true))?;
    if read_status()?.cree_uv!=Some(true){return Err("U/V 兼容开启状态不一致".into())}
    set_input_option("cree_emoji".into(),Value::Bool(true))?;
    set_input_option("cree_kaomoji".into(),Value::Bool(true))?;
    set_input_option("cree_extra_count".into(),serde_yaml::to_value(2).map_err(err)?)?;
    set_input_option("Shift_L".into(),Value::String("commit_code".into()))?;
    set_input_option("Shift_R".into(),Value::String("temporary".into()))?;
    set_input_option("typora_inline".into(),Value::Bool(true))?;
    if !read_phrases()?.iter().any(|p|p.code=="zzcreecitest"&&p.group.as_deref()==Some("测试")){return Err("短语分类读取失败".into())}
    remove_phrase("zzcreecitest".into(),"Cree CI".into())?;
    remove_app_rule("notepad++.exe".into())?;
    remove_app_rule("cree-ci-check.exe".into())?;
    deploy_once()?;
    let compiled=config(&root,&user,"cree.yaml")?;
    if ["notepad++.exe","cree-ci-check.exe"].iter().any(|name|compiled["app_options"][*name]["ascii_punct"].as_bool().is_some()){
       return Err("删除应用规则后标点设置仍然存在".into())
    }
    if read_status()?.rules.contains_key("notepad++.exe")||read_status()?.rules.contains_key("cree-ci-check.exe"){return Err("规则删除未生效".into())}
    if read_phrases()?.iter().any(|p|p.code=="zzcreecitest"){return Err("短语删除未生效".into())}
    run_deploy(true)?;
    set_candidate_style("font_point".into(),serde_yaml::to_value(17).map_err(err)?)?;
    let report=run_deploy(false)?;
    if !report.starts_with("配置已更新"){return Err(format!("快速部署未命中：{report}"))}
    set_candidate_style("font_point".into(),serde_yaml::to_value(16).map_err(err)?)?;
    run_deploy(false)?;
    let report=run_deploy(false)?;
    if report!="配置未变化，无需部署"{return Err(format!("无变化应用未跳过：{report}"))}
    Ok(())
}

fn verify_grave(user:&Path)->Result<(),String>{
    let schema=yaml(&user.join("build/wanxiang.schema.yaml"))?;
    let expected=["\x60","\x60\x60\x60","·"];
    let actual=schema["punctuator"]["half_shape"]["\x60"].as_sequence().ok_or("反引号配置缺失")?;
    if actual.iter().map(Value::as_str).collect::<Vec<_>>()!=expected.iter().map(|x|Some(*x)).collect::<Vec<_>>(){return Err("反引号候选不匹配".into())}
    Ok(())
}
pub fn ci_verify_upgrade()->Result<(),String>{
    let (_,user)=platform::paths()?;
    verify_grave(&user)?;
    verify_deployed(&user)
}

pub fn ci_disable_english()->Result<(),String>{
 if std::env::var("GITHUB_ACTIONS").ok().as_deref()!=Some("true")||std::env::var("RUNNER_ENVIRONMENT").ok().as_deref()!=Some("github-hosted"){return Err("仅限云端测试".into())}
 set_input_option("english_completion".into(),Value::Bool(false))?;
 set_input_option("remember_app_language".into(),Value::Bool(false))?;
 run_deploy(false)?;
 Ok(())
}

// Installer-only additive migration: preserve local modifications and deletions.
// The old shared dictionary is snapshotted before uninstall, not guessed from
// the user's local file. Keep historical codes even after a default is retired.
fn merge_new_templates(local:&str,old:&str,new:&str,history:&mut std::collections::BTreeSet<String>)->Result<String,String>{
 let old_codes=phrase_rows(old).into_iter().map(|p|p.code).collect::<std::collections::BTreeSet<_>>();
 let local_codes=phrase_rows(local).into_iter().map(|p|p.code).collect::<std::collections::BTreeSet<_>>();
 history.extend(old_codes);
 let mut output=local.to_owned();
 let catalog:serde_json::Value=serde_json::from_str(include_str!("../../../presets/phrases.json")).unwrap_or_default();
 for row in phrase_rows(new){
   if history.contains(&row.code)||local_codes.contains(&row.code){continue}
   // Only accept bundled rows already present in the validated catalog.
   let Some(item)=catalog.as_array().and_then(|rows|rows.iter().find(|p|p["code"].as_str()==Some(row.code.as_str())&&p["rime_text"].as_str()==Some(row.rime_text.as_str()))) else{continue};
   let Some(weight)=row.weight.parse::<u32>().ok() else{continue};
   let group=item["group"].as_str().unwrap_or("内置");
   output=edit_dictionary(&output,"","",&row.code,&row.rime_text,weight,group,false)?;
 }
 history.extend(phrase_rows(new).into_iter().map(|p|p.code));
 Ok(output)
}
fn replace_with_backup(user:&Path,path:&Path,contents:&[u8])->Result<(),String>{
 check_regular(user,true)?;
 if path.exists(){
   check_regular(path,false)?;
   let original=fs::read(path).map_err(err)?;
   if original==contents{return Ok(())}
   crate::profile::preserve(user,path)?;
 }
 let mut tmp=tempfile::NamedTempFile::new_in(user).map_err(err)?;
 tmp.write_all(contents).map_err(err)?;tmp.as_file().sync_all().map_err(err)?;
 tmp.persist(path).map_err(err)?;Ok(())
}
pub fn migrate_templates(old_path:Option<&Path>)->Result<(),String>{
 let _lock=WRITE_LOCK.lock().map_err(err)?;
 let(root,user)=platform::paths()?;
 if !user.exists(){return Ok(())}
 check_regular(&user,true)?;
 let shared=root.join("data/custom_phrase.dict.yaml");check_regular(&shared,false)?;
 let new=fs::read_to_string(shared).map_err(err)?;
 let old=if let Some(p)=old_path{check_regular(p,false)?;fs::read_to_string(p).map_err(err)?}else{new.clone()};
 if old.len()>4*1024*1024||new.len()>4*1024*1024||!old.lines().any(|l|l.trim()=="...")||!new.lines().any(|l|l.trim()=="..."){return Err("内置模板迁移源无效".into())}
 crate::profile::migrate(&user)?;
 restore_builtin_spelling(&user)?;
 let hist=user.join("cree-template-index.json");
 let mut history:std::collections::BTreeSet<String>=if hist.exists(){check_regular(&hist,false)?;if fs::metadata(&hist).map_err(err)?.len()>1024*1024{return Err("模板历史过大".into())}serde_json::from_slice(&fs::read(&hist).map_err(err)?).map_err(err)?}else{Default::default()};
 let path=user.join("custom_phrase.dict.yaml");
 if path.exists(){
  let local=phrase_source(&root,&user)?;
  let output=merge_new_templates(&local,&old,&new,&mut history)?;
  if output!=local{replace_with_backup(&user,&path,output.as_bytes())?}
 }else{history.extend(phrase_rows(&new).into_iter().map(|p|p.code));}
 replace_with_backup(&user,&hist,&serde_json::to_vec(&history).map_err(err)?)?;
 // Keep all existing user YAML keys. V0.19 no longer retires Shift or ranking preferences.
 let _=fs::remove_file(user.join("cree-deploy-fingerprint-v011"));
 Ok(())
}
#[cfg(test)]
mod migration_tests{
 use super::*;
 #[test]fn preserves_edits_and_deletion(){
 let old="...\n旧\told\t100\n删\tgone\t100\n";
 let local="...\n用户\told\t90\n自定义\tcustom\t100\n";
 let new="...\n旧\told\t100\n删\tgone\t100\n"; 
 let mut hist=Default::default();let out=merge_new_templates(local,old,new,&mut hist).unwrap();
 assert_eq!(out,local);assert!(hist.contains("gone"));
 let new=format!("{new}{}\t{}\t100\n","↪","zzhookarrow");
 let out=merge_new_templates(local,old,&new,&mut hist).unwrap();
 assert!(out.contains("↪\tzzhookarrow\t100"));assert!(out.contains("用户\told\t90"));assert!(!out.contains("删\tgone"));
 // A deleted newly bundled code must never be reintroduced.
 let again=merge_new_templates(local,"...\n",&new,&mut hist).unwrap();assert!(!again.contains("zzhookarrow"));
 }
}

#[derive(Clone,Serialize,serde::Deserialize)]
pub struct CandidateTheme { mode:String,background:String,text:String,highlight:String,highlight_text:String,opacity:u32 }
impl Default for CandidateTheme{fn default()->Self{Self{mode:"system".into(),background:"#FFFFFF".into(),text:"#222222".into(),highlight:"#E4EDFC".into(),highlight_text:"#4277CD".into(),opacity:100}}}
fn valid_theme(t:&CandidateTheme)->Result<(),String>{
 if !["system","light","dark","custom"].contains(&t.mode.as_str())||!(30..=100).contains(&t.opacity){return Err("主题参数无效".into())}
 for color in [&t.background,&t.text,&t.highlight,&t.highlight_text]{if color.len()!=7||!color.starts_with('#')||!color.as_bytes()[1..].iter().all(u8::is_ascii_hexdigit){return Err("颜色须为 #RRGGBB".into())}}
 Ok(())
}
fn palette(t:&CandidateTheme)->Value{
 let color=|rgb:&str,alpha:u32|Value::String(format!("0x{:02X}{}",alpha,&rgb[1..]));
 let mut p=Mapping::new();
 for (k,v) in [("name",Value::String("Cree 自定义".into())),("color_format",Value::String("argb".into())),("back_color",color(&t.background,t.opacity*255/100)),("text_color",color(&t.text,255)),("candidate_text_color",color(&t.text,255)),("label_color",color(&t.text,255)),("comment_text_color",color(&t.text,255)),("hilited_candidate_back_color",color(&t.highlight,255)),("hilited_candidate_text_color",color(&t.highlight_text,255)),("hilited_label_color",color(&t.highlight_text,255)),("hilited_comment_text_color",color(&t.highlight_text,255)),("hilited_back_color",color(&t.highlight,255)),("hilited_text_color",color(&t.highlight_text,255)),("shadow_color",Value::String("0x22000000".into()))]{p.insert(Value::String(k.into()),v);}
 Value::Mapping(p)
}
#[tauri::command]
pub fn candidate_theme()->Result<CandidateTheme,String>{
 let(_,u)=platform::paths()?;let p=u.join("cree.custom.yaml");
 let t=match patch_value(&p,"cree_theme_preferences")?{Some(v)=>serde_yaml::from_value(v).map_err(err)?,None=>CandidateTheme::default()};valid_theme(&t)?;Ok(t)
}
#[tauri::command]
pub fn set_candidate_theme(theme:CandidateTheme)->Result<(),String>{
 valid_theme(&theme)?;let(_,u)=platform::paths()?;
 let (light,dark)=match theme.mode.as_str(){"light"=>("cree_light","cree_light"),"dark"=>("cree_dark","cree_dark"),"custom"=>("cree_custom","cree_custom"),_=>("cree_light","cree_dark")};
 safe_patch_many(&u,"cree.custom.yaml",vec![("cree_theme_preferences".into(),serde_yaml::to_value(&theme).map_err(err)?),("preset_color_schemes/cree_custom".into(),palette(&theme)),("style/color_scheme".into(),Value::String(light.into())),("style/color_scheme_dark".into(),Value::String(dark.into()))])
}
#[tauri::command]
pub async fn export_candidate_theme(theme:CandidateTheme)->Result<bool,String>{
 valid_theme(&theme)?;
 #[cfg(windows)] {let Some(f)=rfd::AsyncFileDialog::new().set_file_name("cree-theme.json").add_filter("Cree 主题",&["json"]).save_file().await else{return Ok(false)};let bytes=serde_json::to_vec_pretty(&theme).map_err(err)?;fs::write(f.path(),bytes).map_err(err)?;Ok(true)}
 #[cfg(not(windows))] {Ok(false)}
}
#[tauri::command]
pub async fn import_candidate_theme()->Result<Option<CandidateTheme>,String>{
 #[cfg(windows)] {let Some(f)=rfd::AsyncFileDialog::new().add_filter("Cree 主题",&["json"]).pick_file().await else{return Ok(None)};if fs::metadata(f.path()).map_err(err)?.len()>16384{return Err("主题文件过大".into())}let t:CandidateTheme=serde_json::from_slice(&fs::read(f.path()).map_err(err)?).map_err(err)?;valid_theme(&t)?;Ok(Some(t))}
 #[cfg(not(windows))] {Ok(None)}
}
#[cfg(test)] mod theme_tests{use super::*;#[test]fn validates_palette(){let mut t=CandidateTheme::default();assert!(valid_theme(&t).is_ok());t.opacity=30;assert_eq!(palette(&t)["back_color"].as_str(),Some("0x4CFFFFFF"));t.background="bad".into();assert!(valid_theme(&t).is_err());}}

const PANEL_KEYS:[&str;4]=["Control+grave","Control+Shift+F9","Control+Shift+F10","Control+Shift+F11"];
#[tauri::command]
pub fn panel_hotkey()->Result<String,String>{
 let(_,u)=platform::paths()?;let p=u.join("default.custom.yaml");
 let current=patch_value(&p,"switcher/hotkeys")?;
 Ok(current.as_ref().and_then(Value::as_sequence).and_then(|v|v.first()).and_then(Value::as_str).unwrap_or("Control+grave").to_owned())
}
#[tauri::command]
pub fn set_panel_hotkey(key:String)->Result<(),String>{write_shortcuts(key,false)}
#[tauri::command]
pub fn reset_shortcuts()->Result<(),String>{write_shortcuts("Control+grave".into(),true)}
fn write_shortcuts(key:String,reset:bool)->Result<(),String>{
 if !PANEL_KEYS.contains(&key.as_str()){return Err("快捷键不在安全预设内，可能与输入、系统或应用按键冲突".into())}
 let(_,u)=platform::paths()?;
 // Preserve other custom bindings; reject a duplicate within known custom key-binder lists.
 for file in ["default.custom.yaml","wanxiang.custom.yaml","wanxiang_english.custom.yaml"]{
   if let Some(bindings)=patch_value(&u.join(file),"key_binder/bindings")?{
     if let Some(rows)=bindings.as_sequence(){if rows.iter().any(|v|v.get("accept").and_then(Value::as_str)==Some(key.as_str())){return Err("与已有自定义键绑定冲突".into())}}
   }
 }
 let p=u.join("default.custom.yaml");let mut values=patch_value(&p,"switcher/hotkeys")?.and_then(|v|v.as_sequence().cloned()).unwrap_or_default();
 if values.iter().skip(1).any(|v|v.as_str()==Some(key.as_str())){return Err("快捷键重复".into())}
 if values.is_empty(){values.push(Value::String(key))}else{values[0]=Value::String(key)}
 let mut updates=vec![("switcher/hotkeys".into(),Value::Sequence(values))];
 if reset{
   for (side,mode) in [("Shift_L","commit_code"),("Shift_R","temporary")]{
     updates.push((format!("cree_shift/{side}"),Value::String(mode.into())));
     updates.push((format!("ascii_composer/switch_key/{side}"),Value::String(native_shift(mode).into())));
   }
 }
 safe_patch_many(&u,"default.custom.yaml",updates)
}

#[cfg(test)]
mod shift_tests {use super::*;#[test]fn validates_shift_modes(){for v in ["toggle","temporary","commit_code","commit_text","clear","noop"]{assert!(valid_shift(v));}assert!(!valid_shift("unknown"));assert_eq!(native_shift("temporary"),"noop");assert_eq!(native_shift("toggle"),"noop");assert_eq!(native_shift("commit_text"),"commit_text");}}


// Explicit, read-only deployment report for debugging the fixed ranking sample.
// No input history, dictionary contents, or user names are written to the report.
pub fn ranking_diagnostic()->Result<String,String>{
    use sha2::{Digest,Sha256};
    let(root,user)=platform::paths()?;
    let deployed=user.join("build/wanxiang.schema.yaml");
    let schema=yaml(&deployed)?;
    let filters=schema["engine"]["filters"].as_sequence().ok_or("已部署方案没有过滤器")?;
    let names:Vec<&str>=filters.iter().filter_map(Value::as_str).collect();
    let mut rows=vec![format!("deployed_revision={}",schema["cree_rank"]["revision"].as_str().unwrap_or("missing")),format!("filters={}",names.join(","))];
    for name in ["rank.lua","rank_v020.lua","english_common.lua"]{
        let shared=root.join("data/lua/cree").join(name);
        let local=user.join("lua/cree").join(name);
        let hash=|p:&Path|->Result<String,String>{
            check_regular(p,false)?;
            if fs::metadata(p).map_err(err)?.len()>8*1024*1024{return Err("Lua 文件超过诊断限制".into())}
            Ok(format!("{:x}",Sha256::digest(fs::read(p).map_err(err)?)))
        };
        rows.push(format!("shared_{name}={}",hash(&shared).unwrap_or_else(|_|"missing_or_invalid".into())));
        rows.push(format!("user_override_{name}={}",if fs::symlink_metadata(&local).is_ok(){hash(&local).unwrap_or_else(|_|"invalid".into())}else{"absent".into()}));
    }
    rows.push(format!("user_full_schema_override={}",user.join("wanxiang.schema.yaml").exists()));
    rows.push(format!("model_context_prediction={}",schema["translator"]["contextual_suggestions"].as_bool().unwrap_or(false)));
    Ok(rows.join("\n"))
}


pub fn ci_redeploy_model()->Result<(),String>{
    if std::env::var("GITHUB_ACTIONS").ok().as_deref()!=Some("true") || std::env::var("RUNNER_ENVIRONMENT").ok().as_deref()!=Some("github-hosted") || std::env::var("RUNNER_OS").ok().as_deref()!=Some("Windows"){return Err("仅限云端测试".into())}
    let(_,user)=platform::paths()?;
    if !user.join("wanxiang-lts-zh-hans.gram").is_file(){return Err("模型不存在".into())}
    // This CI-only profile has an explicit horizontal preference from the
    // upgrade fixture. Exercise every branch, not a fast deployment on
    // unchanged input (which V0.24 deliberately skips).
    let custom=user.join("cree.custom.yaml");
    let original=patch_value(&custom,"style/horizontal")?.and_then(|v|v.as_bool())
        .ok_or("模型升级测试缺少显式横排配置")?;
    let original_doc=yaml(&custom)?;
    let report=run_deploy(true)?;
    if !report.starts_with("完整部署完成"){return Err(format!("模型开启时完整部署未命中：{report}"))}
    let report=run_deploy(false)?;
    if report!="配置未变化，无需部署"{return Err(format!("模型开启时无变化应用未跳过：{report}"))}
    set_horizontal(!original)?;
    let changed=(||->Result<(),String>{
        let report=run_deploy(false)?;
        if !report.starts_with("配置已更新"){return Err(format!("模型开启时实际变更后的快速部署未命中：{report}"))}
        verify_deployed(&user)?;
        if yaml(&user.join("build/cree.yaml"))?["style"]["horizontal"].as_bool()!=Some(!original)
            && yaml(&user.join("build/cree.yaml"))?["style"]["horizontal"].as_str()!=Some(if !original{"true"}else{"false"}){
            return Err("模型开启时实际横排配置未更新".into())
        }
        let report=run_deploy(false)?;
        if report!="配置未变化，无需部署"{return Err(format!("模型开启时快速部署后无变化应用未跳过：{report}"))}
        Ok(())
    })();
    // Always restore the original fixture preference, including failed probes.
    set_horizontal(original)?;
    let report=run_deploy(false)?;
    changed?;
    if !report.starts_with("配置已更新"){return Err(format!("模型开启时恢复配置未使用快速部署：{report}"))}
    if yaml(&custom)?!=original_doc{return Err("模型升级测试修改了其他外观配置".into())}
    verify_deployed(&user)?;
    let report=run_deploy(false)?;
    if report!="配置未变化，无需部署"{return Err(format!("模型开启时恢复配置后未跳过部署：{report}"))}
    Ok(())
}


// Independent, reversible display preferences in the existing safe YAML patch.
// Only this one patch key is replaced; dictionaries and learning DBs are untouched.
#[derive(Debug,Clone,PartialEq,Eq,serde::Serialize,serde::Deserialize)]
pub struct CandidateRule {code:String,text:String,action:String}
fn validate_candidate_rules(rows:&[CandidateRule])->Result<Vec<String>,String>{
    use std::collections::BTreeSet;
    if rows.len()>256{return Err("最多保存 256 条候选规则".into())}
    let mut keys=BTreeSet::new();
    let mut result=Vec::new();
    for r in rows{
        if r.code.is_empty()||r.code.len()>64||!r.code.bytes().all(|b|b.is_ascii_lowercase()){
            return Err("编码必须是 1–64 位小写英文字母".into())
        }
        if r.text.is_empty()||r.text.len()>512||r.text.trim()!=r.text||r.text.chars().any(char::is_control){
            return Err("候选不能为空、包含控制字符或首尾空格".into())
        }
        if !matches!(r.action.as_str(),"top"|"up"|"down"|"hide"){return Err("不支持的调频操作".into())}
        if !keys.insert((r.code.as_str(),r.text.as_str())){return Err("同一编码和候选不能设置重复规则".into())}
        result.push(format!("{}\t{}\t{}",r.code,r.text,r.action));
    }
    Ok(result)
}
fn decode_candidate_rules(value:Value)->Result<Vec<CandidateRule>,String>{
    let seq=value.as_sequence().ok_or("候选规则不是列表")?;
    if seq.len()>256{return Err("候选规则过多".into())}
    let mut rows=Vec::new();
    for v in seq{
        let raw=v.as_str().ok_or("候选规则不是字符串")?;
        let parts:Vec<&str>=raw.split('\t').collect();
        if parts.len()!=3{return Err("候选规则格式无效".into())}
        rows.push(CandidateRule{code:parts[0].into(),text:parts[1].into(),action:parts[2].into()});
    }
    validate_candidate_rules(&rows)?;
    Ok(rows)
}
// The V0.35 config remains readable. Explicit overrides live beside the
// other user data and are serialized by the service, including right-clicks.
fn merge_rules(base: Vec<CandidateRule>, overlay:&str) -> Result<Vec<CandidateRule>,String> {
    let mut rules=BTreeMap::new();
    for row in base {
        if row.code=="mor" && row.text=="mor" && row.action=="hide" { continue }
        rules.insert((row.code.clone(),row.text.clone()),row);
    }
    if !overlay.is_empty() && !overlay.ends_with('\n'){return Err("候选规则文件不完整".into())}
    for (i,line) in overlay.lines().enumerate() {
        if i>=4096{return Err("候选规则数量超出限制".into())}
        let parts:Vec<_>=line.split('\t').collect();
        if parts.len()!=3{return Err("候选规则格式不正确".into())}
        let key=(parts[0].to_string(),parts[1].to_string());
        let mut row=CandidateRule{code:key.0.clone(),text:key.1.clone(),action:parts[2].to_string()};
        if parts[2]=="reset" {row.action="hide".into()}
        validate_candidate_rules(std::slice::from_ref(&row))?;
        if parts[2]=="reset" {rules.remove(&key);}
        else {rules.insert(key,row);}
    }
    Ok(rules.into_values().collect())
}
#[tauri::command]
pub fn read_candidate_rules()->Result<Vec<CandidateRule>,String>{
    let (_,user)=platform::paths()?;
    let base=match patch_value(&user.join("wanxiang.custom.yaml"),"cree_candidate_rules")? {
        Some(v)=>decode_candidate_rules(v)?,
        None=>Vec::new()
    };
    let f=user.join("cree-candidates-v036.tsv");
    let content=if f.exists() {
        check_regular(&f,false)?;
        if fs::metadata(&f).map_err(err)?.len()>1024*1024 {return Err("候选规则文件过大".into())}
        fs::read_to_string(&f).map_err(err)?
    } else { String::new() };
    merge_rules(base,&content)
}
#[cfg(windows)]
fn send_candidate_edit(line:&str) -> Result<(),String> {
    #[link(name="advapi32")]
    extern "system" { fn GetUserNameW(name:*mut u16,size:*mut u32)->i32; }
    #[link(name="kernel32")]
    extern "system" {
        fn CallNamedPipeW(name:*const u16,request:*mut u8,bytes:u32,
            reply:*mut u32,max:u32,read:*mut u32,timeout:u32)->i32;
    }
    let mut name=[0u16;257];
    let mut length=name.len() as u32;
    if unsafe {GetUserNameW(name.as_mut_ptr(),&mut length)}==0 || length<2 || length as usize>name.len() {
        return Err("无法识别当前 Windows 用户".into())
    }
    let user=String::from_utf16(&name[..length as usize-1]).map_err(err)?;
    let pipe:Vec<u16>=format!(r"\\.\pipe\{}\CreeIMENamedPipe",user).encode_utf16().chain([0]).collect();
    let mut request=vec![0u8;12];
    request[..4].copy_from_slice(&(0x8000u32+20).to_le_bytes());
    for ch in line.encode_utf16().chain([0]) {request.extend_from_slice(&ch.to_le_bytes())}
    let mut result=0u32;
    let mut count=0u32;
    let ok=unsafe{CallNamedPipeW(pipe.as_ptr(),request.as_mut_ptr(),request.len() as u32,
                                &mut result,4,&mut count,2000)};
    if ok==0 || count!=4 {return Err("无法连接当前输入服务，请确认已启动新版服务后重试".into())}
    if result!=1 {return Err("未保存候选规则，请检查文件权限或规则冲突后重试".into())}
    Ok(())
}
#[tauri::command]
pub async fn edit_candidate_rule(row:CandidateRule)->Result<(),String>{
    let mut check=row.clone();
    if row.action=="reset" {check.action="hide".into()}
    validate_candidate_rules(&[check])?;
    #[cfg(windows)] {
        let line=format!("{}\t{}\t{}",row.code,row.text,row.action);
        tauri::async_runtime::spawn_blocking(move|| send_candidate_edit(&line)).await.map_err(err)?
    }
    #[cfg(not(windows))] {Err("仅支持 Windows".into())}
}

#[cfg(windows)]
pub fn ci_manage_rules()->Result<(),String>{
    if read_candidate_rules()?.iter().any(|r|r.code=="mor" && r.text=="mor") {
        return Err("built-in rule leaked".into())
    }
    for action in ["top","down","hide","reset"]{
        send_candidate_edit(&format!("tijiao\t体教\t{action}"))?;
        let rows=read_candidate_rules()?;
        let got=rows.iter().find(|r|r.code=="tijiao" && r.text=="体教").map(|r|r.action.as_str());
        if got!=if action=="reset"{None}else{Some(action)}{return Err("rule readback".into())}
    }
    Ok(())
}

#[cfg(test)]
mod rule_overlay_tests{
    use super::*;
    #[test]
    fn inherits_and_recovers(){
        let legacy=decode_candidate_rules(serde_yaml::to_value(vec!["mor\tmor\thide","nihao\t你好\ttop"]).unwrap()).unwrap();
        assert_eq!(merge_rules(legacy.clone(),"").unwrap().len(),1);
        let result=merge_rules(legacy,"nihao\t你好\treset\ntijiao\t替吉奥\thide\n").unwrap();
        assert_eq!(result.len(),1);
        assert_eq!(result[0].text,"替吉奥");
        for bad in ["nihao\t你好\ttop","a\tb\tunknown\n","a\tb\tc\thide\n"] {
            assert!(merge_rules(vec![],bad).is_err());
        }
    }
}
#[cfg(test)]
mod candidate_rule_tests{
    use super::*;
    fn row(code:&str,text:&str,action:&str)->CandidateRule{
        CandidateRule{code:code.into(),text:text.into(),action:action.into()}
    }
    #[test] fn roundtrip_and_empty(){
        let rows=vec![row("mor","mor","hide"),row("hub","湖北","top")];
        let encoded=validate_candidate_rules(&rows).unwrap();
        assert_eq!(decode_candidate_rules(Value::Sequence(encoded.into_iter().map(Value::String).collect())).unwrap(),rows);
        assert!(decode_candidate_rules(Value::Sequence(vec![])).unwrap().is_empty());
    }
    #[test] fn rejects_invalid_or_duplicate(){
        for r in [row("MOR","mor","hide"),row("mor","mor\t","hide"),row("mor","mor","delete"),row("mor"," mor","hide")]{
            assert!(validate_candidate_rules(&[r]).is_err());
        }
        assert!(validate_candidate_rules(&[row("mor","mor","hide"),row("mor","mor","top")]).is_err());
    }
    #[test] fn preserves_unrelated_patch(){
        let dir=tempfile::tempdir().unwrap();
        let file=dir.path().join("wanxiang.custom.yaml");
        fs::write(&file,"patch:\n  other: true\n").unwrap();
        safe_patch(dir.path(),"wanxiang.custom.yaml","cree_candidate_rules",Value::Sequence(vec![Value::String("mor\tmor\thide".into())])).unwrap();
        assert_eq!(yaml(&file).unwrap()["patch"]["other"].as_bool(),Some(true));
        assert_eq!(decode_candidate_rules(patch_value(&file,"cree_candidate_rules").unwrap().unwrap()).unwrap().len(),1);
    }
}


fn correction_patch(mode:&str)->Value{
    let mut mapping=Mapping::new();
    mapping.insert(Value::String("__patch".into()),
        Value::Sequence(vec![Value::String(format!("cree_pinyin_algebra:/{mode}"))]));
    Value::Mapping(mapping)
}
// Only swap the exact built-in profiles. A hand-edited speller, double
// pinyin or an explicit native correction setting belongs to the user.
fn uv_profile(patch: &Value) -> Option<&'static str> {
    let keys = patch.as_mapping()?;
    if keys.keys().filter_map(Value::as_str).any(|k| {
        k == "speller" || k.starts_with("speller/algebra/") ||
        k == "translator/enable_correction"
    }) {
        return None;
    }
    let Some(value) = patch.get("speller/algebra") else { return Some("basic") };
    ["basic", "enhanced", "basic_strict", "enhanced_strict"]
        .into_iter().find(|mode| value == &correction_patch(mode))
}

fn uv_status(path: &Path) -> Result<Option<bool>, String> {
    if !path.exists() { return Ok(Some(true)); }
    let doc = yaml(path)?;
    let Some(patch) = doc.get("patch") else { return Ok(Some(true)) };
    Ok(uv_profile(patch).map(|profile| !profile.ends_with("_strict")))
}

fn set_uv(user: &Path, enable: bool) -> Result<(), String> {
    let path = user.join("wanxiang.custom.yaml");
    let source = if path.exists() { yaml(&path)? } else { Value::Null };
    let mode = match source.get("patch") {
        None => "basic",
        Some(p) => uv_profile(p).ok_or("已使用自定义拼音规则，无法直接切换 U/V 兼容")?,
    };
    let base = mode.trim_end_matches("_strict");
    let next = if enable { base.to_owned() } else { format!("{base}_strict") };
    if mode == next { return Ok(()); }
    safe_patch(user, "wanxiang.custom.yaml", "speller/algebra", correction_patch(&next))
}

fn correction_mode(value:Option<Value>)->String{
    match value{
        None=>"basic".into(),
        Some(v)=>["off","basic","enhanced"].iter().find(|&&mode|v==correction_patch(mode))
            .map(|mode|(*mode).to_owned()).unwrap_or_else(||"custom".into()),
    }
}
// Only retire the old switch's exact "off" patch. Leave hand-written
// spelling rules, explicit native correction and enhanced profiles intact.
// Caller owns WRITE_LOCK. Preserve comments, BOM, newlines and unrelated keys.
fn restore_builtin_spelling(user:&Path)->Result<(),String>{
    let file=user.join("wanxiang.custom.yaml");
    if !file.try_exists().map_err(err)?{return Ok(())}
    check_regular(&file,false)?;
    let original=fs::read_to_string(&file).map_err(err)?;
    let old="cree_pinyin_algebra:/off";
    if !original.contains(old){return Ok(())}
    let mut expected:Value=serde_yaml::from_str(original.trim_start_matches('\u{feff}')).map_err(err)?;
    let patch=&expected["patch"];
    if patch.get("translator/enable_correction").is_some() ||
        correction_mode(patch.get("speller/algebra").cloned())!="off" {return Ok(())}
    expected["patch"]["speller/algebra"]=correction_patch("basic");
    if original.matches(old).count()!=1 {return Ok(())}
    let updated=original.replacen(old,"cree_pinyin_algebra:/basic",1);
    let check:Value=serde_yaml::from_str(updated.trim_start_matches('\u{feff}')).map_err(err)?;
    if check!=expected{return Ok(())}
    replace_with_backup(user,&file,updated.as_bytes())
}
#[cfg(test)]
mod correction_mode_tests{
    use super::*;
    #[test] fn retire_only_old_off_switch(){
        let temp=tempfile::tempdir().unwrap();
        let user=temp.path();
        let path=user.join("wanxiang.custom.yaml");
        let source="\u{feff}patch:\r\n  # preserve\r\n  speller/algebra:\r\n    __patch:\r\n      - cree_pinyin_algebra:/off\r\n  other: true\r\n";
        fs::write(&path,source).unwrap();
        restore_builtin_spelling(user).unwrap();
        restore_builtin_spelling(user).unwrap();
        assert_eq!(fs::read_to_string(&path).unwrap(),source.replace(":/off",":/basic"));
        assert_eq!(fs::read_to_string(user.join(".cree-recovery/wanxiang.custom.yaml")).unwrap(),source);
        for untouched in [source.replace(":/off",":/enhanced"),format!("{source}  translator/enable_correction: true\r\n"),
                        source.replace("__patch:","__append:")]{
            fs::write(&path,&untouched).unwrap();
            restore_builtin_spelling(user).unwrap();
            assert_eq!(fs::read_to_string(&path).unwrap(),untouched);
        }
    }
    #[test]
    fn uv_preserves_profile_and_custom_algebra() {
        let temp=tempfile::tempdir().unwrap();
        let user=temp.path();
        let file=user.join("wanxiang.custom.yaml");
        assert_eq!(uv_status(&file).unwrap(),Some(true));
        for mode in ["basic","enhanced"] {
            fs::write(&file,format!("patch:\n  other: true\n  speller/algebra:\n    __patch:\n      - cree_pinyin_algebra:/{mode}\n")).unwrap();
            set_uv(user,false).unwrap();
            assert_eq!(uv_status(&file).unwrap(),Some(false));
            assert_eq!(yaml(&file).unwrap()["patch"]["speller/algebra"],correction_patch(&format!("{mode}_strict")));
            set_uv(user,true).unwrap();
            let result=yaml(&file).unwrap();
            assert_eq!(result["patch"]["speller/algebra"],correction_patch(mode));
            assert_eq!(result["patch"]["other"].as_bool(),Some(true));
        }
        for custom in ["speller/algebra: [custom]", "speller/algebra/+: [custom]", "speller: {algebra: [custom]}", "translator/enable_correction: true"] {
            let source=format!("patch:\n  {custom}\n");
            fs::write(&file,&source).unwrap();
            assert!(set_uv(user,false).is_err());
            assert_eq!(uv_status(&file).unwrap(),None);
            assert_eq!(fs::read_to_string(&file).unwrap(),source);
        }
    }
    #[test] fn profiles_roundtrip(){
        assert_eq!(correction_mode(None),"basic");
        for mode in ["off","basic","enhanced"]{
            assert_eq!(correction_mode(Some(correction_patch(mode))),mode);
        }
        assert_eq!(correction_mode(Some(Value::Sequence(vec![]))),"custom");
    }
}

fn decode_candidate_preview(raw:&str)->Result<Vec<String>,String>{
    let mut lines=raw.lines();
    if lines.next()!=Some("creeq1"){return Err("候选查询响应无效".into())}
    let mut words=Vec::new();
    for line in lines{
        if line.len()==0||line.len()>1024||line.len()%2!=0||words.len()>=48{return Err("候选查询响应越界".into())}
        let mut bytes=Vec::with_capacity(line.len()/2);
        for pair in line.as_bytes().chunks_exact(2){
            let digit=|b:u8|match b{b'0'..=b'9'=>Some(b-b'0'),b'a'..=b'f'=>Some(b-b'a'+10),_=>None};
            bytes.push(digit(pair[0]).ok_or("候选编码错误")?*16+digit(pair[1]).ok_or("候选编码错误")?);
        }
        words.push(String::from_utf8(bytes).map_err(err)?);
    }
    Ok(words)
}
#[tauri::command]
pub async fn query_candidates(code:String)->Result<Vec<String>,String>{
    if code.is_empty()||code.len()>64||!code.bytes().all(|b|b.is_ascii_lowercase()){return Err("请输入小写全拼编码".into())}
    tauri::async_runtime::spawn_blocking(move||{
        let(root,_)=platform::paths()?;
        let dir=tempfile::tempdir().map_err(err)?;
        let file=dir.path().join("candidates.txt");
        let mut child=Command::new(root.join("CreeIMEServer.exe")).arg("/query-candidates").arg(&code).arg(&file).spawn().map_err(err)?;
        let deadline=std::time::Instant::now()+std::time::Duration::from_secs(8);
        loop{
            if let Some(status)=child.try_wait().map_err(err)?{
                if !status.success(){return Err("无法查询候选，请确认输入服务已启动并已应用配置".into())}
                break
            }
            if std::time::Instant::now()>=deadline{let _=child.kill();let _=child.wait();return Err("候选查询超时".into())}
            std::thread::sleep(std::time::Duration::from_millis(30));
        }
        let raw=fs::read_to_string(file).map_err(err)?;
        if raw.len()>12000{return Err("候选响应过长".into())}
        decode_candidate_preview(&raw)
    }).await.map_err(err)?
}
#[cfg(test)]
mod candidate_preview_tests{
    use super::*;
    #[test]fn decode(){
        assert_eq!(decode_candidate_preview("creeq1\ne9bb98e8aea4\n6d6f72\n").unwrap(),vec!["默认".to_string(),"mor".to_string()]);
        assert!(decode_candidate_preview("creeq1\nzz\n").is_err());
        assert!(decode_candidate_preview("creeq1\nf\n").is_err());
        assert!(decode_candidate_preview("creeq1\nff\n").is_err());
        assert!(decode_candidate_preview("wrong\n").is_err());
    }
}


// Diagnostic summary: no actual text, user dictionary rows, account name, full
// paths, process identifiers or raw logs are emitted.
#[cfg(windows)]
fn monitor_summary()->Vec<String>{
    #[repr(C)] struct Rect{left:i32,top:i32,right:i32,bottom:i32}
    #[link(name="user32")]
    extern "system"{
        fn EnumDisplayMonitors(dc:isize,clip:*const Rect,callback:unsafe extern "system" fn(isize,isize,*mut Rect,isize)->i32,data:isize)->i32;
        fn SetThreadDpiAwarenessContext(context:isize)->isize;
    }
    #[link(name="shcore")]
    extern "system"{fn GetDpiForMonitor(monitor:isize,kind:i32,x:*mut u32,y:*mut u32)->i32;}
    unsafe extern "system" fn collect(m:isize,_dc:isize,rect:*mut Rect,data:isize)->i32{
        if rect.is_null(){return 1}
        let rows=&mut *(data as *mut Vec<String>);
        if rows.len()>=32{return 0}
        let r=&*rect;let(mut x,mut y)=(0u32,0u32);
        let ok=GetDpiForMonitor(m,0,&mut x,&mut y)>=0;
        rows.push(format!("display_{}={}x{}, reported_dpi={}",rows.len()+1,r.right-r.left,r.bottom-r.top,if ok{format!("{x}x{y}")}else{"unavailable".into()}));
        1
    }
    let mut rows=Vec::new();
    unsafe{
        let old=SetThreadDpiAwarenessContext(-4);
        EnumDisplayMonitors(0,std::ptr::null(),collect,&mut rows as *mut Vec<String> as isize);
        if old!=0{SetThreadDpiAwarenessContext(old);}
    }
    rows
}
#[cfg(not(windows))]
fn monitor_summary()->Vec<String>{vec![]}
pub fn health_report()->Result<String,String>{
    use sha2::{Digest,Sha256};
    let(root,user)=platform::paths()?;
    let mut lines=vec![format!("Cree IME {} diagnostic",env!("CARGO_PKG_VERSION"))];
    lines.push(format!("compiled_config_verified={}",verify_deployed(&user).is_ok()));
    for name in ["build/cree.yaml","build/default.yaml","build/wanxiang.schema.yaml","build/wanxiang_english.schema.yaml"]{
        lines.push(format!("{}={}",name,check_regular(&user.join(name),false).is_ok()));
    }
    let manifest:serde_json::Value=serde_json::from_str(&fs::read_to_string(root.join("data/cree-manifest.json")).map_err(err)?).map_err(err)?;
    for name in ["dicts/jichu.dict.yaml","lua/cree/adaptive_v024.lua","lua/cree/chinese_mixed_v024.lua","lua/cree/rank_v020.lua"]{
        let f=root.join("data").join(name);
        let valid=(||->Result<bool,String>{
            check_regular(&f,false)?;
            if fs::metadata(&f).map_err(err)?.len()>64*1024*1024{return Ok(false)}
            let actual=format!("{:x}",Sha256::digest(fs::read(&f).map_err(err)?));
            Ok(manifest["files"][name].as_str()==Some(actual.as_str()))
        })().unwrap_or(false);
        lines.push(format!("manifest_{name}={valid}"));
    }
    #[cfg(windows)]{
        use winreg::{RegKey,enums::*};
        let hklm=RegKey::predef(HKEY_LOCAL_MACHINE);
        let clsid=r"SOFTWARE\Classes\CLSID\{E2390AC5-899F-4F8C-9D15-B3F780B6A127}\InprocServer32";
        for (name,view) in [("tsf_com32",KEY_WOW64_32KEY),("tsf_com64",KEY_WOW64_64KEY)]{
            let registered=hklm.open_subkey_with_flags(clsid,KEY_READ|view).ok()
              .and_then(|k|k.get_value::<String,_>("").ok())
              .and_then(|p|PathBuf::from(p).file_name().map(|n|n.to_string_lossy().eq_ignore_ascii_case("creeime.dll"))).unwrap_or(false);
            lines.push(format!("{name}={registered}"));
        }
        let profile=r"SOFTWARE\Microsoft\CTF\TIP\{E2390AC5-899F-4F8C-9D15-B3F780B6A127}\LanguageProfile\0x00000804\{A9F405E1-6325-4B2D-87AF-BA2981D4E730}";
        lines.push(format!("tsf_profile={}",hklm.open_subkey_with_flags(profile,KEY_READ|KEY_WOW64_64KEY).is_ok()));
        let exe=root.join("CreeIMEServer.exe");
        let system=sysinfo::System::new_all();
        let running=system.processes().values().filter(|p|p.exe().map(|x|x.to_string_lossy().eq_ignore_ascii_case(&exe.to_string_lossy())).unwrap_or(false)).count();
        lines.push(format!("server_process_count={running}"));
        lines.push("server_process_count_is_not_ipc_readiness=true".into());
    }
    lines.extend(monitor_summary());
    lines.push("privacy=no input text, history, user names, absolute paths or raw logs".into());
    Ok(lines.join("\n"))
}
#[tauri::command]
pub async fn reset_learning()->Result<(),String>{
    tauri::async_runtime::spawn_blocking(||{
        let _lock=WRITE_LOCK.lock().map_err(err)?;
        let(root,_)=platform::paths()?;
        let mut child=Command::new(root.join("CreeIMEServer.exe")).arg("/reset-learning").spawn().map_err(err)?;
        let deadline=std::time::Instant::now()+std::time::Duration::from_secs(120);
        loop{
            if let Some(status)=child.try_wait().map_err(err)?{
                return if status.success(){Ok(())}else{Err("重置未完成：请确认服务已启动、所有输入均已上屏且无部署任务。若已生成备份，请勿删除。".into())}
            }
            if std::time::Instant::now()>=deadline{
                let _=child.kill();let _=child.wait();
                return Err("请求超时，服务可能仍在处理。请先检查用户目录备份，不要立即重试。".into())
            }
            std::thread::sleep(std::time::Duration::from_millis(50));
        }
    }).await.map_err(err)?
}
