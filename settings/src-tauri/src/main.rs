#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
mod platform;
mod settings;
fn main() {
    if std::env::args().nth(1).as_deref()==Some("--self-test"){
        std::process::exit(if settings::read_status().is_ok() && settings::read_phrases().is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--ci-verify-upgrade"){
        std::process::exit(if settings::ci_verify_upgrade().is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--ci-config-test"){
        let result=settings::ci_config_test();
        if let Err(e)=&result {
            if std::env::var("GITHUB_ACTIONS").ok().as_deref()==Some("true") {
                if let Some(dir)=std::env::var_os("RUNNER_TEMP"){let _=std::fs::write(std::path::PathBuf::from(dir).join("cree-config-test-error.txt"),e);}
            }
        }
        std::process::exit(if result.is_ok(){0}else{1});
    }
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![settings::read_status,settings::set_horizontal,settings::set_page_size,settings::deploy,settings::open_user_dir,settings::open_legacy_settings,settings::copy_phrase,settings::set_app_rule,settings::read_phrases,settings::save_phrase,settings::maintenance,settings::remove_app_rule,settings::running_apps,settings::choose_exe,settings::remove_phrase,settings::set_candidate_style,settings::set_input_option])
        .run(tauri::generate_context!())
        .expect("Cree IME settings startup failed");
}
