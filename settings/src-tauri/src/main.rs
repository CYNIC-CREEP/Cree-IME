#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
mod platform;
mod profile;
mod settings;
#[cfg(windows)]
mod service_restart;
mod app_rules;
mod lexicon;
mod names;
mod ci_personal;
mod upgrade_guard;
mod scel;
mod app_icons;
mod system_input;
mod window_trace;
mod diagnostics;
mod habits;
mod native_audit;
fn main() {
    names::receive_draft();
    if std::env::args().nth(1).as_deref()==Some("--ci-personal") {
        let result=ci_personal::run();
        if let Err(e)=&result {
            if std::env::var("GITHUB_ACTIONS").as_deref()==Ok("true") &&
               std::env::var("RUNNER_ENVIRONMENT").as_deref()==Ok("github-hosted"){
                if let Some(dir)=std::env::var_os("RUNNER_TEMP"){
                    let _=std::fs::write(std::path::PathBuf::from(dir).join("cree-personal-check.txt"),e);
                }
            }
        }
        std::process::exit(if result.is_ok(){0}else{1});
    }
    #[cfg(windows)]
    if std::env::args().nth(1).as_deref()==Some("--ci-diagnostics-and-rules") {
        if std::env::var("GITHUB_ACTIONS").as_deref()!=Ok("true") ||
           std::env::var("RUNNER_ENVIRONMENT").as_deref()!=Ok("github-hosted") ||
           std::env::var("RUNNER_OS").as_deref()!=Ok("Windows") {std::process::exit(2)}
        let result=diagnostics::ci_smoke().and_then(|_|habits::ci_smoke()).and_then(|_|settings::ci_manage_rules());
        if let Err(e)=result {
            if let Some(dir)=std::env::var_os("RUNNER_TEMP"){
                let _=std::fs::write(std::path::PathBuf::from(dir).join("cree-management-error.txt"),e);
            }
            std::process::exit(1)
        }
        return;
    }
    if std::env::args().nth(1).as_deref()==Some("--native-audit"){std::process::exit(native_audit::cli());}
    if std::env::args().nth(1).as_deref()==Some("--ci-redeploy-model"){
        let result=settings::ci_redeploy_model();
        if let Err(e)=&result {if std::env::var("GITHUB_ACTIONS").ok().as_deref()==Some("true"){if let Some(dir)=std::env::var_os("RUNNER_TEMP"){let _=std::fs::write(std::path::PathBuf::from(dir).join("cree-model-redeploy-error.txt"),e);}}}
        std::process::exit(if result.is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--diagnostic-report"){
        let result=(||->Result<(),String>{
            use std::io::Write;
            let path=std::env::args_os().nth(2).ok_or("缺少输出路径")?;
            let report=settings::health_report()?;
            let mut output=std::fs::OpenOptions::new().write(true).create_new(true).open(path).map_err(|e|e.to_string())?;
            output.write_all(report.as_bytes()).map_err(|e|e.to_string())?;Ok(())
        })();
        std::process::exit(if result.is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--diagnose-ranking"){
        // Use an exclusive output path selected by the caller; do not overwrite files.
        use std::io::Write;
        let result=(||->Result<(),String>{
            let path=std::env::args_os().nth(2).ok_or("缺少报告输出路径")?;
            let report=settings::ranking_diagnostic()?;
            let mut output=std::fs::OpenOptions::new().write(true).create_new(true).open(path).map_err(|e|e.to_string())?;
            output.write_all(report.as_bytes()).map_err(|e|e.to_string())?;
            Ok(())
        })();
        std::process::exit(if result.is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--ci-system-input"){
        if std::env::var("GITHUB_ACTIONS").ok().as_deref()!=Some("true") || std::env::var("RUNNER_ENVIRONMENT").ok().as_deref()!=Some("github-hosted") || std::env::var("RUNNER_OS").ok().as_deref()!=Some("Windows"){std::process::exit(2)}
        let result=system_input::ci_test();
        if let Err(e)=&result {if let Some(dir)=std::env::var_os("RUNNER_TEMP"){let _=std::fs::write(std::path::PathBuf::from(dir).join("cree-system-input-error.txt"),e);}}
        std::process::exit(if result.is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--restore-system-default"){
        std::process::exit(if system_input::restore_for_uninstall().is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--retire-frontend-cache"){
        let result=platform::paths().and_then(|(_,user)|profile::retire_cache(&user));
        std::process::exit(if result.is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--merge-templates"){
        let old=std::env::args_os().nth(2).map(std::path::PathBuf::from);
        let result=settings::migrate_templates(old.as_deref());
        if let Err(e)=&result {eprintln!("{e}");}
        std::process::exit(if result.is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--self-test"){
        std::process::exit(if settings::read_status().is_ok() && settings::read_phrases().is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--ci-verify-upgrade"){
        std::process::exit(if settings::ci_verify_upgrade().is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--ci-model-test"){
        let result=tauri::async_runtime::block_on(lexicon::ci_model_test());
        if let Err(e)=&result {if std::env::var("GITHUB_ACTIONS").ok().as_deref()==Some("true"){if let Some(dir)=std::env::var_os("RUNNER_TEMP"){let _=std::fs::write(std::path::PathBuf::from(dir).join("cree-model-test-error.txt"),e);}}}
        std::process::exit(if result.is_ok(){0}else{1});
    }
    if std::env::args().nth(1).as_deref()==Some("--ci-english-off"){
        std::process::exit(if settings::ci_disable_english().is_ok(){0}else{1});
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
    // All installer maintenance commands above must still run under the lock.
    // Prevent a user shortcut from relaunching a GUI during a directory swap.
    if upgrade_guard::installing() { return; }
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![
            upgrade_guard::set_upgrade_draft,upgrade_guard::finish_upgrade_draft,names::take_name_draft,names::list_names,names::preview_names,names::save_names,names::pick_names,names::export_names,
            lexicon::quick_word_options,lexicon::save_quick_word,settings::read_status,settings::set_horizontal,settings::set_page_size,settings::deploy,settings::deploy_full,settings::apply_and_restart,diagnostics::run_diagnostics,habits::usage_report,diagnostics::finish_diagnostics,diagnostics::copy_report_file,diagnostics::open_report_dir,native_audit::native_component_audit,settings::reset_learning,settings::deployment_progress,lexicon::inspect_pack,settings::open_user_dir,settings::copy_phrase,app_rules::set_app_rule,app_rules::app_options,settings::read_phrases,settings::save_phrase,settings::maintenance,app_rules::remove_app_rule,settings::running_apps,app_icons::app_icons,app_icons::choose_exe_icon,settings::choose_exe,settings::remove_phrase,settings::set_candidate_style,settings::candidate_theme,settings::set_candidate_theme,settings::export_candidate_theme,settings::import_candidate_theme,settings::set_input_option,settings::read_candidate_rules,settings::edit_candidate_rule,settings::query_candidates,settings::panel_hotkey,settings::set_panel_hotkey,settings::reset_shortcuts,lexicon::inventory,lexicon::list_packs,lexicon::import_pack,lexicon::update_pack,lexicon::delete_pack,lexicon::personal_words,lexicon::read_import,lexicon::import_words,lexicon::export_words,lexicon::remove_word,lexicon::model_info,lexicon::import_model,lexicon::download_model,lexicon::model_progress,lexicon::cancel_model,lexicon::pause_model,lexicon::inspect_import,lexicon::preview_dictionary,lexicon::open_dictionary,lexicon::set_contextual,lexicon::open_model_source,lexicon::set_learning,lexicon::system_fonts,lexicon::search_dictionary,lexicon::search_pack,lexicon::edit_word,lexicon::dictionary_conflicts,lexicon::rename_pack,lexicon::export_pack,lexicon::backup_vocab,system_input::system_autostart_status,system_input::set_autostart])
        .on_window_event(|window,event| {
            if let tauri::WindowEvent::CloseRequested { api, .. }=event {
                let busy = lexicon::model_active() || settings::WRITE_LOCK.try_lock().is_err();
                match upgrade_guard::close_action(busy) {
                    upgrade_guard::Close::Allow => {}
                    upgrade_guard::Close::Block => api.prevent_close(),
                    upgrade_guard::Close::Save => {
                        api.prevent_close();
                        let _ = tauri::Emitter::emit(window, "cree-save-upgrade-draft", ());
                    }
                }
            }
            // This single-window app has no background settings mode. A native
            // message pump can outlive the WebView during Windows teardown.
            // Only signal our own UI thread after actual destruction, never
            // when a guarded close is requested, minimised or cancelled.
            #[cfg(windows)]
            if window.label()=="main" && matches!(event,tauri::WindowEvent::Destroyed) {
                #[link(name = "user32")]
                extern "system" { fn PostQuitMessage(exit_code:i32); }
                unsafe { PostQuitMessage(0) };
            }
        })
        .run(tauri::generate_context!())
        .expect("Cree IME settings startup failed");
}
