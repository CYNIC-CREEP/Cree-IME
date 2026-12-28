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
const MODEL_API:&str="https://api.github.com/repos/amzxyz/rime-wanxiang-data/releases/tags/LTS";
const MODEL_LIMIT:u64=1024*1024*1024;
const MODEL_RECEIPT:&str="cree-grammar-verified.json";
const PART_RECEIPT:&str="cree-grammar-partial.json";
#[derive(Clone,Debug,Serialize,Deserialize,PartialEq,Eq)]
struct ModelSpec { id:u64,size:u64,sha256:String }
fn legacy_spec()->ModelSpec{ModelSpec{id:0,size:MODEL_SIZE,sha256:MODEL_SHA.into()}}
fn same_model_bytes(a:&ModelSpec,b:&ModelSpec)->bool{a.size==b.size&&a.sha256==b.sha256}
fn valid_model_spec(spec:&ModelSpec)->bool{
 spec.size>=1024*1024 && spec.size<=MODEL_LIMIT && spec.sha256.len()==64 &&
 spec.sha256.bytes().all(|c|c.is_ascii_digit()||(b'a'..=b'f').contains(&c)) &&
 (spec.id!=0||*spec==legacy_spec())
}
fn model_spec_from_release(raw:&[u8])->Result<ModelSpec,String>{
 if raw.len()>1024*1024{return Err("官方模型元数据过大".into())}
 let release:serde_json::Value=serde_json::from_slice(raw).map_err(err)?;
 if release["tag_name"].as_str()!=Some("LTS")||release["draft"].as_bool()!=Some(false){return Err("官方 LTS 发布信息无效".into())}
 let assets=release["assets"].as_array().ok_or("官方模型资产列表缺失")?;
 let mut matches=assets.iter().filter(|a|a["name"].as_str()==Some(MODEL));
 let a=matches.next().ok_or("官方 LTS 中文语法模型不存在")?;
 if matches.next().is_some()||a["browser_download_url"].as_str()!=Some(MODEL_URL)||a["state"].as_str()!=Some("uploaded"){return Err("官方模型资产信息无效".into())}
 let spec=ModelSpec{
  id:a["id"].as_u64().ok_or("官方模型 ID 缺失")?,
  size:a["size"].as_u64().ok_or("官方模型大小缺失")?,
  sha256:a["digest"].as_str().and_then(|s|s.strip_prefix("sha256:")).ok_or("官方 SHA256 缺失，拒绝下载")?.to_owned()
 };
 if spec.id==0||!valid_model_spec(&spec){return Err("官方模型大小或 SHA256 无效".into())}
 Ok(spec)
}
fn read_spec(path:&Path)->Result<ModelSpec,String>{
 plain(path,false)?;
 if fs::metadata(path).map_err(err)?.len()>4096{return Err("模型版本记录过大".into())}
 let spec:ModelSpec=serde_json::from_slice(&fs::read(path).map_err(err)?).map_err(err)?;
 if !valid_model_spec(&spec){return Err("模型版本记录无效".into())}Ok(spec)
}
fn write_spec(user:&Path,name:&str,spec:&ModelSpec)->Result<(),String>{
 let path=user.join(name);
 if fs::symlink_metadata(&path).is_ok(){plain(&path,false)?;}
 let mut tmp=tempfile::NamedTempFile::new_in(user).map_err(err)?;
 tmp.write_all(&serde_json::to_vec(spec).map_err(err)?).map_err(err)?;
 tmp.as_file().sync_all().map_err(err)?;
 tmp.persist(&path).map_err(err)?;Ok(())
}
#[cfg(windows)]
fn official_spec()->Result<ModelSpec,String>{
 use std::os::windows::process::CommandExt;
 let sys=PathBuf::from(std::env::var_os("SystemRoot").ok_or("SystemRoot 不存在")?).join("System32/curl.exe");
 let out=Command::new(sys).creation_flags(0x08000000).args(["-q","-fsS","--proto","=https","--connect-timeout","15","--max-time","30","--max-filesize","1048576","-H","Accept: application/vnd.github+json","-H","Cache-Control: no-cache",MODEL_API]).output().map_err(err)?;
 if !out.status.success(){return Err(format!("无法读取万象官方模型版本：{}",out.status))}
 model_spec_from_release(&out.stdout)
}
fn stored_model_spec(user:&Path)->Result<ModelSpec,String>{
 let receipt=user.join(MODEL_RECEIPT);
 if fs::symlink_metadata(&receipt).is_ok(){read_spec(&receipt)}else{Ok(legacy_spec())}
}
fn stored_partial_spec(user:&Path)->Result<ModelSpec,String>{
 let receipt=user.join(PART_RECEIPT);
 if fs::symlink_metadata(&receipt).is_ok(){read_spec(&receipt)}else{Ok(legacy_spec())}
}
const MAX:usize=24*1024*1024;
const MAX_PACK_TOTAL:usize=300_000;
fn err(e:impl std::fmt::Display)->String{e.to_string()}
fn plain(p:&Path,dir:bool)->Result<(),String>{
 let m=fs::symlink_metadata(p).map_err(err)?;
 if m.file_type().is_symlink() || (dir&&!m.is_dir()) || (!dir&&!m.is_file()){return Err("不是普通文件或目录".into())}
 #[cfg(windows)] {use std::os::windows::fs::MetadataExt;if m.file_attributes()&0x400!=0{return Err("不支持重解析点".into())}}
 Ok(())
}
fn bounded(p:&Path)->Result<String,String>{
 plain(p,false)?;
 if fs::metadata(p).map_err(err)?.len()>MAX as u64{return Err("词库文件最大 24 MiB".into())}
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
 if text.len()>MAX{return Err("词库最大 24 MiB".into())}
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
   if map.len()>120000{return Err("最多 120000 条个人词汇".into())}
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
 let data=format!("{HEADER}{}",body(rows));if data.len()>MAX||rows.len()>120000{return Err("个人词库超出限制".into())}
 if p.exists(){
   bounded(&p)?;
   crate::profile::preserve(user,&p)?;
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
pub struct ImportResult{added:usize,duplicates:usize,total:usize,converted:usize,ambiguous:usize,examples:Vec<String>}
fn merge(text:&str)->Result<ImportResult,String>{
 let _lock=WRITE_LOCK.lock().map_err(err)?;
 let(r,u)=platform::paths()?;plain(&u,true)?;
 let (incoming,mut duplicates)=parse(text,&syllables(&r)?)?;
 let old=read_words(&r,&u)?;
 let mut map:BTreeMap<_,_>=old.into_iter().map(|w|((w.word.clone(),w.code.clone()),w)).collect();
 let mut added=0;
 for w in incoming{let key=(w.word.clone(),w.code.clone());if let std::collections::btree_map::Entry::Vacant(e)=map.entry(key){e.insert(w);added+=1;}else{duplicates+=1;}}
 let rows:Vec<_>=map.into_values().collect();if added>0{write_words(&u,&rows)?}
 Ok(ImportResult{added,duplicates,total:rows.len(),converted:0,ambiguous:0,examples:Vec::new()})
}
// Explicit, settings-only action. Neither the server nor a global hook reads the clipboard.
fn quick_word_input(word: &str) -> Result<(),String> {
    if word.is_empty() || word.chars().count()>32 ||
        !word.chars().all(|ch| matches!(ch as u32, 0x3400..=0x4dbf | 0x4e00..=0x9fff | 0x20000..=0x2fa1f)) {
        return Err("请输入 1 到 32 个汉字。含数字或英文的内容可用快捷短语。".into());
    }
    Ok(())
}

fn quick_word_row(word: &str, selected: &[String], options: &[Vec<String>]) -> Result<String,String> {
    quick_word_input(word)?;
    if selected.len()!=word.chars().count() || options.len()!=selected.len() ||
       selected.iter().zip(options).any(|(s,readings)| !readings.contains(s)) {
        return Err("读音与汉字不匹配，请重新选择".into());
    }
    Ok(format!("{word}\t{}\t1000\n", selected.join(" ")))
}

#[tauri::command]
pub async fn quick_word_options(word:String)->Result<Vec<Vec<String>>,String>{
    quick_word_input(&word)?;
    tauri::async_runtime::spawn_blocking(move ||{
        let (root,_)=platform::paths()?;
        crate::names::word_readings(&root,&word)
    }).await.map_err(err)?
}

#[tauri::command]
pub async fn save_quick_word(word:String,readings:Vec<String>)->Result<bool,String>{
    quick_word_input(&word)?;
    tauri::async_runtime::spawn_blocking(move ||{
        let (root,_)=platform::paths()?;
        let valid=crate::names::word_readings(&root,&word)?;
        let row=quick_word_row(&word,&readings,&valid)?;
        Ok(merge(&row)?.added==1)
    }).await.map_err(err)?
}

#[test]
fn quick_word_one_validated_row(){
    let syllables=vec![vec!["chóng".into(),"zhòng".into()],vec!["qìng".into()]];
    let selected=vec!["chóng".into(),"qìng".into()];
    assert_eq!(quick_word_row("重庆",&selected,&syllables).unwrap(),"重庆\tchóng qìng\t1000\n");
    assert!(quick_word_row("重庆",&["qìng".into(),"chóng".into()],&syllables).is_err());
    assert!(quick_word_row("重庆",&selected[..1],&syllables).is_err());
    for bad in ["","重\n庆","tt","重 庆","重\t庆",&"人".repeat(33)]{
        assert!(quick_word_input(bad).is_err());
    }
}

fn external_rows(text:&str)->Result<String,String>{
 if text.len()>MAX{return Err("词库最大 24 MiB".into())}
 let normalized=text.trim_start_matches('\u{feff}').replace("\r\n","\n");
 let first=normalized.lines().find(|l|!l.trim().is_empty()&&!l.trim_start().starts_with('#')).unwrap_or("");
 if first.trim()!="---"{return Ok(normalized)}
 let (head,rows)=normalized.split_once("\n...\n").ok_or("Rime 词库缺少结束标记 ...")?;
 let doc:serde_yaml::Value=serde_yaml::from_str(head).map_err(err)?;
 if !doc.is_mapping(){return Err("词库头必须为映射".into())}
 if doc.get("import_tables").is_some(){return Err("暂不支持依赖其他文件的词库，请选择独立词库".into())}
 let columns=if let Some(c)=doc.get("columns"){c.as_sequence().ok_or("columns 格式无效")?.iter().map(|v|v.as_str().ok_or("列名无效")).collect::<Result<Vec<_>,_>>()?}else{vec!["text","code","weight"]};
 let word=columns.iter().position(|x|*x=="text").ok_or("缺少 text 列")?;
 let code=columns.iter().position(|x|*x=="code").ok_or("缺少 code 列")?;
 let weight=columns.iter().position(|x|*x=="weight");
 let mut out=String::new();
 for (i,l) in rows.lines().enumerate(){
   if l.trim().is_empty()||l.trim_start().starts_with('#'){continue}
   let parts:Vec<_>=l.split('\t').collect();
   let w=parts.get(word).ok_or_else(||format!("词条第 {} 行缺少文字",i+1))?;
   let c=parts.get(code).ok_or_else(||format!("词条第 {} 行缺少拼音",i+1))?;
   let n=weight.and_then(|j|parts.get(j)).filter(|v|!v.is_empty()).copied().unwrap_or("100");
   out.push_str(&format!("{w}\t{c}\t{n}\n"));
 }Ok(out)
}
// Normalize third-party full-pinyin codes against the installed character dictionary.
// Untoned ambiguous readings use the highest source weight, with an explicit preview warning.
fn spelling(code:&str)->(String,u8){
 let code=code.to_lowercase().replace("u:","ü").replace('v',"ü");
 let (core,number)=match code.as_bytes().last().copied(){Some(b'0'..=b'5')=>{let n=code.as_bytes()[code.len()-1]-b'0';(&code[..code.len()-1],if n==0{5}else{n})},_=>(&code[..],0)};
 let mut base=String::new();let mut tone=5;
 for c in core.chars(){
   let mut found=false;
   for (plain,marks) in [('a',"āáǎà"),('e',"ēéěè"),('i',"īíǐì"),('o',"ōóǒò"),('u',"ūúǔù"),('ü',"ǖǘǚǜ"),('n'," ńňǹ"),('m'," ḿ  ")]{
     if c!=' ' {if let Some(i)=marks.chars().position(|x|x==c){base.push(plain);tone=(i+1) as u8;found=true;break}}
   }
   if !found{base.push(c);}
 }
 (base,if number!=0{number}else{tone})
}
fn prepare_import(text:&str,root:&Path)->Result<(String,usize,usize,Vec<String>),String>{
 let source=external_rows(text)?;
 let valid=syllables(root)?;
 // Preserve existing valid tone-marked TSV/YAML data without rewriting it.
 if !source.starts_with("# SCEL:") && parse(&source,&valid).is_ok(){return Ok((source,0,0,Vec::new()))}
 let mut readings:BTreeMap<char,Vec<(String,u64)>>=BTreeMap::new();
 for l in BufReader::new(fs::File::open(root.join("data/dicts/zi.dict.yaml")).map_err(err)?).lines(){
   let l=l.map_err(err)?;if l.starts_with('#'){continue}
   let mut parts=l.split('\t');let Some(w)=parts.next()else{continue};let Some(code)=parts.next()else{continue};
   let mut chars=w.chars();let Some(ch)=chars.next()else{continue};if chars.next().is_some(){continue}
   if !valid.contains(code){continue}
   let weight=parts.next().and_then(|x|x.parse::<u64>().ok()).unwrap_or(1);
   readings.entry(ch).or_default().push((code.to_owned(),weight));
 }
 let mut result=String::new();let mut converted=0;let mut ambiguous=0;let mut examples=Vec::new();
 for (i,l) in source.lines().enumerate(){
   if l.trim().is_empty()||l.starts_with('#'){continue}
   let fields:Vec<_>=l.split('\t').collect();if !(2..=3).contains(&fields.len()){return Err(format!("第 {} 行：需要 Tab 分隔词语与拼音",i+1))}
   let word=fields[0].trim();let codes:Vec<_>=fields[1].split_whitespace().collect();
   if word.chars().count()!=codes.len(){return Err(format!("第 {} 行：需要按空格分隔的全拼音节",i+1))}
   let mut row=Vec::new();let mut changed=false;
   for (ch,code) in word.chars().zip(codes){
     let (base,tone)=spelling(code);
     let explicitly_toned=tone!=5||code.as_bytes().last().is_some_and(|b|matches!(*b,b'0'..=b'5'));
     if explicitly_toned&&valid.contains(code){row.push(code.to_owned());continue}
     let mut choices:Vec<_>=readings.get(&ch).into_iter().flatten().filter(|(s,_)|{let(b,t)=spelling(s);b==base&&(!explicitly_toned||t==tone)}).collect();
     choices.sort_by(|a,b|b.1.cmp(&a.1).then_with(||a.0.cmp(&b.0)));choices.dedup_by(|a,b|a.0==b.0);
     if choices.is_empty(){return Err(format!("第 {} 行：{} 的拼音 {} 无法匹配，请使用带调全拼",i+1,ch,code))}
     if choices.len()>1&&!explicitly_toned{ambiguous+=1;}
     let chosen=choices[0].0.clone();if chosen!=code{changed=true}row.push(chosen);
   }
   let code=row.join(" ");if changed{converted+=1;if examples.len()<5{examples.push(format!("{word} → {code}"));}}
   result.push_str(&format!("{word}\t{code}\t{}\n",fields.get(2).copied().unwrap_or("100")));
 }
 parse(&result,&valid)?;
 Ok((result,converted,ambiguous,examples))
}
#[tauri::command]
pub fn inspect_import(text:String)->Result<ImportResult,String>{
 let(r,u)=platform::paths()?;let (prepared,converted,ambiguous,examples)=prepare_import(&text,&r)?;
 let (rows,mut duplicates)=parse(&prepared,&syllables(&r)?)?;
 let old=read_words(&r,&u)?;let keys:BTreeSet<_>=old.iter().map(|w|(&w.word,&w.code)).collect();
 let added=rows.iter().filter(|w|!keys.contains(&(&w.word,&w.code))).count();duplicates+=rows.len()-added;
 if old.len()+added>120000{return Err("超出个人词库 120000 条上限".into())}
 Ok(ImportResult{added,duplicates,total:old.len()+added,converted,ambiguous,examples})
}
#[tauri::command]
pub fn import_words(text:String)->Result<ImportResult,String>{
 let(r,_)=platform::paths()?;let(prepared,converted,ambiguous,examples)=prepare_import(&text,&r)?;
 let mut result=merge(&prepared)?;result.converted=converted;result.ambiguous=ambiguous;result.examples=examples;Ok(result)
}
#[tauri::command]
pub fn remove_word(word:String,code:String)->Result<(),String>{
 let _lock=WRITE_LOCK.lock().map_err(err)?;
 let(r,u)=platform::paths()?;let mut rows=read_words(&r,&u)?;
 let n=rows.len();rows.retain(|w|w.word!=word||w.code!=code);
 if n==rows.len(){return Err("词条不存在".into())}write_words(&u,&rows)
}
#[tauri::command]
pub async fn read_import()->Result<Option<String>,String>{
 #[cfg(windows)] {let f=rfd::AsyncFileDialog::new().add_filter("词库", &["scel","tsv","txt","yaml","yml"]).pick_file().await;
 let Some(f)=f else{return Ok(None)};
 let path=f.path().to_path_buf();
 tauri::async_runtime::spawn_blocking(move||{
  if path.extension().and_then(|s|s.to_str()).is_some_and(|s|s.eq_ignore_ascii_case("scel")){
   plain(&path,false)?;
   let mut raw=Vec::new();fs::File::open(&path).map_err(err)?.take((MAX+1) as u64).read_to_end(&mut raw).map_err(err)?;
   if raw.len()>MAX{return Err("SCEL 文件超过 24 MiB".into())}
   Ok(Some(crate::scel::decode(&raw)?))
  }else{bounded(&path).map(Some)}
 }).await.map_err(err)?}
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
 let spec=if p.exists(){stored_model_spec(&u)?}else if partial_path(&u).exists(){stored_partial_spec(&u)?}else{legacy_spec()};
 Ok(ModelInfo{present:p.exists(),bytes,expected_bytes:spec.size,sha256:spec.sha256})
}
fn check_model(p:&Path)->Result<(),String>{check_model_with(p,&legacy_spec(),||Ok(()))}
fn check_model_with(p:&Path,spec:&ModelSpec,mut check:impl FnMut()->Result<(),String>)->Result<(),String>{
 plain(p,false)?;let size=fs::metadata(p).map_err(err)?.len();
 if size!=spec.size{return Err(format!("模型大小与官方版本不符：实际 {size}，预期 {}",spec.size))}
 let mut h=Sha256::new();let mut f=fs::File::open(p).map_err(err)?;let mut buf=vec![0;1024*1024];
 loop{check()?;let n=f.read(&mut buf).map_err(err)?;if n==0{break}h.update(&buf[..n]);}
 check()?;
 if format!("{:x}",h.finalize())!=spec.sha256{return Err("SHA256 不匹配：上游可能已更新，暂不安装".into())}Ok(())
}
// Transfers own their progress and cancellation state, not the configuration lock.
#[derive(Serialize,Clone,Copy)]
pub struct ModelProgress{phase:&'static str,bytes:u64,total:u64,cancel_requested:bool,pause_requested:bool}
static TRANSFER:std::sync::Mutex<ModelProgress>=std::sync::Mutex::new(ModelProgress{phase:"idle",bytes:0,total:MODEL_SIZE,cancel_requested:false,pause_requested:false});
fn active_phase(p:&str)->bool{matches!(p,"downloading"|"verifying"|"installing"|"importing")}
#[tauri::command]
pub fn model_progress()->ModelProgress{
 let mut p=*TRANSFER.lock().unwrap_or_else(|e|e.into_inner());
 if !active_phase(p.phase) && p.phase!="complete" {
   if let Ok((_,u))=platform::paths(){
     let path=partial_path(&u);
     let (path,spec)=if path.exists(){(path,stored_partial_spec(&u))}else{(legacy_partial_path(&u),Ok(legacy_spec()))};
     if !u.join(MODEL).exists()&&plain(&path,false).is_ok(){if let (Ok(m),Ok(spec))=(fs::metadata(path),spec){p.phase="paused";p.total=spec.size;p.bytes=m.len().min(spec.size);p.pause_requested=false;p.cancel_requested=false;}}
     else if p.phase=="paused"{p.phase="idle";p.bytes=0;}
   }
 }p
}
fn partial_path(user:&Path)->PathBuf{user.join("wanxiang-lts.gram.part")}
fn legacy_partial_path(user:&Path)->PathBuf{user.join("wanxiang-lts-f01ab9c6.gram.part")}
#[cfg(windows)]
fn prepare_partial(user:&Path,spec:&ModelSpec)->Result<PathBuf,String>{
 let path=partial_path(user);
 // Legacy partial files are left untouched unless they match the old pin.
 let old=legacy_partial_path(user);
 if !path.exists()&&old.exists()&&same_model_bytes(spec,&legacy_spec()){
   plain(&old,false)?;
   // Commit the correct manifest before moving a legacy partial into the new path.
   write_spec(user,PART_RECEIPT,spec)?;
   fs::rename(&old,&path).map_err(err)?;
 }
 if fs::symlink_metadata(&path).is_ok(){
   plain(&path,false)?;
   let compatible=stored_partial_spec(user).is_ok_and(|prev|same_model_bytes(&prev,spec));
   if !compatible||fs::metadata(&path).map_err(err)?.len()>spec.size{fs::remove_file(&path).map_err(err)?;}
 }
 // The version record is committed BEFORE writing any bytes of this version.
 write_spec(user,PART_RECEIPT,spec)?;
 if !path.exists(){fs::OpenOptions::new().write(true).create_new(true).open(&path).map_err(err)?;}
 Ok(path)
}
#[cfg(windows)]
fn transfer_file_lock(user:&Path)->Result<fs::File,String>{
 use std::os::windows::fs::OpenOptionsExt;
 plain(user,true)?;
 let path=user.join("cree-model-transfer.lock");
 if fs::symlink_metadata(&path).is_ok(){plain(&path,false)?;}
 fs::OpenOptions::new().read(true).write(true).create(true).share_mode(0).open(path).map_err(|_|"另一设置窗口正在处理模型".into())
}
#[tauri::command]
pub fn pause_model()->Result<(),String>{
 let mut p=TRANSFER.lock().map_err(err)?;
 if p.phase!="downloading"||p.cancel_requested{return Err("当前阶段不可暂停".into())}
 p.pause_requested=true;Ok(())
}
pub fn model_active()->bool{active_phase(model_progress().phase)}
struct TransferGuard{finished:std::cell::Cell<bool>}
impl TransferGuard{
 fn begin(phase:&'static str)->Result<Self,String>{
   let mut p=TRANSFER.lock().map_err(err)?;
   if active_phase(p.phase){return Err("已有模型任务正在运行".into())}
   *p=ModelProgress{phase,bytes:0,total:MODEL_SIZE,cancel_requested:false,pause_requested:false};Ok(Self{finished:std::cell::Cell::new(false)})
 }
 fn set_total(&self,total:u64)->Result<(),String>{
   let mut p=TRANSFER.lock().map_err(err)?;
   if p.cancel_requested{return Err("下载已取消".into())}
   p.total=total;p.bytes=0;Ok(())
 }
 fn update(&self,phase:&'static str,bytes:u64)->Result<(),String>{
   let mut p=TRANSFER.lock().map_err(err)?;
   if p.cancel_requested{return Err("下载已取消".into())}
   p.phase=phase;p.bytes=bytes.min(p.total);Ok(())
 }
 fn check(&self)->Result<(),String>{if TRANSFER.lock().map_err(err)?.cancel_requested{Err("下载已取消".into())}else{Ok(())}}
 fn paused(&self,bytes:u64)->Result<(),String>{
  let mut p=TRANSFER.lock().map_err(err)?;
  if p.cancel_requested{return Err("下载已取消".into())}
  self.finished.set(true);p.phase="paused";p.bytes=bytes;p.pause_requested=false;Ok(())
 }
 fn finish(&self){let mut p=TRANSFER.lock().unwrap_or_else(|e|e.into_inner());self.finished.set(true);p.phase="complete";p.bytes=p.total;}
}
impl Drop for TransferGuard{
 fn drop(&mut self){if self.finished.get(){return}let mut p=TRANSFER.lock().unwrap_or_else(|e|e.into_inner());if active_phase(p.phase){p.phase=if p.cancel_requested{"cancelled"}else{"failed"};}}
}
#[tauri::command]
pub fn cancel_model()->Result<(),String>{
 let mut p=TRANSFER.lock().map_err(err)?;
 if matches!(p.phase,"downloading"|"verifying"){p.cancel_requested=true;return Ok(())}
 #[cfg(windows)] {if !active_phase(p.phase){
   let(_,u)=platform::paths()?;let _file=transfer_file_lock(&u)?;
   for path in [partial_path(&u),legacy_partial_path(&u),u.join(PART_RECEIPT)]{
     if fs::symlink_metadata(&path).is_ok(){plain(&path,false)?;fs::remove_file(path).map_err(err)?;}
   }
   p.phase="cancelled";p.bytes=0;p.pause_requested=false;p.cancel_requested=true;return Ok(())
 }}
 Err("当前阶段不可取消".into())
}
fn install_verified(path:tempfile::TempPath,user:&Path,guard:&TransferGuard,spec:&ModelSpec)->Result<(),String>{
 let _lock=WRITE_LOCK.lock().map_err(err)?;
 guard.update("installing",spec.size)?;
 plain(user,true)?;
 fs::OpenOptions::new().write(true).open(&path).map_err(err)?.sync_all().map_err(err)?;
 if user.join(MODEL).exists(){return Err("已有语法模型，不自动覆盖".into())}
 write_spec(user,MODEL_RECEIPT,spec)?;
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
     let(_,u)=platform::paths()?;plain(&u,true)?;let _file=transfer_file_lock(&u)?;
     if u.join(MODEL).exists(){return Err("已有语法模型，不自动覆盖".into())}
     if partial_path(&u).exists()||legacy_partial_path(&u).exists(){return Err("请先继续或取消未完成的下载".into())}
     let spec=if check_model(&path).is_ok(){legacy_spec()}else{let s=official_spec()?;check_model_with(&path,&s,||guard.check())?;s};
     guard.set_total(spec.size)?;
     let mut t=tempfile::NamedTempFile::new_in(&u).map_err(err)?;
     std::io::copy(&mut fs::File::open(path).map_err(err)?.take(spec.size+1),t.as_file_mut()).map_err(err)?;
     check_model_with(t.path(),&spec,||guard.check())?;
     install_verified(t.into_temp_path(),&u,&guard,&spec)?;Ok(true)
   }).await.map_err(err)?
 }
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}
#[tauri::command]
pub async fn download_model()->Result<(),String>{download_model_inner(false).await}
async fn download_model_inner(test_throttle:bool)->Result<(),String>{
 #[cfg(windows)] {
   let guard=TransferGuard::begin("downloading")?;
   tauri::async_runtime::spawn_blocking(move||{
     use std::{os::windows::process::CommandExt,process::Stdio,time::Duration};
     let(_,u)=platform::paths()?;let _file=transfer_file_lock(&u)?;
     if u.join(MODEL).exists(){return Err("已有语法模型，不自动覆盖".into())}
     let mut spec=official_spec()?;
     for attempt in 0..3{
       guard.check()?;
       guard.set_total(spec.size)?;
       let path=prepare_partial(&u,&spec)?;
       let offset=fs::metadata(&path).map_err(err)?.len();
       let result=(||->Result<(),String>{
         guard.update("downloading",offset)?;
         if offset<spec.size{
           let sys=PathBuf::from(std::env::var_os("SystemRoot").ok_or("SystemRoot 不存在")?).join("System32/curl.exe");
           let mut command=Command::new(sys);
           let limit=spec.size.to_string();
           command.creation_flags(0x08000000).args(["-q","-fL","--proto","=https","--proto-redir","=https","--connect-timeout","20","--max-time","1200","--speed-limit","1","--speed-time","30","--max-filesize",&limit]);
           if test_throttle{command.args(["--limit-rate","1M"]);}
           if offset>0{command.args(["--continue-at","-"]);}
           let mut child=command.arg("-o").arg(&path).arg(MODEL_URL).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(err)?;
           let transfer=(||->Result<bool,String>{
             loop{
               let bytes=fs::metadata(&path).map_err(err)?.len();
               guard.update("downloading",bytes)?;
               if bytes>spec.size{return Err("模型文件超出限制".into())}
               if TRANSFER.lock().map_err(err)?.pause_requested{return Ok(false)}
               if let Some(status)=child.try_wait().map_err(err)?{
                 if !status.success(){return Err(format!("下载失败：{status}；可继续下载，若服务器不支持续传请取消后重试"))}return Ok(true)
               }
               std::thread::sleep(Duration::from_millis(150));
             }
           })();
           match transfer{
             Ok(true)=>{},
             other=>{
               let _=child.kill();let _=child.wait();
               match other{Ok(false)=>{let n=fs::metadata(&path).map_err(err)?.len();fs::OpenOptions::new().write(true).open(&path).map_err(err)?.sync_all().map_err(err)?;return guard.paused(n)},Err(e)=>return Err(e),_=>unreachable!()}
             }
           }
         }
         guard.update("verifying",fs::metadata(&path).map_err(err)?.len())?;
         if let Err(e)=check_model_with(&path,&spec,||guard.check()){
           if e.contains("SHA256")||e.contains("模型大小"){fs::remove_file(&path).map_err(err)?;}
           return Err(e)
         }
         let _lock=WRITE_LOCK.lock().map_err(err)?;
         guard.update("installing",spec.size)?;
         plain(&path,false)?;
         fs::OpenOptions::new().write(true).open(&path).map_err(err)?.sync_all().map_err(err)?;
         // Verified receipt is written before the atomic no-overwrite install.
         if u.join(MODEL).exists(){return Err("已有语法模型，不自动覆盖".into())}
         write_spec(&u,MODEL_RECEIPT,&spec)?;
         fs::hard_link(&path,u.join(MODEL)).map_err(err)?;
         let _=fs::remove_file(&path);
         let _=fs::remove_file(u.join(PART_RECEIPT));
         // The new model is verified and installed; obsolete incomplete legacy bytes are no longer needed.
         let legacy=legacy_partial_path(&u);
         if plain(&legacy,false).is_ok(){let _=fs::remove_file(legacy);}
         guard.finish();Ok(())
       })();
       match result{
         Ok(())=>return Ok(()),
         Err(e)=>{
           if TRANSFER.lock().map_err(err)?.cancel_requested{
             if path.exists(){fs::remove_file(&path).map_err(err)?;}
             return Err(e)
           }
           // Never bless the bytes just received. Retry only if official metadata
           // independently confirms a new version. The partial is reset first.
           if attempt<2&&(e.contains("SHA256")||e.contains("模型大小")||e.contains("模型文件超出")||e.contains("下载失败")){
             if let Ok(next)=official_spec(){if next!=spec{spec=next;continue;}}
           }
           return Err(e)
         }
       }
     }
     Err("官方模型连续更新，请稍后重新下载".into())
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
 if (name==PERSONAL||name==PACKS) && user.join(name).exists(){plain(&user,true)?;let p=user.join(name);plain(&p,false)?;return Ok((p,true))}
 plain(&root,true)?;let mut p=root.join("data");plain(&p,true)?;
 let mut parts=name.split('/').peekable();
 while let Some(part)=parts.next(){p.push(part);plain(&p,parts.peek().is_some())?;}
 Ok((p,false))
}
#[derive(Serialize)]
pub struct DictionaryPreview{file:String,bytes:u64,personal:bool,header:String,rows:Vec<Vec<String>>,limited:bool,row_count:Option<u64>}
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
 // Exact physical entry count, not the transitive count of import_tables.
 let row_count=if bytes<=128*1024*1024{
   let mut count=0u64;let mut body=false;
   for line in BufReader::new(fs::File::open(path).map_err(err)?).lines(){
     let line=line.map_err(err)?;
     if !body{if line.trim()=="..."{body=true;}continue}
     if !line.trim().is_empty()&&!line.trim_start().starts_with('#')&&line.contains('\t'){count+=1;}
   }
   Some(count)
 }else{None};
 Ok(DictionaryPreview{file:name,bytes,personal,header:header.join("\n"),rows,limited,row_count})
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
 let(_,u)=platform::paths()?;if value{let spec=stored_model_spec(&u)?;check_model_with(&u.join(MODEL),&spec,||Ok(()))?;}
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
 #[test]fn pause_state(){let mut p=ModelProgress{phase:"downloading",bytes:123,total:MODEL_SIZE,cancel_requested:false,pause_requested:true};assert!(active_phase(p.phase));p.phase="paused";assert!(!active_phase(p.phase));}
 #[test]fn pinyin_normalization(){assert_eq!(spelling("lü4"),("lü".into(),4));assert_eq!(spelling("lv4"),("lü".into(),4));assert_eq!(spelling("nǐ"),("ni".into(),3));assert_eq!(spelling("hǎo"),("hao".into(),3));}
 #[test]fn third_party_columns(){let y="---\nname: demo\ncolumns: [code, text, weight]\n...\nnǐ hǎo\t你好\t42\n";assert_eq!(external_rows(y).unwrap(),"你好\tnǐ hǎo\t42\n");assert!(external_rows("---\nname: demo\nimport_tables: [x]\n...\n").is_err());}
 #[test]fn official_manifest_validation(){
  let mut r=serde_json::json!({"tag_name":"LTS","draft":false,"assets":[{"id":836702967,"name":MODEL,"browser_download_url":MODEL_URL,"state":"uploaded","size":382088236,"digest":"sha256:09f39924b91a5b5b51dd14da7b0c5af8cc912964020f06200885fd22ee125cd5"}]});
  let parse=|v:&serde_json::Value|model_spec_from_release(&serde_json::to_vec(v).unwrap());
  let spec=parse(&r).unwrap();assert_eq!(spec.size,382088236);assert_ne!(spec,legacy_spec());
  r["assets"][0]["size"]=serde_json::json!(2);assert!(parse(&r).is_err());
  r["assets"][0]["size"]=serde_json::json!(382088236);r["assets"][0]["digest"]=serde_json::Value::Null;assert!(parse(&r).is_err());
  r["assets"][0]["digest"]=serde_json::json!("sha256:bad");assert!(parse(&r).is_err());
  r["assets"][0]["digest"]=serde_json::json!(format!("sha256:{}","a".repeat(64)));assert!(parse(&r).is_ok());
  r["assets"][0]["browser_download_url"]=serde_json::json!("https://example.com/model.gram");assert!(parse(&r).is_err());
 }
 #[cfg(windows)]
 #[test]fn partial_version_isolation(){
  let d=tempfile::tempdir().unwrap();let u=d.path();
  let a=ModelSpec{id:1,size:382088236,sha256:"a".repeat(64)};
  let b=ModelSpec{id:2,size:382088237,sha256:"b".repeat(64)};
  let path=prepare_partial(u,&a).unwrap();fs::write(&path,b"partial").unwrap();
  assert_eq!(fs::metadata(prepare_partial(u,&a).unwrap()).unwrap().len(),7);
  let mut same=a.clone();same.id=3;
  assert_eq!(fs::metadata(prepare_partial(u,&same).unwrap()).unwrap().len(),7);
  assert_eq!(fs::metadata(prepare_partial(u,&b).unwrap()).unwrap().len(),0);
  assert_eq!(stored_partial_spec(u).unwrap(),b);
  let legacy=legacy_partial_path(u);fs::write(&legacy,b"old").unwrap();
  prepare_partial(u,&a).unwrap();assert!(legacy.exists());
 }
 #[test]fn model_receipt_roundtrip(){
  let d=tempfile::tempdir().unwrap();let p=d.path();
  assert_eq!(stored_model_spec(p).unwrap(),legacy_spec());
  let spec=ModelSpec{id:42,size:382088236,sha256:"a".repeat(64)};
  write_spec(p,MODEL_RECEIPT,&spec).unwrap();assert_eq!(stored_model_spec(p).unwrap(),spec);
  write_spec(p,MODEL_RECEIPT,&legacy_spec()).unwrap();assert_eq!(stored_model_spec(p).unwrap(),legacy_spec());
 }
 #[test]fn model_rejects_wrong_size(){let f=tempfile::NamedTempFile::new().unwrap();assert!(check_model(f.path()).is_err());}
}

pub async fn ci_model_test()->Result<(),String>{
 if std::env::var("GITHUB_ACTIONS").ok().as_deref()!=Some("true")||std::env::var("RUNNER_ENVIRONMENT").ok().as_deref()!=Some("github-hosted"){return Err("仅限云端测试".into())}
 // Pause a real throttled official transfer, then resume through the normal production path.
 let job=tauri::async_runtime::spawn(download_model_inner(true));
 let paused=tauri::async_runtime::spawn_blocking(||->Result<(),String>{
   let deadline=std::time::Instant::now()+std::time::Duration::from_secs(90);
   loop{
     let p=model_progress();
     if p.phase=="downloading"&&p.bytes>=1024*1024{pause_model()?;return Ok(())}
     if p.phase=="failed"||p.phase=="complete"||std::time::Instant::now()>=deadline{return Err("未能验证真实下载暂停".into())}
     std::thread::sleep(std::time::Duration::from_millis(100));
   }
 }).await.map_err(err)?;
 if let Err(e)=paused{let _=cancel_model();let _=job.await;return Err(e)}
 job.await.map_err(err)??;
 let p=model_progress();if p.phase!="paused"||p.bytes==0||p.bytes>=p.total{return Err("暂停没有保留有效部分文件".into())}
 {let mut state=TRANSFER.lock().map_err(err)?;state.phase="idle";state.bytes=0;}
 if model_progress().phase!="paused"{return Err("重启状态无法识别部分文件".into())}
 download_model().await?;
 if !model_info()?.present{return Err("测试模型未安装".into())}
 let(_,u)=platform::paths()?;
 let verified=stored_model_spec(&u)?;
 if verified.id==0{return Err("测试没有使用官方动态版本清单".into())}
 check_model_with(&u.join(MODEL),&verified,||Ok(()))?;
 set_contextual(true).await?;
 crate::settings::deploy().await?;
 Ok(())
}

// Named imported dictionaries. The enabled rows and metadata share one atomically
// replaced file, so an interrupted update cannot split metadata from active data.
const PACKS:&str="cree_imported.dict.yaml";
const PACK_HEADER:&str="---\nname: cree_imported\nversion: \"1\"\nsort: by_weight\n...\n";
const PACK_LIMIT:u64=96*1024*1024;
#[derive(Clone,Serialize,Deserialize)]
struct ImportPack{id:u32,name:String,enabled:bool,priority:u32,words:Vec<Word>}
#[derive(Serialize)]
pub struct PackInfo{id:u32,name:String,enabled:bool,priority:u32,count:usize}
fn pack_infos(packs:&[ImportPack])->Vec<PackInfo>{
 packs.iter().map(|p|PackInfo{id:p.id,name:p.name.clone(),enabled:p.enabled,priority:p.priority,count:p.words.len()}).collect()
}
fn load_packs(user:&Path,root:&Path)->Result<Vec<ImportPack>,String>{
 let p=user.join(PACKS);if !p.exists(){return Ok(Vec::new())}
 plain(user,true)?;plain(&p,false)?;
 if fs::metadata(&p).map_err(err)?.len()>PACK_LIMIT{return Err("导入词库文件过大".into())}
 let mut s=String::new();fs::File::open(p).map_err(err)?.take(PACK_LIMIT+1).read_to_string(&mut s).map_err(err)?;
 if s.len() as u64>PACK_LIMIT{return Err("导入词库文件过大".into())}
 if !s.trim_start_matches('\u{feff}').starts_with(PACK_HEADER){return Err("导入词库头无效，拒绝覆盖".into())}
 let mut packs=Vec::new();
 for l in s.lines(){if let Some(v)=l.strip_prefix("# cree-pack:"){packs.push(serde_json::from_str::<ImportPack>(v).map_err(err)?);}}
 let valid=syllables(root)?;
 let mut ids=BTreeSet::new();let mut total=0;
 for pack in &packs{
   if !ids.insert(pack.id)||!(1..=5).contains(&pack.priority)||pack.name.trim().is_empty()||pack.name.chars().count()>60{return Err("导入词库元数据无效".into())}
   total+=pack.words.len();
   parse(&body(&pack.words),&valid)?;
 }
 if packs.len()>20||total>MAX_PACK_TOTAL{return Err("导入词库超出限制".into())}
 Ok(packs)
}
fn effective_packs(packs:&[ImportPack])->Vec<Word>{
 let mut map:BTreeMap<(String,String),Word>=BTreeMap::new();
 let mut enabled:Vec<_>=packs.iter().filter(|p|p.enabled).collect();
 enabled.sort_by_key(|p|(std::cmp::Reverse(p.priority),p.id));
 for p in enabled{for w in &p.words{
   let mut w=w.clone();
   w.weight=w.weight.saturating_mul(p.priority).min(100000);
   map.entry((w.word.clone(),w.code.clone())).or_insert(w);
 }}
 map.into_values().collect()
}
fn save_packs(user:&Path,packs:&[ImportPack])->Result<(),String>{
 plain(user,true)?;
 if packs.len()>20||packs.iter().map(|p|p.words.len()).sum::<usize>()>MAX_PACK_TOTAL{return Err("最多 20 个词库，共 300000 条".into())}
 let mut s=String::from(PACK_HEADER);
 s.push_str(&body(&effective_packs(packs)));
 for p in packs{s.push_str("# cree-pack:");s.push_str(&serde_json::to_string(p).map_err(err)?);s.push('\n');}
 if s.len() as u64>PACK_LIMIT{return Err("导入词库超过 96 MiB".into())}
 let target=user.join(PACKS);
 if target.exists(){
   plain(&target,false)?;
   crate::profile::preserve(user,&target)?;
 }
 let mut t=tempfile::NamedTempFile::new_in(user).map_err(err)?;
 t.write_all(s.as_bytes()).map_err(err)?;t.as_file().sync_all().map_err(err)?;
 t.persist(target).map_err(err)?;Ok(())
}
#[tauri::command]
pub async fn list_packs()->Result<Vec<PackInfo>,String>{
 tauri::async_runtime::spawn_blocking(||{let(r,u)=platform::paths()?;Ok(pack_infos(&load_packs(&u,&r)?))}).await.map_err(err)?
}
#[tauri::command]
pub async fn inspect_pack(text:String)->Result<ImportResult,String>{
 tauri::async_runtime::spawn_blocking(move||{
   let(r,u)=platform::paths()?;let(prepared,converted,ambiguous,examples)=prepare_import(&text,&r)?;
   let(words,duplicates)=parse(&prepared,&syllables(&r)?)?;
   let packs=load_packs(&u,&r)?;
   let total=packs.iter().map(|p|p.words.len()).sum::<usize>()+words.len();
   if total>MAX_PACK_TOTAL||packs.len()>=20{return Err("最多 20 个独立词库，共 300000 条".into())}
   Ok(ImportResult{added:words.len(),duplicates,total,converted,ambiguous,examples})
 }).await.map_err(err)?
}
#[tauri::command]
pub async fn import_pack(name:String,text:String)->Result<Vec<PackInfo>,String>{
 tauri::async_runtime::spawn_blocking(move||{
   let _lock=WRITE_LOCK.lock().map_err(err)?;
   let(r,u)=platform::paths()?;let name=name.trim().to_owned();
   if name.is_empty()||name.chars().count()>60||name.chars().any(char::is_control){return Err("词库名称须为 1–60 字符".into())}
   let mut packs=load_packs(&u,&r)?;
   if packs.iter().any(|p|p.name==name){return Err("已存在同名词库".into())}
   let (prepared,_,_,_)=prepare_import(&text,&r)?;
   let (words,_)=parse(&prepared,&syllables(&r)?)?;
   if words.is_empty(){return Err("没有可导入词条".into())}
   let id=packs.iter().map(|p|p.id).max().unwrap_or(0).checked_add(1).ok_or("词库编号溢出")?;
   packs.push(ImportPack{id,name,enabled:true,priority:1,words});
   save_packs(&u,&packs)?;Ok(pack_infos(&packs))
 }).await.map_err(err)?
}
#[tauri::command]
pub async fn update_pack(id:u32,enabled:bool,priority:u32)->Result<Vec<PackInfo>,String>{
 tauri::async_runtime::spawn_blocking(move||{
   let _lock=WRITE_LOCK.lock().map_err(err)?;
   if !(1..=5).contains(&priority){return Err("优先级须为 1–5".into())}
   let(r,u)=platform::paths()?;let mut packs=load_packs(&u,&r)?;
   let p=packs.iter_mut().find(|p|p.id==id).ok_or("词库不存在")?;p.enabled=enabled;p.priority=priority;
   save_packs(&u,&packs)?;Ok(pack_infos(&packs))
 }).await.map_err(err)?
}
#[tauri::command]
pub async fn delete_pack(id:u32)->Result<Vec<PackInfo>,String>{
 tauri::async_runtime::spawn_blocking(move||{
   let _lock=WRITE_LOCK.lock().map_err(err)?;
   let(r,u)=platform::paths()?;let mut packs=load_packs(&u,&r)?;
   let n=packs.len();packs.retain(|p|p.id!=id);if packs.len()==n{return Err("词库不存在".into())}
   save_packs(&u,&packs)?;Ok(pack_infos(&packs))
 }).await.map_err(err)?
}
pub fn ci_pack_test()->Result<(),String>{
 let(r,_)=platform::paths()?;let temp=tempfile::tempdir().map_err(err)?;
 let word=Word{word:"你好".into(),code:"nǐ hǎo".into(),weight:100};
 let mut packs=vec![ImportPack{id:1,name:"fixture".into(),enabled:true,priority:2,words:vec![word]}];
 save_packs(temp.path(),&packs)?;
 let got=load_packs(temp.path(),&r)?;
 if effective_packs(&got).first().map(|w|w.weight)!=Some(200){return Err("导入词库权重失败".into())}
 packs[0].enabled=false;save_packs(temp.path(),&packs)?;
 if !effective_packs(&load_packs(temp.path(),&r)?).is_empty(){return Err("禁用词库失败".into())}
 Ok(())
}

// V0.14: read-only paged search over the complete physical dictionary.
#[derive(Serialize)]
pub struct SearchPage{rows:Vec<Vec<String>>,total:usize}
fn search_file(path:&Path,query:&str,offset:usize)->Result<SearchPage,String>{
 if fs::metadata(path).map_err(err)?.len()>512*1024*1024{return Err("词库超过检索安全上限".into())}
 let q=query.to_lowercase();let mut data=false;let mut total=0;let mut rows=Vec::new();
 for l in BufReader::new(fs::File::open(path).map_err(err)?).lines(){
  let l=l.map_err(err)?;
  if !data{data=l.trim()=="...";continue}
  if l.trim().is_empty()||l.trim_start().starts_with('#')||!l.contains('\t'){continue}
  if !l.to_lowercase().contains(&q){continue}
  if total>=offset&&rows.len()<100{rows.push(l.split('\t').take(6).map(|v|v.chars().take(400).collect()).collect())}
  total+=1;
 }
 Ok(SearchPage{rows,total})
}
#[tauri::command]
pub async fn search_dictionary(name:String,query:String,offset:usize)->Result<SearchPage,String>{
 if query.len()>256{return Err("搜索内容过长".into())}
 tauri::async_runtime::spawn_blocking(move||{let(p,_)=dictionary_path(&name)?;search_file(&p,&query,offset)}).await.map_err(err)?
}
#[derive(Serialize)]
pub struct WordPage{rows:Vec<Word>,total:usize}
#[tauri::command]
pub async fn search_pack(id:u32,query:String,offset:usize)->Result<WordPage,String>{
 tauri::async_runtime::spawn_blocking(move||{let(r,u)=platform::paths()?;let mut packs=load_packs(&u,&r)?;
 let p=packs.iter_mut().find(|p|p.id==id).ok_or("词库不存在")?;
 if query.len()>256{return Err("搜索内容过长".into())}let q=query.to_lowercase();let mut total=0;let mut rows=Vec::new();
 for w in &p.words{if w.word.contains(&q)||w.code.to_lowercase().contains(&q){if total>=offset&&rows.len()<100{rows.push(w.clone())}total+=1;}}
 Ok(WordPage{rows,total})}).await.map_err(err)?
}
#[tauri::command]
pub async fn edit_word(id:Option<u32>,old_word:String,old_code:String,word:String,code:String,weight:u32,remove:bool)->Result<(),String>{
 tauri::async_runtime::spawn_blocking(move||{
 let _lock=WRITE_LOCK.lock().map_err(err)?;let(r,u)=platform::paths()?;
 let replacement=if remove{None}else{let text=format!("{word}\t{code}\t{weight}");if word.contains(['\n','\r','\t'])||code.contains(['\n','\r','\t']){return Err("词条格式无效".into())}let mut rows=parse(&text,&syllables(&r)?)?.0;if rows.len()!=1{return Err("词条无效".into())}rows.pop()};
 fn edit(rows:&mut Vec<Word>,old_word:&str,old_code:&str,replacement:Option<Word>)->Result<(),String>{
  let i=rows.iter().position(|w|w.word==old_word&&w.code==old_code).ok_or("原词条不存在，请刷新")?;
  if let Some(w)=replacement{if rows.iter().enumerate().any(|(j,x)|j!=i&&x.word==w.word&&x.code==w.code){return Err("目标词条已存在".into())}rows[i]=w}else{rows.remove(i);}
  Ok(())
 }
 if let Some(id)=id{let mut packs=load_packs(&u,&r)?;let p=packs.iter_mut().find(|p|p.id==id).ok_or("词库不存在")?;edit(&mut p.words,&old_word,&old_code,replacement)?;save_packs(&u,&packs)}
 else{let mut rows=read_words(&r,&u)?;edit(&mut rows,&old_word,&old_code,replacement)?;write_words(&u,&rows)}
 }).await.map_err(err)?
}
#[derive(Serialize)]
pub struct ConflictReport{duplicate_keys:usize,weight_conflicts:usize,examples:Vec<String>}
#[tauri::command]
pub async fn dictionary_conflicts()->Result<ConflictReport,String>{
 tauri::async_runtime::spawn_blocking(||{let(r,u)=platform::paths()?;let packs=load_packs(&u,&r)?;
 let mut keys:BTreeMap<(String,String),Vec<(String,u32)>>=BTreeMap::new();
 for w in read_words(&r,&u)?{keys.entry((w.word,w.code)).or_default().push(("个人词库".into(),w.weight));}
 for p in packs.iter().filter(|p|p.enabled){for w in &p.words{keys.entry((w.word.clone(),w.code.clone())).or_default().push((p.name.clone(),w.weight.saturating_mul(p.priority).min(100000)));}}
 let mut duplicate_keys=0;let mut weight_conflicts=0;let mut examples=Vec::new();
 for ((word,code),sources) in keys{if sources.len()>1{duplicate_keys+=1;if sources.iter().any(|s|s.1!=sources[0].1){weight_conflicts+=1;}if examples.len()<50{examples.push(format!("{word} · {code} · {}",sources.iter().map(|(n,w)|format!("{n} ({w})")).collect::<Vec<_>>().join(" / ")));}}}
 Ok(ConflictReport{duplicate_keys,weight_conflicts,examples})}).await.map_err(err)?
}
#[tauri::command]
pub async fn rename_pack(id:u32,name:String)->Result<(),String>{
 tauri::async_runtime::spawn_blocking(move||{let _lock=WRITE_LOCK.lock().map_err(err)?;let(r,u)=platform::paths()?;let mut packs=load_packs(&u,&r)?;
 let name=name.trim();if name.is_empty()||name.chars().count()>60||name.chars().any(char::is_control)||packs.iter().any(|p|p.id!=id&&p.name==name){return Err("名称无效或已存在".into())}
 packs.iter_mut().find(|p|p.id==id).ok_or("词库不存在")?.name=name.into();save_packs(&u,&packs)}).await.map_err(err)?
}
#[tauri::command]
pub async fn export_pack(id:u32)->Result<bool,String>{
 #[cfg(windows)] {
 let(r,u)=platform::paths()?;let packs=load_packs(&u,&r)?;let p=packs.iter().find(|p|p.id==id).ok_or("词库不存在")?;
 let data=body(&p.words);let Some(f)=rfd::AsyncFileDialog::new().set_file_name(format!("cree-pack-{id}.tsv")).add_filter("TSV",&["tsv"]).save_file().await else{return Ok(false)};
 let mut out=fs::OpenOptions::new().write(true).create_new(true).open(f.path()).map_err(err)?;out.write_all(data.as_bytes()).map_err(err)?;Ok(true)
 }
 #[cfg(not(windows))] {let _=id;Err("此平台暂不支持".into())}
}
#[tauri::command]
pub async fn backup_vocab()->Result<bool,String>{
 #[cfg(windows)] {
 let Some(folder)=rfd::AsyncFileDialog::new().pick_folder().await else{return Ok(false)};
 let dest=folder.path().to_path_buf();
 tauri::async_runtime::spawn_blocking(move||{
 let _lock=WRITE_LOCK.lock().map_err(err)?;let(r,u)=platform::paths()?;plain(&dest,true)?;
 let packs=load_packs(&u,&r)?;let words=read_words(&r,&u)?;
 let dir=tempfile::Builder::new().prefix("Cree-vocab-").tempdir_in(&dest).map_err(err)?;
 fs::write(dir.path().join("personal.tsv"),body(&words)).map_err(err)?;
 crate::names::backup(&u,dir.path())?;
 for p in &packs{fs::write(dir.path().join(format!("pack-{}.tsv",p.id)),body(&p.words)).map_err(err)?;}
 fs::write(dir.path().join("packs.json"),serde_json::to_vec_pretty(&pack_infos(&packs)).map_err(err)?).map_err(err)?;
 let _=dir.keep();Ok(true)
 }).await.map_err(err)?
 }
 #[cfg(not(windows))] {Err("此平台暂不支持".into())}
}

#[cfg(test)]
mod v014_tests{
 use super::*;
 #[test]fn full_search_pagination(){let mut t=tempfile::NamedTempFile::new().unwrap();writeln!(t,"---\nname: demo\n...").unwrap();for i in 0..205{writeln!(t,"你好{i}\tni hao\t100").unwrap();}
 let p=search_file(t.path(),"ni hao",100).unwrap();assert_eq!(p.total,205);assert_eq!(p.rows.len(),100);assert_eq!(p.rows[0][0],"你好100");
 let p=search_file(t.path(),"ni hao",200).unwrap();assert_eq!(p.rows.len(),5);}
 #[test]fn large_pack_dedup(){let word=Word{word:"你好".into(),code:"nǐ hǎo".into(),weight:100};
 let packs=vec![ImportPack{id:1,name:"A".into(),enabled:true,priority:1,words:vec![word.clone()]},ImportPack{id:2,name:"B".into(),enabled:true,priority:3,words:vec![word]}];
 let rows=effective_packs(&packs);assert_eq!(rows.len(),1);assert_eq!(rows[0].weight,300);}
}
