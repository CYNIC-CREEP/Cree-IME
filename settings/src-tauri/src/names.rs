//! The name directory never contains contact metadata. Only the explicit
//! local application action merges it into a compiled Rime configuration.
use crate::{
    platform, profile,
    settings::{check_regular, WRITE_LOCK},
};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeSet, HashMap};
use std::fs;
use std::io::{BufRead, BufReader, Read, Write};
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};

const FILE: &str = "cree_names.yaml";
const LIMIT: usize = 8192;
const MAX: usize = 2 * 1024 * 1024;
static DRAFT: Mutex<Option<String>> = Mutex::new(None);

fn err(e: impl std::fmt::Display) -> String {
    e.to_string()
}

fn is_name(word: &str) -> bool {
    (2..=8).contains(&word.chars().count())
        && word.chars().all(|c| {
            matches!(c as u32,
            0x3400..=0x4dbf | 0x4e00..=0x9fff | 0x20000..=0x2fa1f | 0x30000..=0x323af)
        })
}

// A single inherited, anonymous pipe. Only the handle number is in the
// process arguments. Reject spurious command lines without blocking startup.
pub(crate) fn receive_draft() {
    #[cfg(windows)]
    {
        use std::ffi::c_void;
        #[link(name = "kernel32")]
        extern "system" {
            fn GetFileType(file: isize) -> u32;
            fn PeekNamedPipe(
                file: isize,
                dst: *mut c_void,
                n: u32,
                read: *mut u32,
                available: *mut u32,
                left: *mut u32,
            ) -> i32;
            fn ReadFile(
                file: isize,
                dst: *mut c_void,
                n: u32,
                read: *mut u32,
                overlapped: *mut c_void,
            ) -> i32;
            fn CloseHandle(file: isize) -> i32;
        }
        let mut args = std::env::args().skip(1);
        if args.next().as_deref() != Some("--new-name") {
            return;
        }
        let Some(pipe) = args.next().and_then(|v| v.parse::<isize>().ok()) else {
            return;
        };
        let nil = std::ptr::null_mut();
        let mut bytes = [0u8; 32];
        let (mut available, mut read) = (0, 0);
        unsafe {
            if pipe <= 0
                || GetFileType(pipe) != 3
                || PeekNamedPipe(
                    pipe,
                    nil,
                    0,
                    std::ptr::null_mut(),
                    &mut available,
                    std::ptr::null_mut(),
                ) == 0
                || !(6..=32).contains(&available)
            {
                return;
            }
            let ok = ReadFile(pipe, bytes.as_mut_ptr().cast(), available, &mut read, nil);
            CloseHandle(pipe);
            if ok == 0 || read != available {
                return;
            }
        }
        if let Ok(word) = std::str::from_utf8(&bytes[..read as usize]) {
            if is_name(word) {
                if let Ok(mut draft) = DRAFT.lock() {
                    *draft = Some(word.to_owned())
                }
            }
        }
    }
}
#[tauri::command]
pub fn take_name_draft() -> String {
    DRAFT
        .lock()
        .ok()
        .and_then(|mut x| x.take())
        .unwrap_or_default()
}

type Choices = HashMap<char, Vec<String>>;
// The immutable character index lives in the settings process only.
static CHARACTERS: OnceLock<(PathBuf, Choices)> = OnceLock::new();
fn characters(root: &Path) -> Result<&'static Choices, String> {
    if let Some((path, map)) = CHARACTERS.get() {
        return if root == path {
            Ok(map)
        } else {
            Err("安装目录已改变，请重新打开设置".into())
        };
    }
    let path = root.join("data/dicts/zi.dict.yaml");
    check_regular(&path, false)?;
    let mut raw: HashMap<char, Vec<(u64, String)>> = HashMap::new();
    for line in BufReader::new(fs::File::open(&path).map_err(err)?).lines() {
        let line = line.map_err(err)?;
        let mut fields = line.split('\t');
        if let (Some(word), Some(code), Some(importance)) =
            (fields.next(), fields.next(), fields.next())
        {
            if word.chars().count() != 1 || code.is_empty() || code.len() > 20 || code.contains(' ')
            {
                continue;
            }
            if let Ok(value) = importance.parse::<u64>() {
                raw.entry(word.chars().next().unwrap())
                    .or_default()
                    .push((value, code.to_owned()));
            }
        }
    }
    let mut map = Choices::new();
    for (ch, mut readings) in raw {
        readings.sort_by(|a, b| b.0.cmp(&a.0));
        let values = map.entry(ch).or_default();
        for (_, code) in readings {
            if !values.contains(&code) {
                values.push(code);
            }
        }
    }
    if map.is_empty() {
        return Err("未找到单字读音，请检查安装文件".into());
    }
    let (path, map) = CHARACTERS.get_or_init(|| (root.to_owned(), map));
    if path != root {
        return Err("安装目录已改变，请重新打开设置".into());
    }
    Ok(map)
}
pub(crate) fn word_readings(root: &Path, word: &str) -> Result<Vec<Vec<String>>, String> {
    let map = characters(root)?;
    word.chars()
        .map(|c| {
            map.get(&c)
                .cloned()
                .ok_or_else(|| format!("找不到“{c}”的读音"))
        })
        .collect()
}
fn plain(code: &str) -> String {
    code.chars()
        .map(|ch| match ch {
            'ā' | 'á' | 'ǎ' | 'à' => 'a',
            'ē' | 'é' | 'ě' | 'è' => 'e',
            'ī' | 'í' | 'ǐ' | 'ì' => 'i',
            'ō' | 'ó' | 'ǒ' | 'ò' => 'o',
            'ū' | 'ú' | 'ǔ' | 'ù' => 'u',
            'ü' | 'ǖ' | 'ǘ' | 'ǚ' | 'ǜ' => 'v',
            'ń' | 'ň' | 'ǹ' => 'n',
            'ḿ' => 'm',
            x => x,
        })
        .filter(|c| *c != ' ')
        .collect()
}
fn surname(name: &str) -> &'static str {
    // Same independent readings used for the built-in index.
    static SUR: OnceLock<Vec<(&str, &str)>> = OnceLock::new();
    let entries = SUR.get_or_init(|| {
        let mut rows: Vec<_> = include_str!("../../../datasets/names/seed.tsv")
            .lines()
            .filter_map(|line| {
                let mut f = line.split('\t');
                if f.next()? != "姓" {
                    return None;
                }
                Some((f.next()?, f.next()?))
            })
            .collect();
        rows.sort_by_key(|(family, _)| std::cmp::Reverse(family.len()));
        rows
    });
    entries
        .iter()
        .find(|(family, _)| name.len() > family.len() && name.starts_with(family))
        .map(|x| x.1)
        .unwrap_or("")
}
#[derive(Serialize, Deserialize, Clone, Debug, Eq, PartialEq, Ord, PartialOrd)]
pub struct Entry {
    pub(crate) name: String,
    pub(crate) code: String,
}
#[derive(Serialize)]
pub struct Preview {
    pub(crate) entries: Vec<Entry>,
    pub(crate) duplicates: usize,
    pub(crate) ambiguous: usize,
}
#[derive(Serialize)]
pub struct Directory {
    pub(crate) entries: Vec<Entry>,
    pub(crate) revision: String,
}
#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct NameFile {
    version: u8,
    entries: Vec<String>,
}

fn resolve(map: &Choices, name: &str, given: &str) -> Result<(Entry, bool), String> {
    if !is_name(name) {
        return Err("姓名限 2 到 8 个汉字".into());
    }
    let normalized = given.trim().to_lowercase().replace('\'', " ");
    let requested: Vec<_> = normalized.split_whitespace().collect();
    let chars: Vec<_> = name.chars().collect();
    if !requested.is_empty() && chars.len() != requested.len() {
        return Err("请在每个字的拼音之间加空格".into());
    }
    let special: Vec<_> = surname(name).split_whitespace().collect();
    let mut result = Vec::new();
    let mut ambiguous = false;
    for (i, ch) in chars.into_iter().enumerate() {
        let options = map.get(&ch).ok_or_else(|| format!("找不到“{ch}”的读音"))?;
        let default = special
            .get(i)
            .and_then(|s| options.iter().find(|x| x.as_str() == *s))
            .unwrap_or(&options[0]);
        let choice = if let Some(code) = requested.get(i) {
            let target = code.replace('ü', "v");
            if *default == *code || plain(default) == target {
                default
            } else {
                options
                    .iter()
                    .find(|s| s.as_str() == *code)
                    .or_else(|| options.iter().find(|s| plain(s) == target))
                    .ok_or_else(|| format!("“{ch}”没有这个读音"))?
            }
        } else {
            if options.iter().any(|v| plain(v) != plain(default)) {
                ambiguous = true
            }
            default
        };
        let key = plain(choice);
        if key.is_empty() || !key.bytes().all(|c| c.is_ascii_lowercase()) {
            return Err(format!("“{ch}”的读音不适用于全拼"));
        }
        result.push(choice.as_str());
    }
    Ok((
        Entry {
            name: name.to_owned(),
            code: result.join(" "),
        },
        ambiguous,
    ))
}
fn parse(map: &Choices, text: &str) -> Result<Preview, String> {
    if text.len() > MAX {
        return Err("导入文件请控制在 2 MB 以内".into());
    }
    let mut seen = BTreeSet::new();
    let (mut duplicates, mut ambiguous) = (0, 0);
    let mut entries = Vec::new();
    for (index, line) in text.trim_start_matches('\u{feff}').lines().enumerate() {
        let raw = line.trim();
        if raw.is_empty() {
            continue;
        }
        if raw.len() > 256 {
            return Err(format!("第 {} 行太长", index + 1));
        }
        // Only Han names and pinyin are valid. No field can contain a
        // comma, newline or embedded quote, even in an Excel CSV export.
        let (name, code) = raw.split_once([',', '\t', '，', ' ']).unwrap_or((raw, ""));
        let field = |s: &str| s.trim().trim_matches('"').to_owned();
        let (name, code) = (field(name), field(code));
        if index == 0
            && ((name == "姓名" && (code == "拼音" || code.is_empty()))
                || (name.eq_ignore_ascii_case("name") && code.eq_ignore_ascii_case("pinyin")))
        {
            continue;
        }
        let (item, review) =
            resolve(map, &name, &code).map_err(|e| format!("第 {} 行，{e}", index + 1))?;
        if !seen.insert(item.clone()) {
            duplicates += 1;
            continue;
        }
        entries.push(item);
        if review {
            ambiguous += 1
        }
        if entries.len() > LIMIT {
            return Err("一次最多导入 8192 条".into());
        }
    }
    if entries.is_empty() {
        return Err("请先填写姓名".into());
    }
    Ok(Preview {
        entries,
        duplicates,
        ambiguous,
    })
}
fn read_file(path: &Path) -> Result<Vec<u8>, String> {
    check_regular(path, false)?;
    let mut bytes = Vec::new();
    fs::File::open(path)
        .map_err(err)?
        .take((MAX + 1) as u64)
        .read_to_end(&mut bytes)
        .map_err(err)?;
    if bytes.len() > MAX {
        return Err("文件超过 2 MB".into());
    }
    Ok(bytes)
}
fn load(user: &Path, map: &Choices) -> Result<Directory, String> {
    check_regular(user, true)?;
    let path = user.join(FILE);
    let bytes = match fs::symlink_metadata(&path) {
        Ok(_) => read_file(&path)?,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
            return Ok(Directory {
                entries: Vec::new(),
                revision: "new".into(),
            })
        }
        Err(e) => return Err(err(e)),
    };
    let revision = format!("{:x}", Sha256::digest(&bytes));
    let file: NameFile =
        serde_yaml::from_slice(&bytes).map_err(|_| "姓名库格式无效，未改动文件")?;
    if file.version != 1 || file.entries.len() > LIMIT {
        return Err("姓名库版本或数量不支持".into());
    }
    let mut entries = Vec::new();
    let mut seen = BTreeSet::new();
    for row in file.entries {
        let parts: Vec<_> = row.split('\t').collect();
        if parts.len() != 3
            || plain(parts[2]) != parts[0]
            || !parts[0].bytes().all(|c| c.is_ascii_lowercase())
        {
            return Err("姓名库包含无效的拼音，请检查原文件".into());
        }
        let item = resolve(map, parts[1], parts[2])?.0;
        if item.code != parts[2] || !seen.insert(item.clone()) {
            return Err("姓名库中有重复或无效条目".into());
        }
        entries.push(item);
    }
    Ok(Directory { entries, revision })
}
fn save(
    user: &Path,
    map: &Choices,
    revision: &str,
    add: &[Entry],
    remove: &[Entry],
) -> Result<Directory, String> {
    check_regular(user, true)?;
    // Multiple settings windows may be opened via the candidate menu.
    let lock = user.join("cree-names.lock");
    if fs::symlink_metadata(&lock).is_ok() {
        check_regular(&lock, false)?
    }
    let file = fs::OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .open(lock)
        .map_err(err)?;
    file.try_lock().map_err(|_| "姓名库正在保存，请稍后重试")?;
    let old = load(user, map)?;
    if old.revision != revision {
        return Err("其他窗口已修改姓名库，请刷新后再保存".into());
    }
    if add.len() > LIMIT || remove.len() > LIMIT {
        return Err("姓名库最多 8192 条".into());
    }
    let mut entries = old.entries;
    let removals: BTreeSet<_> = remove.iter().cloned().collect();
    let before = entries.len();
    entries.retain(|entry| !removals.contains(entry));
    if before - entries.len() != removals.len() {
        return Err("没有找到要删除的姓名，请刷新".into());
    }
    let mut present: BTreeSet<_> = entries.iter().cloned().collect();
    let mut extra = Vec::new();
    for name in add {
        let item = resolve(map, &name.name, &name.code)?.0;
        if present.insert(item.clone()) {
            extra.push(item)
        }
    }
    if !remove.is_empty() && !add.is_empty() && extra.len() != add.len() {
        return Err("这个姓名和读音已经存在".into());
    }
    if extra.is_empty() && remove.is_empty() {
        return Err("没有新增姓名，重复项已跳过".into());
    }
    extra.append(&mut entries);
    if extra.len() > LIMIT {
        return Err("姓名库最多 8192 条".into());
    }
    let store = NameFile {
        version: 1,
        entries: extra
            .into_iter()
            .map(|v| format!("{}\t{}\t{}", plain(&v.code), v.name, v.code))
            .collect(),
    };
    let body = serde_yaml::to_string(&store).map_err(err)?;
    if body.len() > MAX {
        return Err("姓名库超过 2 MB".into());
    }
    let mut tmp = tempfile::NamedTempFile::new_in(user).map_err(err)?;
    tmp.write_all(body.as_bytes()).map_err(err)?;
    tmp.as_file().sync_all().map_err(err)?;
    let path = user.join(FILE);
    if revision == "new" {
        tmp.persist_noclobber(&path).map_err(err)?;
    } else {
        profile::preserve(user, &path)?;
        tmp.persist(&path).map_err(err)?;
    }
    load(user, map)
}

#[tauri::command]
pub async fn list_names() -> Result<Directory, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let (root, user) = platform::paths()?;
        load(&user, characters(&root)?)
    })
    .await
    .map_err(err)?
}
#[tauri::command]
pub async fn preview_names(text: String) -> Result<Preview, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let (root, _) = platform::paths()?;
        parse(characters(&root)?, &text)
    })
    .await
    .map_err(err)?
}
#[tauri::command]
pub async fn save_names(
    revision: String,
    add: Vec<Entry>,
    remove: Vec<Entry>,
) -> Result<Directory, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let (root, user) = platform::paths()?;
        let _lock = WRITE_LOCK.lock().map_err(err)?;
        save(&user, characters(&root)?, &revision, &add, &remove)
    })
    .await
    .map_err(err)?
}
#[tauri::command]
pub async fn pick_names() -> Result<Option<String>, String> {
    #[cfg(windows)]
    {
        let Some(file) = rfd::AsyncFileDialog::new()
            .add_filter("姓名库", &["txt", "csv", "tsv"])
            .pick_file()
            .await
        else {
            return Ok(None);
        };
        let bytes = read_file(file.path())?;
        let text = String::from_utf8(bytes).map_err(|_| "请将文件另存为 UTF-8 后导入")?;
        Ok(Some(text))
    }
    #[cfg(not(windows))]
    Err("此平台暂不支持".into())
}

fn export_data(path: &Path, entries: &[Entry], format: &str) -> Result<(), String> {
    let sep = match format {
        "csv" => ",",
        "tsv" => "\t",
        "txt" => " ",
        _ => return Err("请使用 CSV、TSV 或 TXT".into()),
    };
    let mut result = if format == "csv" {
        "\u{feff}姓名,拼音\r\n".to_owned()
    } else {
        String::new()
    };
    for item in entries {
        result.push_str(&format!("{}{sep}{}\r\n", item.name, item.code));
    }
    let mut file = fs::OpenOptions::new()
        .create_new(true)
        .write(true)
        .open(path)
        .map_err(|e| {
            if e.kind() == std::io::ErrorKind::AlreadyExists {
                "文件已存在，请另选文件名".into()
            } else {
                err(e)
            }
        })?;
    file.write_all(result.as_bytes()).map_err(err)?;
    file.sync_all().map_err(err)
}
pub(crate) fn backup(user: &Path, target: &Path) -> Result<(), String> {
    let (root, _) = platform::paths()?;
    let data = load(user, characters(&root)?)?;
    if !data.entries.is_empty() {
        export_data(&target.join("names.tsv"), &data.entries, "tsv")?
    }
    Ok(())
}
#[tauri::command]
pub async fn export_names(format: String) -> Result<bool, String> {
    #[cfg(windows)]
    {
        if !matches!(format.as_str(), "txt" | "csv" | "tsv") {
            return Err("请选择导出格式".into());
        }
        let Some(file) = rfd::AsyncFileDialog::new()
            .set_file_name(format!("Cree-Names.{format}"))
            .add_filter("姓名库", &[format.as_str()])
            .save_file()
            .await
        else {
            return Ok(false);
        };
        let ext = file
            .path()
            .extension()
            .and_then(|s| s.to_str())
            .unwrap_or("")
            .to_lowercase();
        let rows = list_names().await?;
        export_data(file.path(), &rows.entries, &ext)?;
        Ok(true)
    }
    #[cfg(not(windows))]
    {
        let _ = format;
        Err("此平台暂不支持".into())
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    fn dictionary() -> Choices {
        let mut map = Choices::new();
        for (ch, code) in [
            ('李', "lǐ"),
            ('想', "xiǎng"),
            ('张', "zhāng"),
            ('伟', "wěi"),
            ('单', "dān shàn"),
            ('明', "míng"),
            ('曾', "céng zēng"),
            ('吕', "lǚ"),
            ('行', "xíng háng"),
            ('尉', "wèi yù"),
            ('迟', "chí"),
            ('恭', "gōng"),
        ] {
            map.insert(ch, code.split_whitespace().map(str::to_owned).collect());
        }
        map
    }
    #[test]
    fn resolves_family_and_manual_overrides() {
        let dict = dictionary();
        let names = parse(
            &dict,
            "姓名,拼音\n单明\n曾明\n尉迟恭\n张行,zhang hang\n张行,zhāng xíng\n吕伟 lv wei\n",
        )
        .unwrap();
        assert_eq!(names.entries.len(), 6);
        assert_eq!(names.entries[0].code, "shàn míng");
        assert_eq!(names.entries[1].code, "zēng míng");
        assert_eq!(names.entries[2].code, "yù chí gōng");
        assert_eq!(names.entries[3].code, "zhāng háng");
        assert_eq!(names.entries[4].code, "zhāng xíng");
        assert_eq!(names.entries[5].code, "lǚ wěi");
        for bad in ["张", "张A", "张伟,qi li", "<script>", "张伟,zhang wei,300"] {
            assert!(parse(&dict, bad).is_err());
        }
    }
    #[test]
    fn edit_delete_and_conflicts_are_atomic() {
        let dir = tempfile::tempdir().unwrap();
        let user = dir.path();
        let map = dictionary();
        let first = parse(&map, "张伟\n李想\n张伟").unwrap();
        assert_eq!(first.duplicates, 1);
        let stored = save(user, &map, "new", &first.entries, &[]).unwrap();
        let old = fs::read(user.join(FILE)).unwrap();
        assert!(save(user, &map, "new", &[], &first.entries).is_err());
        assert_eq!(fs::read(user.join(FILE)).unwrap(), old);
        let bad = Entry {
            name: "李想".into(),
            code: "wu yue".into(),
        };
        assert!(save(user, &map, &stored.revision, &[bad], &first.entries).is_err());
        assert_eq!(fs::read(user.join(FILE)).unwrap(), old);
        let next = parse(&map, "单明").unwrap().entries;
        let edit = save(user, &map, &stored.revision, &next, &first.entries[..1]).unwrap();
        assert_eq!(edit.entries[0], next[0]);
        assert_eq!(
            fs::read(user.join(".cree-recovery").join(FILE)).unwrap(),
            old
        );
        let finished = save(user, &map, &edit.revision, &[], &edit.entries).unwrap();
        assert!(finished.entries.is_empty());
        assert!(load(user, &map).unwrap().entries.is_empty());
    }
    #[test]
    fn name_exports_round_trip_without_overwriting() {
        let dir = tempfile::tempdir().unwrap();
        let map = dictionary();
        let items = parse(&map, "张伟\n李想\n单明").unwrap().entries;
        for ext in ["tsv", "csv", "txt"] {
            let file = dir.path().join(format!("contact.{ext}"));
            export_data(&file, &items, ext).unwrap();
            let body = fs::read_to_string(&file).unwrap();
            assert_eq!(parse(&map, &body).unwrap().entries, items);
            assert!(export_data(&file, &items, ext).is_err());
        }
    }
}
