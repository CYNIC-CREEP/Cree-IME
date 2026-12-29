//! Read-only, local component check. Never reads input buffers, paths in reports,
 //! or modifies/terminates a process. PE identity is not a full memory hash.
use serde::Serialize;
use std::{collections::BTreeSet,fs,io::Read,path::Path};

#[derive(Clone,Copy,PartialEq,Eq,Debug)]
struct Pe { machine:u16, stamp:u32, size:u32, checksum:u32 }
fn pe(b:&[u8])->Option<Pe>{
    fn u16at(b:&[u8],i:usize)->Option<u16>{Some(u16::from_le_bytes(b.get(i..i.checked_add(2)?)?.try_into().ok()?))}
    fn u32at(b:&[u8],i:usize)->Option<u32>{Some(u32::from_le_bytes(b.get(i..i.checked_add(4)?)?.try_into().ok()?))}
    if u16at(b,0)?!=0x5a4d{return None}
    let p=u32at(b,60)? as usize;
    if p<64||p>b.len().checked_sub(92)?||u32at(b,p)?!=0x4550{return None}
    let o=p+24;
    if !matches!(u16at(b,o)?,0x10b|0x20b){return None}
    Some(Pe{machine:u16at(b,p+4)?,stamp:u32at(b,p+8)?,size:u32at(b,o+56)?,checksum:u32at(b,o+64)?})
}
#[derive(Default,Serialize)]
pub struct Audit {
    pub disk_ok:bool, pub disk_issues:Vec<String>, pub legacy_issues:Vec<String>,
    pub compatible_only:bool,
    pub stale_apps:Vec<String>, pub matching_modules:u32, pub unreadable_modules:u32,
    pub inspected_processes:u32, pub unavailable_processes:u32, pub scan_complete:bool,
    pub access_denied:u32, pub snapshot_errors:u32, pub header_errors:u32,
}
impl Audit{
    pub fn exit_code(&self)->i32{
        if !self.disk_ok{5}else if !self.stale_apps.is_empty()||!self.legacy_issues.is_empty(){3}
        else if !self.scan_complete||self.unreadable_modules>0||self.unavailable_processes>0{4}else{0}
    }
}
#[cfg(windows)]
mod win{
    use super::*;
    use sha2::{Digest,Sha256};
    use std::{ffi::c_void,mem::{size_of,zeroed}};
    type Handle=isize;
    #[repr(C)] struct Proc { size:u32,usage:u32,pid:u32,heap:usize,module:u32,threads:u32,parent:u32,priority:i32,flags:u32,name:[u16;260] }
    #[repr(C)] struct Module { size:u32,module:u32,pid:u32,global:u32,process:u32,base:*mut u8,base_size:u32,handle:Handle,name:[u16;256],path:[u16;260] }
    #[link(name="kernel32")]
    extern "system"{
        fn CreateToolhelp32Snapshot(flags:u32,pid:u32)->Handle;
        fn Process32FirstW(h:Handle,p:*mut Proc)->i32;
        fn Process32NextW(h:Handle,p:*mut Proc)->i32;
        fn Module32FirstW(h:Handle,m:*mut Module)->i32;
        fn Module32NextW(h:Handle,m:*mut Module)->i32;
        fn ProcessIdToSessionId(pid:u32,session:*mut u32)->i32;
        fn GetCurrentProcessId()->u32;
        fn OpenProcess(access:u32,inherit:i32,pid:u32)->Handle;
        fn ReadProcessMemory(h:Handle,base:*const c_void,out:*mut c_void,n:usize,read:*mut usize)->i32;
        fn CloseHandle(h:Handle)->i32;
        fn GetLastError()->u32;
    }
    struct Owned(Handle);
    impl Drop for Owned{fn drop(&mut self){unsafe{CloseHandle(self.0);}}}
    fn wide(s:&[u16])->String{String::from_utf16_lossy(&s[..s.iter().position(|x|*x==0).unwrap_or(s.len())])}
    fn file_pe(p:&Path)->Option<Pe>{let mut f=fs::File::open(p).ok()?;let mut b=[0u8;4096];let n=f.read(&mut b).ok()?;pe(&b[..n])}
    fn hash(p:&Path)->Option<[u8;32]>{let mut f=fs::File::open(p).ok()?;let mut h=Sha256::new();let mut b=[0u8;65536];loop{let n=f.read(&mut b).ok()?;if n==0{break}h.update(&b[..n]);}Some(h.finalize().into())}
    // Informational only: the compatible group still counts as stale in
    // diagnostics, never as a current image. Require both the exact pinned
    // installed DLL and a released PE header from V0.41 through V0.44.0.
    // Ignore only the loader-relocated ImageBase. These fingerprints do not
    // authorize loading, replacing, closing, or removing a file or process.
    fn known_pair(slot:usize,disk:Option<[u8;32]>,header:&[u8])->bool{
        let (current,prior,base,width)=match slot {
            0=>("9b6497c8bbc1e5986f3ff200054cd94a60665372123afbacc4782de0a1dcd7ed",[
                "43e5e79b6c33ee447e345a8cd0bc3fdbcde4a3d9418ffd9c6f9a0baae3bdaa56",
                "d97a9f9d9e86c264e55712acb3016576cc56cd114a5adbce5f948eaefeef7248",
                "0ac39a177e68e4b98ddc5ff82dbec878189ddfb634b2aaa51f21209719f842ae",
                "6b60d66a08143c83a8afd097623a5284dd8bae65f7519d95e274aeaadacab225",
                "24b15814a77cc54190a73219380b36477cc2cd4c4374a014550e18b6356b73c2",
            ],48,8),
            1=>("8cc419dd7fa30942cc040582560172333801795e48927342b5a23d193307372e",[
                "9dba69f88d19f6ad9fb5469a6997cb252756815605d80b9337046f6fcc59c66d",
                "95dfd267cd75cdda0badc8af37f1ffeb665d48d27b44152ad9025a295c4c1106",
                "056b7dda202a52e935da0dc1adac020596e8e6238b85d06a09f816384e59e382",
                "4e4722933fd8b0bb2a7bef01bf0ce54c3608efc246bfb48950946a69a698340b",
                "0e88a11324b36bc883c261a15caec10835098edf57f8f04fa10e64941e427567",
            ],52,4),
            _=>return false,
        };
        let (Some(id),Some(raw))=(disk,header.get(..1024)) else{return false};
        if id.iter().map(|x|format!("{x:02x}")).collect::<String>()!=current{return false}
        let offset=u32::from_le_bytes(raw[60..64].try_into().unwrap()) as usize;
        if offset>raw.len()-base-width{return false}
        let mut normalized=[0u8;1024];
        normalized.copy_from_slice(raw);
        normalized[offset+base..offset+base+width].fill(0);
        prior.contains(&format!("{:x}",Sha256::digest(normalized)).as_str())
    }

    pub fn run()->Result<Audit,String>{
        if size_of::<usize>()!=8{return Err("需要 64 位管理端检查原生组件".into())}
        let exe=std::env::current_exe().map_err(|e|e.to_string())?;
        let root=exe.parent().ok_or("程序目录不可用")?;
        let windir=std::env::var_os("WINDIR").ok_or("Windows 目录不可用")?;
        let sys=std::path::PathBuf::from(windir);
        let mut result=Audit{disk_ok:true,..Default::default()};
        let mut expected=[None;4];
        let mut disk=[None;4];
        let mut all_compatible=true;
        for (i,(src,dir,dst,machine,required)) in [
            ("creex64.dll","System32","creeime.dll",0x8664,true),
            ("cree.dll","SysWOW64","creeime.dll",0x014c,true),
            ("creex64.ime","System32","creeime.ime",0x8664,false),
            ("cree.ime","SysWOW64","creeime.ime",0x014c,false)
        ].into_iter().enumerate(){
            let a=root.join(src);let b=sys.join(dir).join(dst);
            expected[i]=file_pe(&a).filter(|p|p.machine==machine);
            if !required && !b.exists(){continue}
            let ha=hash(&a);let hb=hash(&b);
            disk[i]=ha;
            if expected[i].is_none()||ha.is_none()||ha!=hb{
                let label=format!("{dir}/{dst}");
                if required{result.disk_ok=false;result.disk_issues.push(label)}
                else{result.legacy_issues.push(label)}
            }
        }
        let mut stale=BTreeSet::new();
        unsafe{
            let mut session=0;
            if ProcessIdToSessionId(GetCurrentProcessId(),&mut session)==0{return Ok(result)}
            let snap=CreateToolhelp32Snapshot(2,0);
            if snap == -1{return Ok(result)}
            let snap=Owned(snap);
            let mut p:Proc=zeroed();p.size=size_of::<Proc>() as u32;
            if Process32FirstW(snap.0,&mut p)==0{return Ok(result)}
            loop{
                let mut ps=0;
                if p.pid!=0 && ProcessIdToSessionId(p.pid,&mut ps)!=0 && ps==session{
                    let name=wide(&p.name);
                    let mut last_error=0;
                    let ms=(0..3).find_map(|_|{let h=CreateToolhelp32Snapshot(0x18,p.pid);if h == -1{last_error=GetLastError();None}else{Some(Owned(h))}});
                    if let Some(ms)=ms{
                        let mut m:Module=zeroed();m.size=size_of::<Module>() as u32;
                        if Module32FirstW(ms.0,&mut m)!=0{
                            result.inspected_processes+=1;
                            loop{
                                let module=wide(&m.name).to_ascii_lowercase();
                                let dll=module=="creeime.dll"||module.starts_with("creeime.dll.");
                                let ime=module=="creeime.ime"||module.starts_with("creeime.ime.");
                                if dll||ime{
                                    let h=OpenProcess(0x1010,0,p.pid);
                                    let mut b=[0u8;4096];let mut n=0;
                                    let identity=if h!=0{
                                        let h=Owned(h);
                                        if ReadProcessMemory(h.0,m.base.cast(),b.as_mut_ptr().cast(),b.len(),&mut n)!=0 && n<=b.len(){let parsed=pe(&b[..n]);if parsed.is_none(){result.header_errors+=1}parsed}else{if GetLastError()==5{result.access_denied+=1}else{result.header_errors+=1}None}
                                    }else{if GetLastError()==5{result.access_denied+=1}else{result.header_errors+=1}None};
                                    match identity{
                                        Some(id)=>{
                                            let index=match(id.machine,ime){(0x8664,false)=>Some(0),(0x014c,false)=>Some(1),(0x8664,true)=>Some(2),(0x014c,true)=>Some(3),_=>None};
                                            match index.and_then(|i|expected[i]){
                                                Some(e) if e==id=>result.matching_modules+=1,
                                                Some(_)=>{
                                                    all_compatible &= index.is_some_and(|i|known_pair(i,disk[i],&b[..n]));
                                                    stale.insert(name.clone());
                                                },
                                                None=>result.unreadable_modules+=1
                                            }
                                        }
                                        None=>result.unreadable_modules+=1
                                    }
                                }
                                if Module32NextW(ms.0,&mut m)==0{if GetLastError()!=18{result.unavailable_processes+=1;result.snapshot_errors+=1}break}
                            }
                        }else{result.unavailable_processes+=1;if GetLastError()==5{result.access_denied+=1}else{result.snapshot_errors+=1}}
                    }else{result.unavailable_processes+=1;if last_error==5{result.access_denied+=1}else{result.snapshot_errors+=1}}
                }
                if Process32NextW(snap.0,&mut p)==0{result.scan_complete=GetLastError()==18;break}
            }
        }
        result.compatible_only=result.disk_ok && result.legacy_issues.is_empty() &&
            !stale.is_empty() && all_compatible && result.scan_complete && result.unreadable_modules==0;
        result.stale_apps=stale.into_iter().collect();
        Ok(result)
    }
}
pub fn run()->Result<Audit,String>{
    #[cfg(windows)]{win::run()}
    #[cfg(not(windows))]{Err("仅支持 Windows".into())}
}
#[tauri::command]
pub async fn native_component_audit()->Result<Audit,String>{
    tauri::async_runtime::spawn_blocking(run).await.map_err(|e|e.to_string())?
}
pub fn cli()->i32{
    match run(){
        Ok(a)=>{
            if let Some(path)=std::env::args_os().nth(2){
                use std::io::Write;
                let output=serde_json::to_vec_pretty(&a).ok();
                if output.and_then(|b|fs::OpenOptions::new().write(true).create_new(true).open(path).ok().and_then(|mut f|f.write_all(&b).ok())).is_none(){return 4}
            }
            a.exit_code()
        }
        Err(_)=>4
    }
}
#[cfg(test)]
mod tests{
    use super::*;
    #[test]fn header_and_states(){
        let mut b=[0u8;256];b[..2].copy_from_slice(&0x5a4du16.to_le_bytes());b[60..64].copy_from_slice(&64u32.to_le_bytes());
        b[64..68].copy_from_slice(&0x4550u32.to_le_bytes());b[68..70].copy_from_slice(&0x8664u16.to_le_bytes());b[88..90].copy_from_slice(&0x20bu16.to_le_bytes());
        let first=pe(&b).unwrap();b[72]=1;assert_ne!(first,pe(&b).unwrap());assert!(pe(&b[..80]).is_none());
        let mut a=Audit{disk_ok:true,scan_complete:true,..Default::default()};assert_eq!(a.exit_code(),0);
        a.unavailable_processes=1;assert_eq!(a.exit_code(),4);a.stale_apps.push("fixture.exe".into());assert_eq!(a.exit_code(),3);
        a.compatible_only=true;assert_eq!(a.exit_code(),3);a.disk_ok=false;assert_eq!(a.exit_code(),5);
    }
}
