#pragma once

#include "resource.h"
#include <resource.h>
#include <CreeIPC.h>
#include <CreeUI.h>
#include <RimeWithCree.h>
#include <CreeUtility.h>
#include <filesystem>
#include <functional>
#include <memory>
#include <winsparkle.h>

#include "CreeTrayIcon.h"

namespace fs = std::filesystem;

class CreeServerApp {
 public:
  static bool execute(const fs::path& cmd, const std::wstring& args) {
    return (uintptr_t)ShellExecuteW(NULL, NULL, cmd.c_str(), args.c_str(), NULL,
                                    SW_SHOWNORMAL) > 32;
  }

  static bool explore(const fs::path& path) {
    std::wstring quoted_path(L"\"" + path.wstring() + L"\"");
    return (uintptr_t)ShellExecuteW(NULL, L"explore", quoted_path.c_str(), NULL,
                                    NULL, SW_SHOWNORMAL) > 32;
  }

  static bool open(const fs::path& path) {
    return (uintptr_t)ShellExecuteW(NULL, L"open", path.c_str(), NULL, NULL,
                                    SW_SHOWNORMAL) > 32;
  }

  static bool check_update() {
    MessageBoxW(NULL, L"Cree IME V0.02: update service is not available yet.",
                L"Cree IME", MB_OK | MB_ICONINFORMATION);
    return true;
  }

  static fs::path install_dir() {
    WCHAR exe_path[MAX_PATH] = {0};
    GetModuleFileNameW(GetModuleHandle(NULL), exe_path, _countof(exe_path));
    return fs::path(exe_path).remove_filename();
  }

 public:
  CreeServerApp();
  ~CreeServerApp();
  int Run();

 protected:
  void SetupMenuHandlers();

  cree::Server m_server;
  cree::UI m_ui;
  CreeTrayIcon tray_icon;
  std::unique_ptr<RimeWithCreeHandler> m_handler;
};
