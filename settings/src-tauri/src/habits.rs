//! Aggregate-only local report. This module never receives a word or key.
use std::{
    fs,
    io::Write,
    path::{Path, PathBuf},
    sync::Mutex,
};
static LAST: Mutex<Option<PathBuf>> = Mutex::new(None);
pub(crate) const NATIVE_REVISION: i64 = 45;
const TITLE: &str = "Cree IME · 使用习惯报告";
type Counts = [u64; 5];

fn render(counts: Counts) -> Result<(String, String), String> {
    let [first, second, third, rest, later] = counts;
    let total = counts
        .iter()
        .try_fold(0u64, |a, b| a.checked_add(*b))
        .ok_or("计数无效")?;
    let pct = |n| {
        if total == 0 {
            "暂无样本".to_string()
        } else {
            format!("{:.1}%", 100.0 * n as f64 / total as f64)
        }
    };
    let top = first + second + third;
    let summary = if total == 0 {
        "暂无样本。请开启输入学习并应用设置，使用中文候选上屏后再试。".to_string()
    } else {
        format!(
            "共 {total} 次选词，首选采用率 {}，前三项采用率 {}。",
            pct(first),
            pct(top)
        )
    };
    let report = format!(
        "{TITLE}\n\n{summary}\n\n\
首选    {first} 次（{}）\n第 2 项    {second} 次（{}）\n第 3 项    {third} 次（{}）\n\
首页其余项    {rest} 次（{}）\n翻页后选中    {later} 次（{}）\n\n\
统计范围为本次服务启动或重置学习以来，启用输入学习时在 TSF 万象中文方案中，\
通过空格、标准数字选词键或鼠标确认且引擎已提交的候选。\n\
采用率用于评估候选位置，无法判断文字是否符合原意。没有选择的输入和仅浏览的候选不计入分母。\n\
仅保存在本机。报告不包含按键、词条、应用名或原文。\n",
        pct(first),
        pct(second),
        pct(third),
        pct(rest),
        pct(later)
    );
    Ok((summary, report))
}

#[cfg(windows)]
fn service_page() -> Result<[i64; 704], String> {
    use std::{
        ffi::c_void,
        sync::atomic::{AtomicI64, Ordering},
    };
    use sysinfo::{ProcessRefreshKind, ProcessesToUpdate, System, UpdateKind};
    #[link(name = "kernel32")]
    extern "system" {
        fn OpenFileMappingW(access: u32, inherit: i32, name: *const u16) -> isize;
        fn MapViewOfFile(h: isize, access: u32, high: u32, low: u32, len: usize) -> *mut c_void;
        fn UnmapViewOfFile(view: *const c_void) -> i32;
        fn CloseHandle(h: isize) -> i32;
        fn ProcessIdToSessionId(pid: u32, session: *mut u32) -> i32;
    }
    fn session(pid: u32) -> Option<u32> {
        let mut id = 0;
        if unsafe { ProcessIdToSessionId(pid, &mut id) } == 0 {
            None
        } else {
            Some(id)
        }
    }
    let current = session(std::process::id()).ok_or("无法确认当前桌面会话")?;
    let exe = crate::platform::paths()?.0.join("CreeIMEServer.exe");
    let mut system = System::new();
    system.refresh_processes_specifics(
        ProcessesToUpdate::All,
        true,
        ProcessRefreshKind::nothing().with_exe(UpdateKind::Always),
    );
    let mut services = system.processes().values().filter(|p| {
        p.exe().is_some_and(|path| {
            path.to_string_lossy()
                .eq_ignore_ascii_case(&exe.to_string_lossy())
        }) && session(p.pid().as_u32()) == Some(current)
    });
    let pid = services
        .next()
        .ok_or("输入服务未运行，请先启动服务")?
        .pid()
        .as_u32();
    if services.next().is_some() {
        return Err("当前桌面有多个输入服务，无法确定统计来源".into());
    }
    let name: Vec<u16> = format!("Local\\CreeIME.Perf.v035.{pid}\0")
        .encode_utf16()
        .collect();
    // Fixed statistics page only. No access to app memory or input buffers.
    const READ: u32 = 4;
    unsafe {
        let h = OpenFileMappingW(READ, 0, name.as_ptr());
        if h == 0 {
            return Err("服务统计尚未就绪，请在输入后重试".into());
        }
        let view = MapViewOfFile(h, READ, 0, 0, 704 * 8);
        CloseHandle(h);
        if view.is_null() {
            return Err("无法读取本次服务的统计".into());
        }
        let load = |index: usize| (*view.cast::<AtomicI64>().add(index)).load(Ordering::Relaxed);
        let values: [i64; 704] = std::array::from_fn(load);
        UnmapViewOfFile(view);
        if values[0] != NATIVE_REVISION
            || values
                .iter()
                .any(|x| !(0..=10_000_000_000_000_000).contains(x))
        {
            return Err("输入服务版本或统计数据不匹配".into());
        }
        Ok(values)
    }
}
#[cfg(not(windows))]
fn service_page() -> Result<[i64; 704], String> {
    Err("仅支持 Windows".into())
}

fn read_counts() -> Result<Counts, String> {
    let values = service_page()?;
    Ok([values[41], values[42], values[43], values[44], values[45]].map(|n| n as u64))
}

fn format_performance(values: &[i64; 704]) -> String {
    use std::fmt::Write;
    let mut text = String::from("scope=service_lifetime\n");
    for (label, phase) in [
        ("engine", 10),
        ("response", 11),
        ("lock_wait", 13),
        ("lock_hold", 14),
        ("pipe_write", 15),
        ("ui", 18),
    ] {
        let row = &values[64 + 20 * phase..64 + 20 * (phase + 1)];
        let count = |first: usize| row[first..18].iter().sum::<i64>();
        let _ = writeln!(
            text,
            "{label} samples={} over_50ms={} over_100ms={} over_200ms={} max_us={}",
            count(0),
            count(12),
            count(14),
            count(16),
            row[18]
        );
    }
    let _ = writeln!(
        text,
        "slow_engine measured={} elapsed_us={} thread_cpu_us={} unavailable={}",
        values[48], values[49], values[50], values[51]
    );
    text
}
pub(crate) fn performance_summary() -> String {
    service_page()
        .map(|data| format_performance(&data))
        .unwrap_or_else(|_| "scope=unavailable\n".into())
}
fn save(root: &Path, counts: Counts) -> Result<(PathBuf, String), String> {
    let (summary, text) = render(counts)?;
    let base = root.join("CreeIME");
    let dir = base.join("Reports");
    for item in [&base, &dir] {
        fs::create_dir_all(item).map_err(|_| "无法新建本地报告目录")?;
        crate::settings::check_regular(item, true)?;
    }
    let path = dir.join("Cree-IME-Habits.txt");
    if path.try_exists().map_err(|_| "无法检查已有报告")? {
        crate::settings::check_regular(&path, false)?;
        let meta = fs::metadata(&path).map_err(|_| "无法读取已有报告")?;
        if meta.len() > 8192 || !fs::read_to_string(&path).is_ok_and(|s| s.starts_with(TITLE)) {
            return Err("报告路径有同名文件，已保留该文件".into());
        }
    }
    let mut tmp = tempfile::NamedTempFile::new_in(&dir).map_err(|_| "无法新建报告")?;
    tmp.write_all(text.as_bytes())
        .and_then(|_| tmp.as_file().sync_all())
        .map_err(|_| "报告写入失败")?;
    tmp.persist(&path)
        .map_err(|_| "无法更新报告，请检查文件占用")?;
    Ok((path, summary))
}

#[derive(serde::Serialize)]
pub struct Report {
    path: String,
    summary: String,
}
#[tauri::command]
pub async fn usage_report() -> Result<Report, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let root = PathBuf::from(std::env::var_os("LOCALAPPDATA").ok_or("未找到本地应用目录")?);
        let (path, summary) = save(&root, read_counts()?)?;
        *LAST.lock().map_err(|_| "报告状态不可用")? = Some(path.clone());
        Ok(Report {
            path: path.display().to_string(),
            summary,
        })
    })
    .await
    .map_err(|_| "生成报告时任务中断")?
}
pub fn last() -> Result<PathBuf, String> {
    let path = LAST
        .lock()
        .map_err(|_| "报告状态不可用")?
        .clone()
        .ok_or("请先生成使用习惯报告")?;
    crate::settings::check_regular(&path, false)?;
    Ok(path)
}

#[cfg(windows)]
pub fn ci_smoke() -> Result<(), String> {
    let tmp = tempfile::tempdir().map_err(|e| e.to_string())?;
    let (path, _) = save(tmp.path(), read_counts()?)?;
    crate::settings::check_regular(&path, false)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn performance_report_excludes_choice_data_and_obeys_histogram_boundaries() {
        let mut values = [0i64; 704];
        values[41] = 123456789;
        values[264 + 11] = 2;
        values[264 + 12] = 3;
        values[264 + 14] = 4;
        values[264 + 16] = 5;
        let text = format_performance(&values);
        assert!(text.contains("engine samples=14 over_50ms=12 over_100ms=9 over_200ms=5"));
        assert!(!text.contains("123456789"));
    }
    #[test]
    fn percentages_are_adoption_not_inferred_correctness() {
        assert!(!render([0; 5]).unwrap().1.contains('%'));
        assert!(render([u64::MAX, 1, 0, 0, 0]).is_err());
        let (_, s) = render([12, 4, 1, 2, 1]).unwrap();
        for word in [
            "20 次选词",
            "首选采用率 60.0%",
            "前三项采用率 85.0%",
            "翻页后选中    1 次（5.0%）",
        ] {
            assert!(s.contains(word));
        }
    }
    #[test]
    fn rerun_keeps_one_local_file_and_protects_unknown_files() {
        let dir = tempfile::tempdir().unwrap();
        let (path, _) = save(dir.path(), [0; 5]).unwrap();
        assert_eq!(save(dir.path(), [1; 5]).unwrap().0, path);
        assert_eq!(fs::read_dir(path.parent().unwrap()).unwrap().count(), 1);
        let text = fs::read_to_string(&path).unwrap();
        assert!(!text.contains(".exe") && !text.contains(":\\") && !text.contains("http"));
        fs::write(&path, "private").unwrap();
        assert!(save(dir.path(), [2; 5]).is_err());
        assert_eq!(fs::read_to_string(&path).unwrap(), "private");
    }
}
