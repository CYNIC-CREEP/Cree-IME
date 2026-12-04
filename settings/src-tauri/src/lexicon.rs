//! Local fixed vocabulary and optional upstream grammar model. No keystroke collection.
use serde::{Serialize,Deserialize};
use sha2::{Digest,Sha256};
use std::{collections::{BTreeMap,BTreeSet},fs,io::{BufRead,BufReader,Read,Write},path::{Path,PathBuf},process::Command};
use crate::{platform,settings::{safe_patch,WRITE_LOCK}};
const HEADER:&str="---\nname: cree_personal\nversion: \"1\"\nsort: by_weight\n...\n";
const PERSONAL:&str="cree_personal.dict.yaml";
const MODEL:&str="wanxiang-lts-zh-hans.gram";
const MODEL_SIZE:u64=382250028;
const MODEL_SHA:&str="f01ab9c6343840d5e0a65f1397e1150e6d82a4c4521070a5264dfd7d59fe6aa7";
const MODEL_URL:&str="https://github.com/amzxyz/rime-wanxiang-data/releases/download/LTS/wanxiang-lts-zh-hans.gram";
const MAX:usize=4*1024*1024;
fn err(e:impl std::fmt::Display)->String{e.to_string()}
fn plain(p:&Path,dir:bool)->Result<(),String>{
 let m=fs::symlink_metadata(p).map_err(err)?;
 if m.file_type().is_symlink() || (dir&&!m.is_dir()) || (!dir&&!m.is_file()){return Err("不是普通文件或目录".into())}
 #[cfg(windows)] {use std::os::windows::fs::MetadataExt;if m.file_attributes()&0x400!=0{return Err("不支持重解析点".into())}}
 Ok(())
}
fn bounded(p:&Path)->Result<String,String>{
 plain(p,false)?;
 if fs::metadata(p).map_err(err)?.len()>MAX as u64{return Err("词库文件最大 4 MiB".into())}
 let mut s=String::new();fs::File::open(p).map_err(err)?.take((MAX+1) as u64).read_to_string(&mut s).map_err(err)?;
 if s.len()>MAX{return Err("词库文件过大".into())}Ok(s)
}
#[derive(Serialize,Deserialize,Clone,Debug,PartialEq,Eq)]
pub struct Word{word:String,code:String,weight:u32}
fn syllables(root:&Path)->Result<BTreeSet<String>,String>{
 let mut set=BTreeSet::new();
 for l in BufReader::new(fs::File::open(root.join("data/dicts/zi.dict.yaml")).map_err(err)?).lines(){
   let l=l.map_err(err)?;if l.starts_with('#'){continue}
   if let Some(code)=l.split('\t').nth(1){set.extend(code.split_whitespace().map(str::to_owned));}
 }Ok(set)
}
fn parse(text:&str,valid:&BTreeSet<String>)->Result<(Vec<Word>,usize),String>{
 if text.len()>MAX{return Err("词库最大 4 MiB".into())}
 let mut map=BTreeMap::new();let mut duplicates=0;
 for (i,l) in text.trim_start_matches('\u{feff}').lines().enumerate(){
   let l=l.trim_end_matches('\r');if l.trim().is_empty()||l.starts_with('#'){continue}
   let fields:Vec<_>=l.split('\t').collect();
   if !(2..=3).contains(&fields.len()){return Err(format!("第 {} 行：使用汉字<TAB>带声调拼音<TAB>权重",i+1))}
   let word=fields[0].trim();let code=fields[1].split_whitespace().collect::<Vec<_>>();
   let weight=if fields.len()==3{fields[2].parse::<u32>().map_err(|_|format!("第 {} 行权重无效",i+1))?}else{100};
   if word.is_empty()||word.chars().count()>32||!word.chars().all(|c|matches!(c as u32,0x3400..=0x4dbf|0x4e00..=0x9fff|0x20000..=0x2fa1f))||
      code.len()!=word.chars().count()||!code.iter().all(|x|valid.contains(*x))||!(1..=100000).contains(&weight){
      return Err(format!("第 {} 行：汉字、音节数、带调拼音或权重无效",i+1))
   }
   let code=code.join(" ");let key=(word.to_owned(),code.clone());
   if map.contains_key(&key){duplicates+=1;continue}
   map.insert(key,Word{word:word.into(),code,weight});
   if map.len()>20000{return Err("最多 20000 条个人词汇".into())}
 }Ok((map.into_values().collect(),duplicates))
}
fn read_words(root:&Path,user:&Path)->Result<Vec<Word>,String>{
 let p=user.join(PERSONAL);if !p.exists(){return Ok(Vec::new())}
 let text=bounded(&p)?.replace("\r\n","\n");
 let (header,body)=text.trim_start_matches('\u{feff}').split_once("\n...\n").ok_or("个人词库格式无效")?;
 if !header.contains("name: cree_personal"){return Err("不识别的个人词库".into())}
 Ok(parse(body,&syllables(root)?)?.0)
}
fn body(rows:&[Word])->String{rows.iter().map(|r|format!("{}\t{}\t{}\n",r.word,r.code,r.weight)).collect()}
fn write_words(user:&Path,rows:&[Word])->Result<(),String>{
 plain(user,true)?;let p=user.join(PERSONAL);
 let data=format!("{HEADER}{}",body(rows));if data.len()>MAX||rows.len()>20000{return Err("个人词库超出限制".into())}
 if p.exists(){
   let old=bounded(&p)?;let mut b=tempfile::Builder::new().prefix("cree_personal.").suffix(".bak").tempfile_in(user).map_err(err)?;
   b.write_all(old.as_bytes()).map_err(err)?;b.as_file().sync_all().map_err(err)?;b.keep().map_err(err)?;
 }
 let mut t=tempfile::NamedTempFile::new_in(user).map_err(err)?;
 t.write_all(data.as_bytes()).map_err(err)?;t.as_file().sync_all().map_err(err)?;t.persist(p).map_err(err)?;Ok(())
}
#[derive(Serialize)]
pub struct Inventory{base:String,files:Vec<String>,curated:usize,added:usize,skipped:usize,learning:bool,contextual:bool,personal:usize}
fn schema_option(root:&Path,user:&Path,key:&str,default:bool)->bool{
 let custom=user.join("wanxiang.custom.yaml");
 if let Ok(s)=fs::read_to_string(custom){if let Ok(v)=serde_yaml::from_str::<serde_yaml::Value>(&s){if let Some(b)=v["patch"].get(format!("translator/{key}").as_str()).unwrap_or(&serde_yaml::Value::Null).as_bool(){return b}}}
 let p=root.join("data/wanxiang.schema.yaml");
 fs::read_to_string(p).ok().and_then(|s|serde_yaml::from_str::<serde_yaml::Value>(&s).ok()).and_then(|v|v["translator"][key].as_bool()).unwrap_or(default)
}
#[tauri::command]
pub fn inventory()->Result<Inventory,String>{
 let(root,user)=platform::paths()?;
 let m:serde_json::Value=serde_json::from_str(&fs::read_to_string(root.join("data/cree-manifest.json")).map_err(err)?).map_err(err)?;
 let p:serde_json::Value=serde_json::from_str(&fs::read_to_string(root.join("data/cree-professional.json")).map_err(err)?).map_err(err)?;
 let files=m["files"].as_object().ok_or("缺少文件清单")?.keys().filter(|x|x.ends_with(".dict.yaml")).cloned().collect();
 Ok(Inventory{base:m["base"].as_str().unwrap_or("").into(),files,curated:p["curated"].as_u64().unwrap_or(0) as usize,added:p["added"].as_u64().unwrap_or(0) as usize,skipped:p["skipped"].as_u64().unwrap_or(0) as usize,learning:schema_option(&root,&user,"enable_user_dict",true),contextual:schema_option(&root,&user,"contextual_suggestions",false),personal:read_words(&root,&user)?.len()})
}
#[tauri::command]
pub fn personal_words()->Result<Vec<Word>,String>{let(r,u)=platform::paths()?;read_words(&r,&u)}
#[derive(Serialize)]
pub struct ImportResult{added:usize,duplicates:usize,total:usize}
fn merge(text:&str)->Result<ImportResult,String>{
 let _lock=WRITE_LOCK.lock().map_err(err)?;
 let(r,u)=platform::paths()?;plain(&u,true)?;
 let (incoming,mut duplicates)=parse(text,&syllables(&r)?)?;
 let old=read_words(&r,&u)?;
 let mut map:BTreeMap<_,_>=old.into_iter().map(|w|((w.word.clone(),w.code.clone()),w)).collect();
 let mut added=0;
 for w in incoming{let key=(w.word.clone(),w.code.clone());if let std::collections::btree_map::Entry::Vacant(e)=map.entry(key){e.insert(w);added+=1;}else{duplicates+=1;}}
 let rows:Vec<_>=map.into_values().collect();if added>0{write_words(&u,&rows)?}
 Ok(ImportResult{added,duplicates,total:rows.len()})
}
#[tauri::command]
pub fn import_words(text:String)->Result<ImportResult,String>{merge(&text)}
#[tauri::command]
pub fn remove_word(word:String,code:String)->Result<(),String>{
 let _lock=WRITE_LOCK.lock().map_err(err)?;
 let(r,u)=platform::paths()?;let mut rows=read_words(&r,&u)?;
 let n=rows.len();rows.retain(|w|w.word!=word||w.code!=code);
 if n==rows.len(){return Err("词条不存在".into())}write_words(&u,&rows)
}
#[tauri::command]
pub async fn read_import()->Result<Option<String>,String>{
 #[cfg(windows)] {let f=rfd::AsyncFileDialog::new().add_filter("UTF-8 TSV", &["tsv","txt"]).pick_file().await;f.map(|x|bounded(x.path())).transpose()}
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}
#[tauri::command]
pub async fn export_words()->Result<bool,String>{
 #[cfg(windows)] {
   let(r,u)=platform::paths()?;let data=body(&read_words(&r,&u)?);
   let Some(f)=rfd::AsyncFileDialog::new().set_file_name("cree-personal.tsv").add_filter("TSV",&["tsv"]).save_file().await else{return Ok(false)};
   let mut out=fs::OpenOptions::new().write(true).create_new(true).open(f.path()).map_err(|_|"导出文件已存在或不可写，请使用新文件名".to_owned())?;
   out.write_all(data.as_bytes()).map_err(err)?;Ok(true)
 }
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}
#[derive(Serialize)]
pub struct ModelInfo{present:bool,bytes:u64,expected_bytes:u64,sha256:String}
#[tauri::command]
pub fn model_info()->Result<ModelInfo,String>{
 let(_,u)=platform::paths()?;let p=u.join(MODEL);let bytes=if p.exists(){plain(&p,false)?;fs::metadata(&p).map_err(err)?.len()}else{0};
 Ok(ModelInfo{present:p.exists(),bytes,expected_bytes:MODEL_SIZE,sha256:MODEL_SHA.into()})
}
fn check_model(p:&Path)->Result<(),String>{check_model_with(p,||Ok(()))}
fn check_model_with(p:&Path,mut check:impl FnMut()->Result<(),String>)->Result<(),String>{
 plain(p,false)?;if fs::metadata(p).map_err(err)?.len()!=MODEL_SIZE{return Err("模型大小与已固定的官方版本不符".into())}
 let mut h=Sha256::new();let mut f=fs::File::open(p).map_err(err)?;let mut buf=vec![0;1024*1024];
 loop{check()?;let n=f.read(&mut buf).map_err(err)?;if n==0{break}h.update(&buf[..n]);}
 check()?;
 if format!("{:x}",h.finalize())!=MODEL_SHA{return Err("SHA256 不匹配：上游可能已更新，暂不安装".into())}Ok(())
}
// Transfers own their progress and cancellation state, not the configuration lock.
#[derive(Serialize,Clone,Copy)]
pub struct ModelProgress{phase:&'static str,bytes:u64,total:u64,cancel_requested:bool}
static TRANSFER:std::sync::Mutex<ModelProgress>=std::sync::Mutex::new(ModelProgress{phase:"idle",bytes:0,total:MODEL_SIZE,cancel_requested:false});
fn active_phase(p:&str)->bool{matches!(p,"downloading"|"verifying"|"installing"|"importing")}
#[tauri::command]
pub fn model_progress()->ModelProgress{*TRANSFER.lock().unwrap_or_else(|e|e.into_inner())}
pub fn model_active()->bool{active_phase(model_progress().phase)}
struct TransferGuard{finished:std::cell::Cell<bool>}
impl TransferGuard{
 fn begin(phase:&'static str)->Result<Self,String>{
   let mut p=TRANSFER.lock().map_err(err)?;
   if active_phase(p.phase){return Err("已有模型任务正在运行".into())}
   *p=ModelProgress{phase,bytes:0,total:MODEL_SIZE,cancel_requested:false};Ok(Self{finished:std::cell::Cell::new(false)})
 }
 fn update(&self,phase:&'static str,bytes:u64)->Result<(),String>{
   let mut p=TRANSFER.lock().map_err(err)?;
   if p.cancel_requested{return Err("下载已取消".into())}
   p.phase=phase;p.bytes=bytes.min(MODEL_SIZE);Ok(())
 }
 fn check(&self)->Result<(),String>{if model_progress().cancel_requested{Err("下载已取消".into())}else{Ok(())}}
 fn finish(&self){let mut p=TRANSFER.lock().unwrap_or_else(|e|e.into_inner());self.finished.set(true);p.phase="complete";p.bytes=MODEL_SIZE;}
}
impl Drop for TransferGuard{
 fn drop(&mut self){if self.finished.get(){return}let mut p=TRANSFER.lock().unwrap_or_else(|e|e.into_inner());if active_phase(p.phase){p.phase=if p.cancel_requested{"cancelled"}else{"failed"};}}
}
#[tauri::command]
pub fn cancel_model()->Result<(),String>{
 let mut p=TRANSFER.lock().map_err(err)?;
 if matches!(p.phase,"downloading"|"verifying"){p.cancel_requested=true;Ok(())}else{Err("当前阶段不可取消".into())}
}
fn install_verified(path:tempfile::TempPath,user:&Path,guard:&TransferGuard)->Result<(),String>{
 let _lock=WRITE_LOCK.lock().map_err(err)?;
 guard.update("installing",MODEL_SIZE)?;
 plain(user,true)?;
 fs::OpenOptions::new().write(true).open(&path).map_err(err)?.sync_all().map_err(err)?;
 path.persist_noclobber(user.join(MODEL)).map_err(err)?;
 guard.finish();Ok(())
}
#[tauri::command]
pub async fn import_model()->Result<bool,String>{
 #[cfg(windows)] {
   let Some(f)=rfd::AsyncFileDialog::new().add_filter("万象 LTS 模型",&["gram"]).pick_file().await else{return Ok(false)};
   let guard=TransferGuard::begin("importing")?;
   let path=f.path().to_path_buf();
   tauri::async_runtime::spawn_blocking(move||{
     let(_,u)=platform::paths()?;plain(&u,true)?;
     if u.join(MODEL).exists(){return Err("已有语法模型，不自动覆盖".into())}
     check_model(&path)?;
     let mut t=tempfile::NamedTempFile::new_in(&u).map_err(err)?;
     std::io::copy(&mut fs::File::open(path).map_err(err)?.take(MODEL_SIZE+1),t.as_file_mut()).map_err(err)?;
     check_model(t.path())?;
     install_verified(t.into_temp_path(),&u,&guard)?;Ok(true)
   }).await.map_err(err)?
 }
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}
#[tauri::command]
pub async fn download_model()->Result<(),String>{
 #[cfg(windows)] {
   let guard=TransferGuard::begin("downloading")?;
   tauri::async_runtime::spawn_blocking(move||{
     use std::{os::windows::process::CommandExt,process::Stdio,time::Duration};
     let(_,u)=platform::paths()?;plain(&u,true)?;
     if u.join(MODEL).exists(){return Err("已有语法模型，不自动覆盖".into())}
     let path=tempfile::NamedTempFile::new_in(&u).map_err(err)?.into_temp_path();
     let sys=PathBuf::from(std::env::var_os("SystemRoot").ok_or("SystemRoot 不存在")?).join("System32/curl.exe");
     guard.check()?;
     let mut child=Command::new(sys).creation_flags(0x08000000).args(["-q","-fL","--proto","=https","--proto-redir","=https","--connect-timeout","20","--max-time","1200","--speed-limit","1","--speed-time","30","--max-filesize","382250028","-o"]).arg(path.as_os_str()).arg(MODEL_URL).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(err)?;
     let transfer=(||->Result<(),String>{
       loop{
         let bytes=fs::metadata(&path).map_err(err)?.len();
         guard.update("downloading",bytes)?;
         if bytes>MODEL_SIZE{return Err("模型文件超出限制".into())}
         if let Some(status)=child.try_wait().map_err(err)?{
           if !status.success(){return Err(format!("下载失败：{status}"))}break;
         }
         std::thread::sleep(Duration::from_millis(150));
       }Ok(())
     })();
     if let Err(e)=transfer{let _=child.kill();let _=child.wait();return Err(e)}
     guard.update("verifying",MODEL_SIZE)?;
     check_model_with(&path,||guard.check())?;
     install_verified(path,&u,&guard)
   }).await.map_err(err)?
 }
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}
// The manifest is the allowlist; never accept arbitrary paths from the WebView.
fn valid_dict_name(name:&str)->bool{
 !name.is_empty() && name.ends_with(".dict.yaml") && !name.contains(['\\',':','\0']) &&
 name.split('/').all(|p|!p.is_empty()&&p!="."&&p!=".."&&p.chars().all(|c|c.is_ascii_alphanumeric()||matches!(c,'_'|'-'|'.')))
}
fn dictionary_path(name:&str)->Result<(PathBuf,bool),String>{
 if !valid_dict_name(name){return Err("无效词库路径".into())}
 let(root,user)=platform::paths()?;
 let m:serde_json::Value=serde_json::from_str(&fs::read_to_string(root.join("data/cree-manifest.json")).map_err(err)?).map_err(err)?;
 if !m["files"].as_object().is_some_and(|x|x.contains_key(name)){return Err("词库不在安装清单内".into())}
 if name==PERSONAL && user.join(PERSONAL).exists(){plain(&user,true)?;let p=user.join(PERSONAL);plain(&p,false)?;return Ok((p,true))}
 plain(&root,true)?;let mut p=root.join("data");plain(&p,true)?;
 let mut parts=name.split('/').peekable();
 while let Some(part)=parts.next(){p.push(part);plain(&p,parts.peek().is_some())?;}
 Ok((p,false))
}
#[derive(Serialize)]
pub struct DictionaryPreview{file:String,bytes:u64,personal:bool,header:String,rows:Vec<Vec<String>>,limited:bool}
fn sample_dictionary(path:&Path,name:String,personal:bool)->Result<DictionaryPreview,String>{
 let bytes=fs::metadata(path).map_err(err)?.len();
 let mut raw=Vec::new();fs::File::open(path).map_err(err)?.take(65537).read_to_end(&mut raw).map_err(err)?;
 let mut limited=raw.len()>65536;if limited{raw.truncate(65536);if let Some(i)=raw.iter().rposition(|c|*c==b'\n'){raw.truncate(i+1)}else{raw.clear()}}
 let content=String::from_utf8(raw).map_err(err)?;
 let mut header=Vec::new();let mut rows=Vec::new();let mut in_data=false;
 for line in content.trim_start_matches('\u{feff}').lines(){
   if !in_data{if header.len()<40{header.push(line.chars().take(400).collect::<String>());}if line.trim()=="..."{in_data=true;}continue}
   if line.trim().is_empty()||line.starts_with('#'){continue}
   if rows.len()>=100{limited=true;break}
   rows.push(line.split('\t').take(6).map(|v|v.chars().take(400).collect::<String>()).collect());
 }
 Ok(DictionaryPreview{file:name,bytes,personal,header:header.join("\n"),rows,limited})
}
#[tauri::command]
pub async fn preview_dictionary(name:String)->Result<DictionaryPreview,String>{
 tauri::async_runtime::spawn_blocking(move||{let(p,personal)=dictionary_path(&name)?;sample_dictionary(&p,name,personal)}).await.map_err(err)?
}
#[tauri::command]
pub fn open_dictionary(name:String)->Result<(),String>{
 #[cfg(windows)] {let(p,_)=dictionary_path(&name)?;let exe=PathBuf::from(std::env::var_os("SystemRoot").ok_or("SystemRoot 不存在")?).join("System32/notepad.exe");Command::new(exe).arg(p).spawn().map(|_|()).map_err(err)}
 #[cfg(not(windows))] {let _=name;Err("此平台暂不支持".into())}
}
pub fn ci_preview_test()->Result<(),String>{
 let(p,personal)=dictionary_path("cree_professional.dict.yaml")?;
 let sample=sample_dictionary(&p,"cree_professional.dict.yaml".into(),personal)?;
 if sample.rows.is_empty()||sample.rows.len()>100||dictionary_path("../default.dict.yaml").is_ok(){return Err("词库预览校验失败".into())}Ok(())
}
#[tauri::command]
pub fn open_model_source()->Result<(),String>{
 #[cfg(windows)] {Command::new("explorer.exe").arg("https://github.com/amzxyz/rime-wanxiang-data/releases/tag/LTS").spawn().map(|_|()).map_err(err)}
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}
#[tauri::command]
pub fn set_learning(value:bool)->Result<(),String>{let(_,u)=platform::paths()?;safe_patch(&u,"wanxiang.custom.yaml","translator/enable_user_dict",serde_yaml::Value::Bool(value))}
#[tauri::command]
pub async fn set_contextual(value:bool)->Result<(),String>{
 tauri::async_runtime::spawn_blocking(move||{
 let(_,u)=platform::paths()?;if value{check_model(&u.join(MODEL))?}
 safe_patch(&u,"wanxiang.custom.yaml","translator/contextual_suggestions",serde_yaml::Value::Bool(value))
 }).await.map_err(err)?
}
#[tauri::command]
pub async fn system_fonts()->Result<Vec<String>,String>{
 #[cfg(windows)] {
 tauri::async_runtime::spawn_blocking(||{
   use std::os::windows::process::CommandExt;
   // Installed font families (not filenames), read-only Windows font API via .NET.
   let exe=PathBuf::from(std::env::var_os("SystemRoot").ok_or("SystemRoot 不存在")?).join("System32/WindowsPowerShell/v1.0/powershell.exe");
   let output=Command::new(exe).creation_flags(0x08000000).args(["-NoProfile","-NonInteractive","-Command","[Console]::OutputEncoding=[System.Text.Encoding]::UTF8; Add-Type -AssemblyName System.Drawing; $f=New-Object System.Drawing.Text.InstalledFontCollection; $f.Families | ForEach-Object { $_.Name } | Sort-Object -Unique"]).output().map_err(err)?;
   if !output.status.success(){return Err("系统字体读取失败".into())}
   let names=String::from_utf8(output.stdout).map_err(err)?;
   Ok(names.lines().map(str::trim).filter(|x|!x.is_empty()&&x.len()<=200&&!x.contains(['\r','\n','\0'])).map(str::to_owned).collect())
 }).await.map_err(err)?
 }
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}
pub fn ci_add_word()->Result<(),String>{
 let r=merge("你你你你你你\tnǐ nǐ nǐ nǐ nǐ nǐ\t10000")?;
 if r.added!=1{return Err("测试词条导入失败".into())}
 let r=merge("你你你你你你\tnǐ nǐ nǐ nǐ nǐ nǐ\t10000")?;
 if r.added!=0||r.duplicates!=1{return Err("测试词条去重失败".into())}Ok(())
}
pub fn ci_verify_word()->Result<(),String>{
 let(_,u)=platform::paths()?;
 if !u.join("build/wanxiang.table.bin").is_file()||!personal_words()?.iter().any(|w|w.word=="你你你你你你"){return Err("个人词库部署文件缺失".into())}Ok(())
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn import_validation(){let s=BTreeSet::from(["nǐ".into(),"hǎo".into()]);
 let(r,d)=parse("你好\tnǐ hǎo\t100\n你好\tnǐ hǎo\t200",&s).unwrap();assert_eq!((r.len(),d,r[0].weight),(1,1,100));
 assert!(parse("你好\tni hao\t100",&s).is_err());assert!(parse("你好\tnǐ\t100",&s).is_err());assert!(parse("---\nname: bad",&s).is_err());}
 #[test]fn transfer_cancel_and_exclusion(){let g=TransferGuard::begin("downloading").unwrap();assert!(TransferGuard::begin("importing").is_err());{let lock=WRITE_LOCK.lock().unwrap();drop(lock);}g.update("downloading",123).unwrap();assert_eq!(model_progress().bytes,123);cancel_model().unwrap();assert!(g.update("verifying",MODEL_SIZE).is_err());drop(g);assert_eq!(model_progress().phase,"cancelled");let finished=TransferGuard::begin("downloading").unwrap();finished.finish();let next=TransferGuard::begin("downloading").unwrap();drop(finished);assert_eq!(model_progress().phase,"downloading");drop(next);}
 #[test]fn dict_path_validation(){for n in ["../x.dict.yaml","/x.dict.yaml","dicts/../x.dict.yaml","C:/x.dict.yaml","dicts\\x.dict.yaml","x.dict.yaml:foo"]{assert!(!valid_dict_name(n));}assert!(valid_dict_name("dicts/zi.dict.yaml"));}
 #[test]fn bounded_preview(){let mut t=tempfile::NamedTempFile::new().unwrap();write!(t,"---\nname: demo\n...\n").unwrap();for _ in 0..120{writeln!(t,"你好\tnǐ hǎo\t100").unwrap();}let p=sample_dictionary(t.path(),"demo.dict.yaml".into(),false).unwrap();assert_eq!(p.rows.len(),100);assert!(p.limited);assert_eq!(p.rows[0][0],"你好");}
 #[test]fn model_rejects_wrong_size(){let f=tempfile::NamedTempFile::new().unwrap();assert!(check_model(f.path()).is_err());}
}

pub async fn ci_model_test()->Result<(),String>{
 if std::env::var("GITHUB_ACTIONS").ok().as_deref()!=Some("true")||std::env::var("RUNNER_ENVIRONMENT").ok().as_deref()!=Some("github-hosted"){return Err("仅限云端测试".into())}
 download_model().await?;
 set_contextual(true).await?;
 crate::settings::deploy().await?;
 Ok(())
}
