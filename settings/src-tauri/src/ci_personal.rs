//! Integration checks using the same commands as Settings on a fresh Windows runner.
use crate::{lexicon, names, platform, settings};

pub fn run() -> Result<(), String> {
    if std::env::var("GITHUB_ACTIONS").as_deref() != Ok("true")
        || std::env::var("RUNNER_ENVIRONMENT").as_deref() != Ok("github-hosted")
        || std::env::var("RUNNER_OS").as_deref() != Ok("Windows")
        || std::env::var("CREE_DISPOSABLE_TSF_TEST").as_deref() != Ok("1")
    {
        return Err("Only the disposable input mode runner may run this probe".into());
    }
    let (_, user) = platform::paths()?;
    if user.join("cree_names.yaml").exists() || !lexicon::personal_words()?.is_empty() {
        return Err("Expected a clean profile".into());
    }
    tauri::async_runtime::block_on(probe())
}

async fn page(key: &str) -> Result<Vec<String>, String> {
    let mut last = "no response".to_owned();
    for _ in 0..10 {
        match settings::query_candidates(key.to_owned()).await {
            Ok(data) if !data.is_empty() => return Ok(data.into_iter().take(6).collect()),
            Ok(_) => last = "empty candidate list".to_owned(),
            Err(e) => last = e,
        }
        std::thread::sleep(std::time::Duration::from_millis(250));
    }
    Err(format!("Candidate preview failed: {last}"))
}

async fn probe() -> Result<(), String> {
    let old = names::list_names().await?;
    let preview =
        names::preview_names("姓名,拼音\n李享,li xiang\n单明,shan ming\n李享,li xiang".into())
            .await?;
    if preview.entries.len() != 2
        || preview.duplicates != 1
        || !preview
            .entries
            .iter()
            .any(|item| item.name == "单明" && item.code.starts_with("shàn "))
    {
        return Err("CSV spelling or duplicate check failed".into());
    }
    let saved = names::save_names(old.revision.clone(), preview.entries, vec![]).await?;
    if names::save_names(old.revision, vec![], saved.entries.clone())
        .await
        .is_ok()
    {
        return Err("Stale writer was allowed to erase a newer directory".into());
    }
    let word = "云笺栈".to_owned();
    let sounds = lexicon::quick_word_options(word.clone()).await?;
    let chosen = ["yún", "jiān", "zhàn"].map(String::from).to_vec();
    if sounds.len() != 3
        || !lexicon::save_quick_word(word.clone(), chosen.clone()).await?
        || lexicon::save_quick_word(word.clone(), chosen.clone()).await?
    {
        return Err("Quick word insertion or duplicate check failed".into());
    }
    settings::set_input_option("cree_uv".into(), false.into())?;
    settings::deploy().await?;
    if page("lixiang").await?[0] != "李享" || !page("yunjianzhan").await?.contains(&word) {
        return Err("Personal names or phrases not deployed".into());
    }
    if page("nuhai").await?.iter().any(|w| w == "女孩") {
        return Err("Disabled U/V alias is still active".into());
    }
    let (_, user) = platform::paths()?;
    let dir = tempfile::tempdir().map_err(|e| e.to_string())?;
    names::backup(&user, dir.path())?;
    let text = std::fs::read_to_string(dir.path().join("names.tsv")).map_err(|e| e.to_string())?;
    if names::preview_names(text).await?.entries.len() != 2 {
        return Err("Name archive round trip failed".into());
    }
    let empty = names::save_names(saved.revision, vec![], saved.entries).await?;
    if !empty.entries.is_empty() {
        return Err("Name removal failed".into());
    }
    lexicon::remove_word(word.clone(), chosen.join(" "))?;
    settings::set_input_option("cree_uv".into(), true.into())?;
    settings::deploy().await?;
    if page("lixiang").await?[0] != "理想"
        || !page("nuhai").await?.iter().any(|w| w == "女孩")
        || !lexicon::personal_words()?.is_empty()
    {
        return Err("Removal or U/V restoration did not take effect".into());
    }
    // Only reached under run()'s disposable GitHub runner guard. Use a
    // separate synthetic set, drawn from no existing profile.
    let test_names =
        names::preview_names("袁晶,yuan jing\n袁菁,yuan jing\n韩锦帆,han jin fan".to_owned())
            .await?;
    names::save_names(empty.revision, test_names.entries, vec![]).await?;
    settings::deploy().await?;
    let short = page("yj").await?;
    if short.len() < 4
        || short[..4] != ["已经", "意见", "袁晶", "袁菁"]
        || page("yuanjing").await?[0] != "袁晶"
        || page("hjf").await?.get(2).map(String::as_str) != Some("韩锦帆")
    {
        return Err("Personal initials must follow the first two ordinary candidates".into());
    }
    Ok(())
}
