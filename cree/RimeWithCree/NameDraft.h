#pragma once
#include <windows.h>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

// Launch only the installed sibling settings binary. No name in the
// command line, environment, log, clipboard or temporary files. Queue the
// small draft before launch, then let settings explicitly confirm it.
inline bool CreeOpenNameDraft(const std::string& word) {
  if (word.size() < 6 || word.size() > 32) return false;
  wchar_t path[32768]{};
  const auto len = GetModuleFileNameW(nullptr, path, _countof(path));
  if (!len || len >= _countof(path)) return false;
  const auto folder = std::filesystem::path(path).parent_path();
  const auto exe = folder / L"CreeIMESettings.exe";
  const auto flags = GetFileAttributesW(exe.c_str());
  if (flags == INVALID_FILE_ATTRIBUTES ||
      (flags & (FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_DIRECTORY))) return false;

  struct Handles {
    HANDLE in = nullptr;
    HANDLE out = nullptr;
    ~Handles() {
      if (in) CloseHandle(in);
      if (out) CloseHandle(out);
    }
  } handles;
  if (!CreatePipe(&handles.in, &handles.out, nullptr, 256)) return false;
  DWORD written = 0;
  if (!WriteFile(handles.out, word.data(), static_cast<DWORD>(word.size()),
                 &written, nullptr) || written != word.size()) return false;
  CloseHandle(handles.out);
  handles.out = nullptr;
  std::wstring args = L"\"" + exe.wstring() + L"\" --new-name " +
      std::to_wstring(reinterpret_cast<std::uintptr_t>(handles.in));
  SIZE_T bytes = 0;
  InitializeProcThreadAttributeList(nullptr, 1, 0, &bytes);
  if (!bytes) return false;
  std::vector<unsigned char> storage(bytes);
  STARTUPINFOEXW launch{};
  launch.StartupInfo.cb = sizeof(launch);
  launch.lpAttributeList = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(storage.data());
  if (!InitializeProcThreadAttributeList(launch.lpAttributeList, 1, 0, &bytes))
    return false;
  PROCESS_INFORMATION child{};
  const bool opened =
      SetHandleInformation(handles.in, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT) &&
      UpdateProcThreadAttribute(launch.lpAttributeList, 0,
          PROC_THREAD_ATTRIBUTE_HANDLE_LIST, &handles.in, sizeof(handles.in), nullptr, nullptr) &&
      CreateProcessW(exe.c_str(), args.data(), nullptr, nullptr, TRUE,
          EXTENDED_STARTUPINFO_PRESENT, nullptr, folder.c_str(), &launch.StartupInfo, &child);
  DeleteProcThreadAttributeList(launch.lpAttributeList);
  if (!opened) return false;
  CloseHandle(child.hThread);
  CloseHandle(child.hProcess);
  return true;
}
