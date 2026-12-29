//! Settings-side, explicit service restart. Never stop a process by name or
//! force an exit. Existing TSF clients reconnect through their ordinary path.
use std::{
    ffi::OsString,
    fs::OpenOptions,
    os::windows::{
        ffi::OsStringExt,
        fs::OpenOptionsExt,
        io::{AsRawHandle, FromRawHandle, OwnedHandle, RawHandle},
        process::CommandExt,
    },
    path::Path,
    process::{Child, Command},
    thread::sleep,
    time::{Duration, Instant},
};

#[link(name = "kernel32")]
extern "system" {
    fn CreateMutexW(attrs: *const std::ffi::c_void, owner: i32, name: *const u16) -> isize;
    fn OpenMutexW(access: u32, inherit: i32, name: *const u16) -> isize;
    fn GetNamedPipeServerProcessId(pipe: RawHandle, pid: *mut u32) -> i32;
    fn ProcessIdToSessionId(pid: u32, session: *mut u32) -> i32;
    fn OpenProcess(access: u32, inherit: i32, pid: u32) -> isize;
    fn QueryFullProcessImageNameW(
        process: RawHandle,
        flags: u32,
        buf: *mut u16,
        n: *mut u32,
    ) -> i32;
    fn GetExitCodeProcess(process: RawHandle, status: *mut u32) -> i32;
}

#[link(name = "advapi32")]
extern "system" {
    fn GetUserNameW(name: *mut u16, n: *mut u32) -> i32;
}

const TICK: Duration = Duration::from_millis(50);
const EXCLUSIVE: &str = "CreeIMEDeployerExclusiveMutex";

fn gate(name: &str) -> Result<OwnedHandle, String> {
    let key: Vec<u16> = name.encode_utf16().chain([0]).collect();
    let mutex = unsafe { CreateMutexW(std::ptr::null(), 0, key.as_ptr()) } as RawHandle;
    let existing = std::io::Error::last_os_error().raw_os_error() == Some(183);
    if mutex.is_null() {
        return Err("无法取得配置更新权限，请稍后重试".into());
    }
    let handle = unsafe { OwnedHandle::from_raw_handle(mutex) };
    if existing || crate::upgrade_guard::installing() {
        return Err("正在更新输入法，请稍后重试".into());
    }
    Ok(handle)
}

pub fn begin_apply() -> Result<OwnedHandle, String> {
    gate("CreeIMESettingsApplying")
}

fn instance_exists(user: &str) -> bool {
    let key: Vec<u16> = format!("(CreeIME)ServerInstance-{user}\0")
        .encode_utf16()
        .collect();
    let h = unsafe { OpenMutexW(0x0010_0000, 0, key.as_ptr()) } as RawHandle;
    if h.is_null() {
        return std::io::Error::last_os_error().raw_os_error() != Some(2);
    }
    drop(unsafe { OwnedHandle::from_raw_handle(h) });
    true
}

fn session(pid: u32) -> Result<u32, String> {
    let mut id = 0;
    if unsafe { ProcessIdToSessionId(pid, &mut id) } == 0 {
        return Err("无法确认输入服务的桌面会话".into());
    }
    Ok(id)
}

struct Server {
    process: OwnedHandle,
}

impl Server {
    fn running(&self) -> Result<bool, String> {
        let mut status = 0;
        if unsafe { GetExitCodeProcess(self.process.as_raw_handle(), &mut status) } == 0 {
            return Err("无法确认原输入服务是否退出".into());
        }
        Ok(status == 259) // STILL_ACTIVE
    }
}

// Identify the actual per-user IPC endpoint, not other users' instances or
// transient /ready and /quit processes. No input messages are sent or read.
fn current(exe: &Path, user: &str) -> Result<Option<Server>, String> {
    let pipe_name = format!(r"\\.\pipe\{user}\CreeIMENamedPipe");
    let until = Instant::now() + Duration::from_secs(5);
    let pipe = loop {
        match OpenOptions::new()
            .read(true)
            .write(true)
            .share_mode(0)
            .security_qos_flags(0x10000) // SECURITY_IDENTIFICATION
            .open(&pipe_name)
        {
            Ok(p) => break p,
            Err(e) if e.raw_os_error() == Some(2) && !instance_exists(user) => return Ok(None),
            Err(e) if matches!(e.raw_os_error(), Some(2 | 231)) && Instant::now() < until => {
                sleep(TICK)
            }
            Err(_) => return Err("输入服务暂时不可用，请稍后重试".into()),
        }
    };
    let mut pid = 0;
    if unsafe { GetNamedPipeServerProcessId(pipe.as_raw_handle(), &mut pid) } == 0
        || pid == 0
        || session(pid)? != session(std::process::id())?
    {
        return Err("无法确认当前会话的输入服务".into());
    }
    // PROCESS_QUERY_LIMITED_INFORMATION also works for ordinary settings
    // talking to a higher-integrity, same-account server after installation.
    let h = unsafe { OpenProcess(0x1000, 0, pid) } as RawHandle;
    if h.is_null() {
        return Err("无法确认输入服务的安装位置".into());
    }
    let process = unsafe { OwnedHandle::from_raw_handle(h) };
    let mut image = vec![0u16; 32768];
    let mut n = image.len() as u32;
    if unsafe { QueryFullProcessImageNameW(h, 0, image.as_mut_ptr(), &mut n) } == 0
        || !OsString::from_wide(&image[..n as usize]).eq_ignore_ascii_case(exe.as_os_str())
    {
        return Err("输入服务的安装位置不匹配".into());
    }
    Ok(Some(Server { process }))
}

fn start(exe: &Path, arg: &str) -> Result<Child, String> {
    Command::new(exe)
        .arg(arg)
        .creation_flags(0x0800_0000)
        .spawn()
        .map_err(|e| format!("输入服务命令启动失败（{arg}）：{e}"))
}

fn command(exe: &Path, arg: &str, seconds: u64) -> Result<(), String> {
    let mut child = start(exe, arg)?;
    let until = Instant::now() + Duration::from_secs(seconds);
    loop {
        match child.try_wait().map_err(|e| e.to_string())? {
            Some(status) if status.success() => return Ok(()),
            Some(status) => return Err(format!("输入服务命令失败（{arg}，{status}）")),
            None if Instant::now() < until => sleep(TICK),
            None => return Err(format!("等待输入服务超时（{arg}），请稍后重试")),
        }
    }
}

fn ensure_ready(exe: &Path, user: &str) -> Result<(), String> {
    // /ensure starts only a missing instance. /ready creates a real session
    // and validates its schema and enabled state rather than checking a PID.
    let _instance = start(exe, "/ensure")?;
    command(exe, "/ready", 55)?;
    let server = current(exe, user)?.ok_or("输入服务未运行")?;
    if !server.running()? {
        return Err("输入服务启动后已退出".into());
    }
    Ok(())
}

pub fn restart(root: &Path) -> Result<(), String> {
    // Only take this gate after the deployer releases it. It prevents a TSF
    // reconnect from launching a competing instance in the stop/start gap.
    let _exclusive = gate(EXCLUSIVE)?;
    let exe = root.join("CreeIMEServer.exe");
    let mut name = [0u16; 257];
    let mut n = name.len() as u32;
    if unsafe { GetUserNameW(name.as_mut_ptr(), &mut n) } == 0 || n <= 1 || n as usize > name.len()
    {
        return Err("无法确认输入服务账户".into());
    }
    let user = String::from_utf16(&name[..n as usize - 1]).map_err(|_| "无法读取输入服务账户")?;
    if let Some(old) = current(&exe, &user)? {
        // The quit helper may exit before the old service drains its IPC
        // workers. Hold the original process handle across the check.
        if let Err(reason) = command(&exe, "/quit", 12) {
            // The shutdown request can have succeeded before a client-side
            // error. Recover the service if the original has already exited.
            if old.running()? {
                return Err(reason);
            }
        }
        let until = Instant::now() + Duration::from_secs(25);
        while old.running()? {
            if Instant::now() >= until {
                return Err("旧输入服务仍在退出，请稍后重试".into());
            }
            sleep(TICK);
        }
        drop(old);
    }
    match ensure_ready(&exe, &user) {
        // Retry only a missing instance. Never issue /quit again on this path.
        Err(_) if !instance_exists(&user) => ensure_ready(&exe, &user),
        result => result,
    }
}
