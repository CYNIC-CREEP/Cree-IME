//! Explicit, bounded diagnostic sampling of actual marked candidate windows.
use serde::Serialize;
use std::{collections::BTreeMap,io::Write,sync::Mutex,time::{Duration,Instant}};
#[derive(Clone,Default,Serialize)]
pub struct TraceStatus{running:bool,samples:u32,moves:u32,resizes:u32,shows:u32,hides:u32,native_events:u32,tsf_events:u32,server_events:u32}
#[derive(Clone,Copy,PartialEq,Eq)]
struct Geometry{x:i32,y:i32,w:i32,h:i32}
struct Trace{status:TraceStatus,rows:Vec<String>,native_rows:Vec<String>}
static TRACE:Mutex<Trace>=Mutex::new(Trace{status:TraceStatus{running:false,samples:0,moves:0,resizes:0,shows:0,hides:0,native_events:0,tsf_events:0,server_events:0},rows:Vec::new(),native_rows:Vec::new()});
// The fixed layout matches CreeNativeWindowTrace.h, including 32-bit TSF.
#[cfg(windows)]
mod native_capture {
    use std::sync::atomic::{AtomicI32,Ordering};
    const CAPACITY:usize=8192;
    const HEADER:usize=4;
    const FIELDS:usize=9;
    const SIZE:usize=(HEADER+CAPACITY*FIELDS)*4;
    const MAGIC:i32=0x43525728;
    const FILE_MAP_WRITE:u32=2;
    #[link(name="kernel32")]
    extern "system"{
        fn CreateFileMappingW(file:isize,attributes:*const core::ffi::c_void,protect:u32,high:u32,low:u32,name:*const u16)->isize;
        fn MapViewOfFile(map:isize,access:u32,high:u32,low:u32,bytes:usize)->*mut core::ffi::c_void;
        fn UnmapViewOfFile(view:*const core::ffi::c_void)->i32;
        fn CloseHandle(handle:isize)->i32;
        fn GetLastError()->u32;
        fn GetTickCount()->u32;
    }
    // Exclusive ownership of the OS view; cross-process fields accessed only
    // through aligned atomic words, matching Windows Interlocked operations.
    pub struct Capture{handle:isize,address:usize}
    impl Capture {
        pub fn create()->Result<Self,String>{
            let name:Vec<u16>="Local\\CreeIME.WindowTrace.v028\0".encode_utf16().collect();
            unsafe{
                let handle=CreateFileMappingW(-1,core::ptr::null(),4,0,SIZE as u32,name.as_ptr());
                let last=GetLastError();
                if handle==0{return Err(format!("原生诊断初始化失败 ({last})"))}
                if last==183{CloseHandle(handle);return Err("已有原生诊断，请停止后重新开始".into())}
                let view=MapViewOfFile(handle,FILE_MAP_WRITE,0,0,SIZE);
                if view.is_null(){CloseHandle(handle);return Err("无法映射原生诊断缓冲区".into())}
                let capture=Self{handle,address:view as usize};
                capture.word(0).store(MAGIC,Ordering::Release);
                capture.word(2).store(GetTickCount() as i32,Ordering::Release);
                capture.word(1).store(1,Ordering::Release);
                Ok(capture)
            }
        }
        fn word(&self,index:usize)->&AtomicI32{
            assert!(index<HEADER+CAPACITY*FIELDS);
            unsafe{&*((self.address as *const AtomicI32).add(index))}
        }
        pub fn counts(&self)->(u32,u32,u32){
            let count=self.word(3).load(Ordering::Acquire).clamp(0,CAPACITY as i32) as usize;
            let (mut total,mut tsf,mut server)=(0,0,0);
            for i in 0..count{
                let off=HEADER+i*FIELDS;
                if self.word(off).load(Ordering::Acquire)!=1{continue}
                let event=self.word(off+2).load(Ordering::Relaxed);
                if !(1..=17).contains(&event){continue}
                total+=1;
                if event==12{tsf+=1}
                if event==13{server+=1}
            }
            (total,tsf,server)
        }
        pub fn finish(&self)->Vec<String>{
            self.word(1).store(0,Ordering::Release);
            let count=self.word(3).load(Ordering::Acquire).clamp(0,CAPACITY as i32) as usize;
            let mut rows=Vec::with_capacity(count);
            for i in 0..count{
                let off=HEADER+i*FIELDS;
                if self.word(off).load(Ordering::Acquire)!=1{continue}
                let mut values=[0i32;8];
                for (j,v) in values.iter_mut().enumerate(){*v=self.word(off+1+j).load(Ordering::Relaxed)}
                if !(0..30000).contains(&values[0])||!(1..=17).contains(&values[1]){continue}
                rows.push(values.iter().map(i32::to_string).collect::<Vec<_>>().join(","));
            }
            rows
        }
    }
    impl Drop for Capture{
        fn drop(&mut self){
            self.word(1).store(0,Ordering::Release);
            unsafe{UnmapViewOfFile(self.address as *const core::ffi::c_void);CloseHandle(self.handle);}
        }
    }
}
#[cfg(windows)]
use native_capture::Capture;
#[cfg(not(windows))]
struct Capture;
#[cfg(not(windows))]
impl Capture{
    fn create()->Result<Self,String>{Err("仅支持 Windows".into())}
    fn counts(&self)->(u32,u32,u32){(0,0,0)}
    fn finish(&self)->Vec<String>{Vec::new()}
}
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
fn sample(capture:Capture){
    let start=Instant::now();
    let mut last_counts=Instant::now();
    let mut previous:BTreeMap<isize,Geometry>=BTreeMap::new();
    let mut ids:BTreeMap<isize,u32>=BTreeMap::new();
    loop{
        let current=windows();
        let mut trace=match TRACE.lock(){Ok(v)=>v,Err(_)=>return};
        if !trace.status.running||start.elapsed()>=Duration::from_secs(30)||trace.rows.len()>=12000{
            trace.status.running=false;
            trace.native_rows=capture.finish();
            trace.status.native_events=trace.native_rows.len() as u32;
            trace.status.tsf_events=trace.native_rows.iter().filter(|r|r.split(',').nth(1)==Some("12")).count() as u32;
            trace.status.server_events=trace.native_rows.iter().filter(|r|r.split(',').nth(1)==Some("13")).count() as u32;
            break
        }
        if last_counts.elapsed()>=Duration::from_millis(250){
            let (total,tsf,server)=capture.counts();
            trace.status.native_events=total;trace.status.tsf_events=tsf;trace.status.server_events=server;
            last_counts=Instant::now();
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
    let capture=Capture::create()?;
    trace.rows.clear();trace.native_rows.clear();trace.status=TraceStatus{running:true,..Default::default()};
    match std::thread::Builder::new().name("cree-window-trace".into()).spawn(move||sample(capture)){
        Ok(handle)=>*worker=Some(handle),
        Err(e)=>{trace.status.running=false;return Err(e.to_string())}
    }
    Ok(trace.status.clone())
}
#[tauri::command]
pub fn stop_window_trace()->Result<TraceStatus,String>{
    let mut worker=WORKER.lock().map_err(|e|e.to_string())?;
    {let mut trace=TRACE.lock().map_err(|e|e.to_string())?;trace.status.running=false;}
    if let Some(old)=worker.take(){let _=old.join();}
    window_trace_status()
}
#[tauri::command]
pub fn window_trace_status()->Result<TraceStatus,String>{Ok(TRACE.lock().map_err(|e|e.to_string())?.status.clone())}
#[tauri::command]
pub async fn export_window_trace()->Result<bool,String>{
    let report={
        let trace=TRACE.lock().map_err(|e|e.to_string())?;
        if trace.status.running||trace.status.samples==0{return Err("请先结束诊断".into())}
        let status=serde_json::to_string(&trace.status).map_err(|e|e.to_string())?;
        format!("Cree IME V0.35 window trace\n{status}\n[external sampling: approx. 16ms, may miss windows]\nms,window,event,x,y,width,height\n{}\n[native events: source timestamps, bounded 8192 records]\n1=raw_sync 2=raw_async 3=accepted 4=suppressed 5=frame_request 6=visible 7=hidden 8=first_deferred 9=miss 10=host_ui 11=actual_frame 12=tsf_key_path 13=server_key_path 14=phase_duration 15=server_hidden_anchor_staged 16=d2d_text_pass 17=d2d_text_skipped\nphase_duration: a=phase b=duration_us; 1=echo_ipc 2=key_ipc 3=position_ipc 4=edit_queue_age 5=edit_apply 6=GetTextExt 7=inline_write 8=panel_refresh 9=panel_paint 10=rime_key 11=server_response 12=edit_request. Durations overlap; do not sum them.\nms,event,a,b,c,d,extra,result\nraw/anchor events: a,b,c,d=left,top,right,bottom; extra=clipped or safe-view; result=HRESULT for raw. Frame events: a,b,c,d=x,y,width,height; extra=DPI; result=Win32 success. Host UI extra=1 if Cree owns UI, 0 if host owns UI. Key-path events record only execution, not keys or text. V0.32+ server key-path a=client revision (0 unknown/older), b=server revision (35 for V0.35); reported revision is diagnostic, not an authentication or compatibility gate. No native events means no native capture, not proof of no jitter; V0.27 DLLs use a different mapping.\n{}\n",trace.rows.join("\n"),trace.native_rows.join("\n"))
    };
    #[cfg(windows)]{
        let Some(file)=rfd::AsyncFileDialog::new().set_file_name("Cree-IME-window-trace.txt").save_file().await else{return Ok(false)};
        let mut out=std::fs::OpenOptions::new().create_new(true).write(true).open(file.path()).map_err(|e|e.to_string())?;
        out.write_all(report.as_bytes()).map_err(|e|e.to_string())?;Ok(true)
    }
    #[cfg(not(windows))]{let _=report;Err("仅支持 Windows".into())}
}
