//! Extract local executable icons only. Never execute an application to inspect its icon.
use serde::{Serialize,Deserialize};
use std::{collections::{BTreeMap,BTreeSet},path::{Path,PathBuf}};
#[derive(Serialize,Deserialize)]
pub struct PickedApp{pub name:String,pub icon:Option<String>}
#[cfg(windows)]
fn local_exe(p:&Path)->bool{
 use std::path::{Component,Prefix};
 let disk=matches!(p.components().next(),Some(Component::Prefix(v)) if matches!(v.kind(),Prefix::Disk(_)|Prefix::VerbatimDisk(_)));
 disk&&p.is_absolute()&&p.extension().is_some_and(|x|x.to_string_lossy().eq_ignore_ascii_case("exe"))&&p.is_file()
}
#[cfg(windows)]
fn extract(paths:BTreeMap<String,PathBuf>)->Result<BTreeMap<String,String>,String>{
 use std::{process::Command,os::windows::process::CommandExt};
 if paths.is_empty(){return Ok(BTreeMap::new())}
 let exe=PathBuf::from(std::env::var_os("SystemRoot").ok_or("SystemRoot 不存在")?).join("System32/WindowsPowerShell/v1.0/powershell.exe");
 // Pass paths as JSON data in an environment variable, not interpolated PowerShell code.
 let json=serde_json::to_string(&paths).map_err(|e|e.to_string())?;
 let script=r#"[Console]::OutputEncoding=[System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
$out=@{}
$p=ConvertFrom-Json $env:CREE_ICON_INPUT
foreach($item in $p.PSObject.Properties){
  $ico=$null;$bmp=$null;$small=$null;$stream=$null
  try{
    $ico=[System.Drawing.Icon]::ExtractAssociatedIcon([string]$item.Value)
    if($null -eq $ico){continue}
    $bmp=$ico.ToBitmap()
    $small=[System.Drawing.Bitmap]::new($bmp,32,32)
    $stream=New-Object System.IO.MemoryStream
    $small.Save($stream,[System.Drawing.Imaging.ImageFormat]::Png)
    $out[$item.Name]=[Convert]::ToBase64String($stream.ToArray())
  }catch{}finally{foreach($o in @($stream,$small,$bmp,$ico)){if($null -ne $o){$o.Dispose()}}}
}
ConvertTo-Json -InputObject $out -Compress"#;
 let out=Command::new(exe).creation_flags(0x08000000).args(["-NoProfile","-NonInteractive","-Command",script]).env("CREE_ICON_INPUT",json).output().map_err(|e|e.to_string())?;
 if !out.status.success(){return Err("应用图标读取失败".into())}
 let values:BTreeMap<String,String>=serde_json::from_slice(&out.stdout).map_err(|e|e.to_string())?;
 Ok(values.into_iter().filter(|(k,v)|paths.contains_key(k)&&v.len()<32768&&v.starts_with("iVBORw0KGgo")).map(|(k,v)|(k,format!("data:image/png;base64,{v}"))).collect())
}
#[cfg(windows)]
fn registered(name:&str)->Option<PathBuf>{
 use winreg::{RegKey,enums::*};
 for hive in [HKEY_CURRENT_USER,HKEY_LOCAL_MACHINE]{
   for view in [KEY_WOW64_64KEY,KEY_WOW64_32KEY]{
     let key=format!(r"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\{name}");
     if let Ok(k)=RegKey::predef(hive).open_subkey_with_flags(key,KEY_READ|view){
       if let Ok(v)=k.get_value::<String,_>(""){let p=PathBuf::from(v.trim_matches('"'));if local_exe(&p){return Some(p)}}
     }
   }
 }
 let root=PathBuf::from(std::env::var_os("SystemRoot")?);
 let p=root.join("System32").join(name);
 if local_exe(&p){return Some(p)}
 for p in [root.join("System32/WindowsPowerShell/v1.0").join(name),root.join("SysWOW64/WindowsPowerShell/v1.0").join(name)]{if local_exe(&p){return Some(p)}}
 None
}
// One bounded lookup, with known app locations first. No executable is launched.
#[cfg(windows)]
fn installed_paths(names:&BTreeSet<String>)->Result<BTreeMap<String,PathBuf>,String>{
 use std::{process::Command,os::windows::process::CommandExt};
 if names.is_empty(){return Ok(BTreeMap::new())}
 let root=std::env::var_os("SystemRoot").ok_or("SystemRoot missing")?;
 let exe=PathBuf::from(root).join("System32/WindowsPowerShell/v1.0/powershell.exe");
 let script=r#"[Console]::OutputEncoding=[System.Text.Encoding]::UTF8
$ErrorActionPreference='Stop'
$wanted=@{};foreach($n in (ConvertFrom-Json $env:CREE_ICON_NAMES)){$wanted[[string]$n]=$true}
$out=@{}
function Add-Candidate([string]$p) {
  if([string]::IsNullOrWhiteSpace($p)){return}
  $p=[Environment]::ExpandEnvironmentVariables($p.Trim().Trim('"'))
  if($p -notmatch '^[A-Za-z]:\\'){return}
  $n=[IO.Path]::GetFileName($p).ToLowerInvariant()
  if($wanted.ContainsKey($n) -and !$out.ContainsKey($n) -and [IO.File]::Exists($p)){$out[$n]=$p}
}
$local=$env:LOCALAPPDATA
$program=@($env:ProgramFiles,[Environment]::GetEnvironmentVariable('ProgramFiles(x86)'),(Join-Path $local 'Programs')) | Where-Object {$_}
foreach($root in $program){
  foreach($relative in @('Microsoft VS Code\Code.exe','Cursor\Cursor.exe','Android\Android Studio\bin\studio64.exe','Tencent\WeChat\WeChat.exe','Tencent\Weixin\Weixin.exe','PowerShell\7\pwsh.exe','Notepad++\notepad++.exe')){Add-Candidate (Join-Path $root $relative)}
  $jb=Join-Path $root 'JetBrains'
  Get-ChildItem -LiteralPath $jb -Directory -ErrorAction SilentlyContinue | ForEach-Object {foreach($n in @('datagrip64.exe','idea64.exe','pycharm64.exe','webstorm64.exe','clion64.exe','rider64.exe')){Add-Candidate (Join-Path $_.FullName ('bin\'+$n))}}
}
$toolbox=Join-Path $local 'JetBrains\Toolbox\apps'
foreach($n in @('datagrip64.exe','idea64.exe','pycharm64.exe','webstorm64.exe','clion64.exe','rider64.exe')){
 if($wanted.ContainsKey($n) -and !$out.ContainsKey($n)){Get-ChildItem -LiteralPath $toolbox -Filter $n -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 12 | ForEach-Object {Add-Candidate $_.FullName}}
}
try{
 $shell=New-Object -ComObject WScript.Shell
 foreach($folder in @([Environment]::GetFolderPath('Programs'),[Environment]::GetFolderPath('CommonPrograms'),[Environment]::GetFolderPath('DesktopDirectory'),[Environment]::GetFolderPath('CommonDesktopDirectory'))){
  if(!$folder){continue}
  Get-ChildItem -LiteralPath $folder -Filter '*.lnk' -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 2000 | ForEach-Object {try{Add-Candidate ($shell.CreateShortcut($_.FullName).TargetPath)}catch{}}
 }
}catch{}
$roots=@('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')
foreach($entry in (Get-ItemProperty -Path $roots -ErrorAction SilentlyContinue)){
 $icon=[string]$entry.DisplayIcon
 if($icon -match '^\s*"([^"]+\.exe)"(?:,[-]?\d+)?\s*$'){Add-Candidate $Matches[1]}
 elseif($icon -match '^\s*(.+?\.exe)(?:,[-]?\d+)?\s*$'){Add-Candidate $Matches[1]}
 $dir=[string]$entry.InstallLocation
 if($dir -match '^[A-Za-z]:\\'){foreach($n in $wanted.Keys){if(!$out.ContainsKey($n)){Add-Candidate (Join-Path $dir $n);Add-Candidate (Join-Path $dir ('bin\'+$n))}}}
}
if($wanted.ContainsKey('windowsterminal.exe') -and !$out.ContainsKey('windowsterminal.exe')){
 try{Get-AppxPackage -Name 'Microsoft.WindowsTerminal*' -ErrorAction SilentlyContinue | ForEach-Object {if($_.InstallLocation){Add-Candidate (Join-Path $_.InstallLocation 'WindowsTerminal.exe')}}}catch{}
}
foreach($n in $wanted.Keys){if(!$out.ContainsKey($n)){try{Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object {Add-Candidate $_.Source}}catch{}}}
ConvertTo-Json -InputObject $out -Compress"#;
 let json=serde_json::to_string(names).map_err(|e|e.to_string())?;
 let output=Command::new(exe).creation_flags(0x08000000).args(["-NoProfile","-NonInteractive","-Command",script]).env("CREE_ICON_NAMES",json).output().map_err(|e|e.to_string())?;
 if !output.status.success(){return Err(format!("图标路径扫描失败：{}",String::from_utf8_lossy(&output.stderr).chars().take(240).collect::<String>()))}
 let values:BTreeMap<String,PathBuf>=serde_json::from_slice(&output.stdout).map_err(|e|e.to_string())?;
 Ok(values.into_iter().filter(|(n,p)|names.contains(n)&&local_exe(p)&&p.file_name().is_some_and(|v|v.to_string_lossy().eq_ignore_ascii_case(n.as_str()))).collect())
}
#[tauri::command]
pub async fn app_icons(names:Vec<String>)->Result<BTreeMap<String,String>,String>{
 #[cfg(windows)] {tauri::async_runtime::spawn_blocking(move||{
   let names:BTreeSet<_>=names.into_iter().filter(|n|n.len()<=150&&n.ends_with(".exe")&&!n.contains(['/', '\\', ':','\0'])).take(50).collect();
   let sys=sysinfo::System::new_all();let mut paths=BTreeMap::new();
   for process in sys.processes().values(){if let Some(p)=process.exe(){
     if let Some(n)=p.file_name().and_then(|n|n.to_str()).map(str::to_lowercase){
       if names.contains(&n)&&local_exe(p){paths.entry(n).or_insert_with(||p.to_path_buf());}
     }
   }}
   for n in &names{if !paths.contains_key(n){if let Some(p)=registered(n){paths.insert(n.clone(),p);}}}
   let missing=names.into_iter().filter(|n|!paths.contains_key(n)).collect();
   match installed_paths(&missing){Ok(found)=>paths.extend(found),Err(e)=>eprintln!("{e}")}
   extract(paths)
 }).await.map_err(|e|e.to_string())?}
 #[cfg(not(windows))] {let _=names;Ok(BTreeMap::new())}
}
#[tauri::command]
pub async fn choose_exe_icon()->Result<Option<PickedApp>,String>{
 #[cfg(windows)] {
   let Some(file)=rfd::AsyncFileDialog::new().add_filter("Windows 应用",&["exe"]).pick_file().await else{return Ok(None)};
   let path=file.path().to_path_buf();
   if !local_exe(&path){return Err("请选择本地 EXE 文件".into())}
   let name=path.file_name().and_then(|n|n.to_str()).ok_or("文件名无效")?.to_lowercase();
   let picked=tauri::async_runtime::spawn_blocking(move||{
     let icon=extract(BTreeMap::from([(name.clone(),path)])).ok().and_then(|mut m|m.remove(&name));
     PickedApp{name,icon}
   }).await.map_err(|e|e.to_string())?;
   Ok(Some(picked))
 }
 #[cfg(not(windows))] {Ok(None)}
}

pub fn ci_icon_test()->Result<(),String>{
 #[cfg(windows)] {
   let path=PathBuf::from(std::env::var_os("SystemRoot").ok_or("SystemRoot missing")?).join("System32/notepad.exe");
   let result=extract(BTreeMap::from([("notepad.exe".to_string(),path)]))?;
   // Execute the complete PowerShell path scanner, including regex parsing.
   installed_paths(&BTreeSet::from(["cree-nonexistent-fixture.exe".into()]))?;
   if !result.contains_key("notepad.exe"){return Err("Windows icon extraction test failed".into())}
 }
 Ok(())
}
