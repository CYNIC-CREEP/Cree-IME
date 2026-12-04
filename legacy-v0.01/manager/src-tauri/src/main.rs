#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
mod platform;
#[tauri::command]
fn platform_info() -> platform::PlatformInfo { platform::info() }
fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_clipboard_manager::init())
        .invoke_handler(tauri::generate_handler![platform_info])
        .run(tauri::generate_context!())
        .expect("Cree IME Manager failed to start");
}
