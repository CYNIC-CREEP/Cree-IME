//! One opt-in, local diagnostic. Keep app names and user paths out of exports.
use crate::{native_audit,platform,settings,window_trace};
use std::{fs,io::Write,path::{Path,PathBuf},sync::{Mutex,atomic::{AtomicBool,Ordering}},time::{Duration,Instant}};
use tauri::Manager;

static RUNNING:AtomicBool=AtomicBool::new(false);
static FINISH:AtomicBool=AtomicBool::new(false);
static LAST:Mutex<Option<PathBuf>>=Mutex::new(None);

fn summary(a:&native_audit::Audit)->String {
    format!("disk_ok={}\nscan_complete={}\nstale_apps={}\nlegacy_issues={}\nchecked={}\nmatching={}\nunreadable={}\nunavailable={}\naccess_denied={}\nsnapshot_errors={}\nheader_errors={}",
        a.disk_ok,a.scan_complete,a.stale_apps.len(),a.legacy_issues.len(),a.inspected_processes,a.matching_modules,
        a.unreadable_modules,a.unavailable_processes,a.access_denied,a.snapshot_errors,a.header_errors)
}
fn save(root:&Path,report:&str)->Result<PathBuf,String>{
    let dir=root.join("Cree IME").join("诊断报告");
    fs::create_dir_all(&dir).map_err(|_|"无法创建报告目录，请检查文档目录的写入权限")?;
    let stamp=std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_err(|_|"系统时间异常")?.as_millis();
    let path=dir.join(format!("Cree-IME-{stamp}.txt"));
    let mut tmp=tempfile::NamedTempFile::new_in(&dir).map_err(|_|"无法新建报告，请检查目录权限")?;
    tmp.write_all(report.as_bytes()).and_then(|_|tmp.as_file().sync_all()).map_err(|_|"写入报告失败，请检查磁盘空间")?;
    tmp.persist_noclobber(&path).map_err(|_|"保存报告失败，请重试")?;
    Ok(path)
}
fn collect(root:&Path,limit:Duration)->Result<PathBuf,String>{
    let sampled=window_trace::start_window_trace().is_ok();
    let start=Instant::now();
    let health=settings::health_report().unwrap_or_else(|_|"health_check=unavailable".into());
    let audit=native_audit::run().map(|a|summary(&a)).unwrap_or_else(|_|"components=unavailable".into());
    let mut window="capture=unavailable".to_string();
    if sampled {
        while start.elapsed()<limit && !FINISH.load(Ordering::Acquire) {
            std::thread::sleep(Duration::from_millis(100));
        }
        if let Ok(stats)=window_trace::stop_window_trace(){
            let coverage=if stats.tsf_events>0 && stats.shows>0 {"observed"} else {"incomplete"};
            window=format!("capture={coverage}\n{}",window_trace::report_text().unwrap_or_default());
        }
    }
    let performance=crate::habits::performance_summary();
    save(root,&format!("{health}\n\n[service performance]\n{performance}\n[components]\n{audit}\n\n[window]\n{window}\n"))
}
#[tauri::command]
pub async fn run_diagnostics(app:tauri::AppHandle)->Result<String,String>{
    let root=app.path().document_dir().map_err(|_|"找不到文档目录")?;
    if RUNNING.swap(true,Ordering::AcqRel){return Err("诊断正在运行".into())}
    FINISH.store(false,Ordering::Release);
    let result=tauri::async_runtime::spawn_blocking(move||collect(&root,Duration::from_secs(30))).await;
    RUNNING.store(false,Ordering::Release);
    let path=result.map_err(|_|"诊断任务中断，请重试")??;
    *LAST.lock().map_err(|_|"报告状态不可用")?=Some(path.clone());
    Ok(path.display().to_string())
}
#[tauri::command]
pub fn finish_diagnostics(){
    FINISH.store(true,Ordering::Release);
}
fn last()->Result<PathBuf,String>{
    let path=LAST.lock().map_err(|_|"报告状态不可用")?.clone().ok_or("请先生成报告")?;
    if !fs::symlink_metadata(&path).map(|m|m.is_file()).unwrap_or(false){return Err("报告已移动或删除，请重新诊断".into())}
    Ok(path)
}
#[tauri::command]
pub fn open_report_dir(habits:Option<bool>)->Result<(),String>{
    let path=if habits.unwrap_or(false){crate::habits::last()?}else{last()?};
    platform::open_folder(path.parent().ok_or("找不到报告目录")?)
}
#[cfg(windows)]
fn copy_file(hwnd:isize,file:&Path)->Result<(),String>{
    use std::os::windows::ffi::OsStrExt;
    #[link(name="user32")]
    extern "system" {
        fn OpenClipboard(hwnd:isize)->i32;
        fn EmptyClipboard()->i32;
        fn SetClipboardData(format:u32,mem:isize)->isize;
        fn CloseClipboard()->i32;
    }
    #[link(name="kernel32")]
    extern "system"{
        fn GlobalAlloc(flags:u32,bytes:usize)->isize;
        fn GlobalLock(handle:isize)->*mut u8;
        fn GlobalUnlock(handle:isize)->i32;
        fn GlobalFree(handle:isize)->isize;
    }
    // CF_HDROP holds a DROPFILES header and a double-NUL UTF-16 file list.
    let mut bytes=Vec::new();
    for word in [20u32,0,0,0,1]{bytes.extend_from_slice(&word.to_le_bytes())}
    for c in file.as_os_str().encode_wide().chain([0,0]) { bytes.extend_from_slice(&c.to_le_bytes()) }
    unsafe {
        let mem=GlobalAlloc(2,bytes.len());
        if mem==0{return Err("无法分配剪贴板内存".into())}
        let data=GlobalLock(mem);
        if data.is_null(){GlobalFree(mem);return Err("无法写入剪贴板".into())}
        std::ptr::copy_nonoverlapping(bytes.as_ptr(),data,bytes.len());
        GlobalUnlock(mem);
        if OpenClipboard(hwnd)==0 {GlobalFree(mem);return Err("剪贴板正被占用，请重试".into())}
        let copied=EmptyClipboard()!=0 && SetClipboardData(15,mem)!=0;
        CloseClipboard();
        if !copied{GlobalFree(mem);return Err("复制文件失败，请打开文件夹手动复制".into())}
    }
    Ok(())
}
#[tauri::command]
pub fn copy_report_file(window:tauri::WebviewWindow,habits:Option<bool>)->Result<(),String>{
    #[cfg(windows)]{
        let handle=window.hwnd().map_err(|_|"无法访问设置窗口")?;
        let path=if habits.unwrap_or(false){crate::habits::last()?}else{last()?};
        copy_file(handle.0 as isize,&path)
    }
    #[cfg(not(windows))]{let _=window;Err("仅支持 Windows".into())}
}

#[cfg(windows)]
pub fn ci_smoke()->Result<(),String>{
    use std::os::windows::ffi::OsStringExt;
    #[link(name="user32")]
    extern "system" {
        fn CreateWindowExW(ex:u32,class:*const u16,title:*const u16,style:u32,x:i32,y:i32,w:i32,h:i32,parent:isize,menu:isize,instance:isize,param:usize)->isize;
        fn DestroyWindow(h:isize)->i32;
        fn OpenClipboard(hwnd:isize)->i32;
        fn GetClipboardData(format:u32)->isize;
        fn CloseClipboard()->i32;
    }
    #[link(name="shell32")]
    extern "system" { fn DragQueryFileW(drop:isize,index:u32,buf:*mut u16,len:u32)->u32; }
    let temp=tempfile::tempdir().map_err(|e|e.to_string())?;
    let report=collect(&temp.path().join("中文 文件"),Duration::from_millis(550))?;
    let text=fs::read_to_string(&report).map_err(|e|e.to_string())?;
    if !text.contains("compiled_config_verified=true") || !text.contains("[components]") ||
       !text.contains("[window]") || !text.contains("window trace") || text.contains("capture=unavailable") {
        return Err("incomplete report".into())
    }
    let class:Vec<u16>="STATIC\0".encode_utf16().collect();
    let hwnd=unsafe{CreateWindowExW(0,class.as_ptr(),std::ptr::null(),0,0,0,0,0,0,0,0,0)};
    if hwnd==0{return Err("clipboard test window".into())}
    copy_file(hwnd,&report)?;
    let mut path=[0u16;32768];
    let n=unsafe{
        if OpenClipboard(hwnd)==0{return Err("clipboard read".into())}
        let drop=GetClipboardData(15);
        let result=if drop==0{0}else{DragQueryFileW(drop,0,path.as_mut_ptr(),path.len() as u32)};
        CloseClipboard();
        DestroyWindow(hwnd);
        result
    };
    if n==0 || PathBuf::from(std::ffi::OsString::from_wide(&path[..n as usize]))!=report {
        return Err("CF_HDROP file mismatch".into())
    }
    Ok(())
}

#[cfg(test)]
mod tests{
    use super::*;
    #[test]
    fn private_report_and_paths(){
        let mut a=native_audit::Audit::default();
        a.stale_apps.push("sensitive.exe".into());
        a.access_denied=8;
        let text=summary(&a);
        assert!(text.contains("access_denied=8") && text.contains("stale_apps=1") && !text.contains("sensitive"));
        let temp=tempfile::tempdir().unwrap();
        let report=save(&temp.path().join("中文 目录"),&text).unwrap();
        assert_eq!(fs::read_to_string(report).unwrap(),text);
    }
}
