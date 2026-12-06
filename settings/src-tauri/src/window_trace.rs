//! Explicit, bounded diagnostic sampling of actual marked candidate windows.
use serde::Serialize;
use std::{collections::BTreeMap,io::Write,sync::Mutex,time::{Duration,Instant}};
#[derive(Clone,Default,Serialize)]
pub struct TraceStatus{running:bool,samples:u32,moves:u32,resizes:u32,shows:u32,hides:u32}
#[derive(Clone,Copy,PartialEq,Eq)]
struct Geometry{x:i32,y:i32,w:i32,h:i32}
struct Trace{status:TraceStatus,rows:Vec<String>}
static TRACE:Mutex<Trace>=Mutex::new(Trace{status:TraceStatus{running:false,samples:0,moves:0,resizes:0,shows:0,hides:0},rows:Vec::new()});
#[cfg(windows)]
fn windows()->BTreeMap<isize,Geometry>{
    #[repr(C)] struct Rect{left:i32,top:i32,right:i32,bottom:i32}
    #[link(name="user32")]
    extern "system"{
        fn EnumWindows(callback:unsafe extern "system" fn(isize,isize)->i32,data:isize)->i32;
        fn IsWindowVisible(window:isize)->i32;
        fn GetPropW(window:isize,key:*const u16)->isize;
        fn GetWindowRect(window:isize,rect:*mut Rect)->i32;
        fn SetThreadDpiAwarenessContext(context:isize)->isize;
    }
    unsafe extern "system" fn collect(hwnd:isize,data:isize)->i32{
        let out=&mut *(data as *mut BTreeMap<isize,Geometry>);
        if out.len()>=32{return 0}
        // No title or process identity is queried. Marked Cree windows only.
        let name:[u16;24]=[67,114,101,101,73,77,69,46,67,97,110,100,105,100,97,116,101,87,105,110,100,111,119,0];
        if IsWindowVisible(hwnd)==0||GetPropW(hwnd,name.as_ptr())!=1{return 1}
        let mut r=Rect{left:0,top:0,right:0,bottom:0};
        if GetWindowRect(hwnd,&mut r)!=0{
            let w=r.right.saturating_sub(r.left);let h=r.bottom.saturating_sub(r.top);
            if w>0&&h>0{out.insert(hwnd,Geometry{x:r.left,y:r.top,w,h});}
        }
        1
    }
    let mut out=BTreeMap::new();
    unsafe{
        let old=SetThreadDpiAwarenessContext(-4);
        EnumWindows(collect,&mut out as *mut _ as isize);
        if old!=0{SetThreadDpiAwarenessContext(old);}
    }
    out
}
#[cfg(not(windows))]
fn windows()->BTreeMap<isize,Geometry>{BTreeMap::new()}
fn sample(){
    let start=Instant::now();
    let mut previous:BTreeMap<isize,Geometry>=BTreeMap::new();
    let mut ids:BTreeMap<isize,u32>=BTreeMap::new();
    loop{
        let current=windows();
        let mut trace=match TRACE.lock(){Ok(v)=>v,Err(_)=>return};
        if !trace.status.running||start.elapsed()>=Duration::from_secs(30)||trace.rows.len()>=12000{
            trace.status.running=false;break
        }
        trace.status.samples+=1;
        let ms=start.elapsed().as_millis();
        for (&hwnd,g) in &current{
            let next=ids.len() as u32+1;
            let id=*ids.entry(hwnd).or_insert(next);
            let event=match previous.get(&hwnd){
                None=>{trace.status.shows+=1;"show"}
                Some(p)=>{
                    if p==g{continue}
                    if p.x!=g.x||p.y!=g.y{trace.status.moves+=1}
                    if p.w!=g.w||p.h!=g.h{trace.status.resizes+=1}
                    "change"
                }
            };
            trace.rows.push(format!("{ms},{id},{event},{},{},{},{}",g.x,g.y,g.w,g.h));
        }
        for hwnd in previous.keys().filter(|k|!current.contains_key(*k)){
            trace.status.hides+=1;
            trace.rows.push(format!("{ms},{},hide,,,,",ids[hwnd]));
        }
        previous=current;
        drop(trace);
        std::thread::sleep(Duration::from_millis(16));
    }
}
// Worker lifetime is explicitly joined before a new recording can start.
static WORKER:Mutex<Option<std::thread::JoinHandle<()>>>=Mutex::new(None);
#[tauri::command]
pub fn start_window_trace()->Result<TraceStatus,String>{
    let mut worker=WORKER.lock().map_err(|e|e.to_string())?;
    {
        let trace=TRACE.lock().map_err(|e|e.to_string())?;
        if trace.status.running{return Ok(trace.status.clone())}
    }
    if let Some(old)=worker.take(){let _=old.join();}
    let mut trace=TRACE.lock().map_err(|e|e.to_string())?;
    trace.rows.clear();trace.status=TraceStatus{running:true,..Default::default()};
    match std::thread::Builder::new().name("cree-window-trace".into()).spawn(sample){
        Ok(handle)=>*worker=Some(handle),
        Err(e)=>{trace.status.running=false;return Err(e.to_string())}
    }
    Ok(trace.status.clone())
}
#[tauri::command]
pub fn stop_window_trace()->Result<TraceStatus,String>{
    let mut worker=WORKER.lock().map_err(|e|e.to_string())?;
    let result={let mut trace=TRACE.lock().map_err(|e|e.to_string())?;trace.status.running=false;trace.status.clone()};
    if let Some(old)=worker.take(){let _=old.join();}
    Ok(result)
}
#[tauri::command]
pub fn window_trace_status()->Result<TraceStatus,String>{Ok(TRACE.lock().map_err(|e|e.to_string())?.status.clone())}
#[tauri::command]
pub async fn export_window_trace()->Result<bool,String>{
    let report={
        let trace=TRACE.lock().map_err(|e|e.to_string())?;
        if trace.status.running||trace.status.samples==0{return Err("请先结束诊断".into())}
        let status=serde_json::to_string(&trace.status).map_err(|e|e.to_string())?;
        format!("Cree IME window sampling (approx. 16ms; not every frame)\n{status}\nms,window,event,x,y,width,height\n{}\n",trace.rows.join("\n"))
    };
    #[cfg(windows)]{
        let Some(file)=rfd::AsyncFileDialog::new().set_file_name("Cree-IME-window-trace.txt").save_file().await else{return Ok(false)};
        let mut out=std::fs::OpenOptions::new().create_new(true).write(true).open(file.path()).map_err(|e|e.to_string())?;
        out.write_all(report.as_bytes()).map_err(|e|e.to_string())?;Ok(true)
    }
    #[cfg(not(windows))]{let _=report;Err("仅支持 Windows".into())}
}
