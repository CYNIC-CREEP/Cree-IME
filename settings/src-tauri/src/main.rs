#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
mod platform;
mod settings;
fn main() {
    if std::env::args().nth(1).as_deref()==Some("--self-test"){
        std::process::exit(if settings::read_status().is_ok() && settings::read_phrases().is_ok(){0}else{1});
    }
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![settings::read_status,settings::set_horizontal,settings::set_page_size,settings::deploy,settings::open_user_dir,settings::open_legacy_settings,settings::copy_phrase,settings::set_app_rule,settings::read_phrases,settings::save_phrase,settings::maintenance])
        .run(tauri::generate_context!())
        .expect("Cree IME settings startup failed");
}
