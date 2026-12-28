// CreeServer.cpp : main source file for CreeServer.exe
//
//	WTL MessageLoop 封装了消息循环. 实现了 getmessage/dispatchmessage....

#include "stdafx.h"
#include "resource.h"
#include "CreeService.h"
#include <CreeIPC.h>
#include <CreeStartupPolicy.h>
#include <CreeUI.h>
#include <RimeWithCree.h>
#include <CreeUtility.h>
#include <winsparkle.h>
#include <functional>
#include <ShellScalingApi.h>
#include <WinUser.h>
#include <memory>
#include <atlstr.h>
#include <shellapi.h>
#pragma comment(lib,"Shell32.lib")
#pragma comment(lib, "Shcore.lib")
CAppModule _Module;

int WINAPI _tWinMain(HINSTANCE hInstance,
                     HINSTANCE /*hPrevInstance*/,
                     LPTSTR lpstrCmdLine,
                     int nCmdShow) {
  auto command = CreeServiceCommand(lpstrCmdLine);
  lpstrCmdLine = command.data();
  LANGID langId = get_language_id();
  SetThreadUILanguage(langId);
  SetThreadLocale(langId);

  if (!IsWindowsBlueOrLaterEx()) {
    CString info, cap;
    info.LoadStringW(IDS_STR_SYSTEM_VERSION_WARNING);
    cap.LoadStringW(IDS_STR_SYSTEM_VERSION_WARNING_CAPTION);
    MessageBoxExW(NULL, info, cap, MB_ICONERROR, langId);
    return 0;
  }
  SetProcessDpiAwareness(PROCESS_PER_MONITOR_DPI_AWARE);

  // 防止服务进程开启输入法
  ImmDisableIME(-1);

  WCHAR user_name[20] = {0};
  DWORD size = _countof(user_name);
  GetUserName(user_name, &size);
  if (!_wcsicmp(user_name, L"SYSTEM")) {
    return 1;
  }

  HRESULT hRes = ::CoInitialize(NULL);
  // If you are running on NT 4.0 or higher you can use the following call
  // instead to make the EXE free threaded. This means that calls come in on a
  // random RPC thread.
  // HRESULT hRes = ::CoInitializeEx(NULL, COINIT_MULTITHREADED);
  ATLASSERT(SUCCEEDED(hRes));

  // this resolves ATL window thunking problem when Microsoft Layer for Unicode
  // (MSLU) is used
  ::DefWindowProc(NULL, 0, 0, 0L);

  AtlInitCommonControls(
      ICC_BAR_CLASSES);  // add flags to support other controls

  hRes = _Module.Init(NULL, hInstance);
  ATLASSERT(SUCCEEDED(hRes));

  if (!wcscmp(L"/reset-learning",lpstrCmdLine)) {
    cree::Client client;
    return client.Connect() && client.ResetLearning()?0:7;
  }
  // One-shot client mode. No server restart or active-session manipulation.
  if (wcsncmp(lpstrCmdLine,L"/query-candidates",17)==0) {
    int argc=0;
    LPWSTR* argv=CommandLineToArgvW(GetCommandLineW(),&argc);
    if(!argv)return 6;
    if(argc!=4||wcscmp(argv[1],L"/query-candidates")){LocalFree(argv);return 6;}
    const std::wstring code=argv[2],path=argv[3];
    LocalFree(argv);
    cree::Client client;
    std::string reply;
    if(!client.Connect() || !client.QueryCandidates(code) ||
       !client.GetResponseData([&](LPWSTR data,DWORD length){
         const size_t n=wcsnlen_s(data,length);
         if(n>12000||n==length)return false;
         reply=wtou8(std::wstring(data,n));return true;
       }))return 6;
    if(reply.rfind("creeq1\n",0)!=0)return 6;
    HANDLE out=CreateFileW(path.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
    if(out==INVALID_HANDLE_VALUE)return 6;
    DWORD count=0;
    const bool ok=WriteFile(out,reply.data(),static_cast<DWORD>(reply.size()),&count,nullptr)!=FALSE && count==reply.size();
    CloseHandle(out);
    return ok?0:6;
  }

  if (!wcscmp(L"/userdir", lpstrCmdLine)) {
    CreateDirectory(CreeUserDataPath().c_str(), NULL);
    CreeServerApp::explore(CreeUserDataPath());
    return 0;
  }
  if (!wcscmp(L"/creedir", lpstrCmdLine)) {
    CreeServerApp::explore(CreeServerApp::install_dir());
    return 0;
  }
  if (!wcscmp(L"/ascii", lpstrCmdLine) || !wcscmp(L"/nascii", lpstrCmdLine)) {
    cree::Client client;
    bool ascii = !wcscmp(L"/ascii", lpstrCmdLine);
    if (client.Connect())  // try to connect to running server
    {
      if (ascii)
        client.TrayCommand(ID_CREETRAY_ENABLE_ASCII);
      else
        client.TrayCommand(ID_CREETRAY_DISABLE_ASCII);
    }
    return 0;
  }

  if (!wcscmp(L"/update", lpstrCmdLine)) {
    CreeServerApp::check_update();
    return 0;
  }

  if (!wcscmp(L"/ready",lpstrCmdLine)) {
    const auto until=GetTickCount64()+45000;
    do {
      cree::Client client;
      if(client.Connect()){
        client.StartSession();
        bool ready=false;
        if(client.QueryStatus()){
          client.GetResponseData([&](LPWSTR data,DWORD length){
            ready=CreeReadyStatus(std::wstring(data,wcsnlen_s(data,length)));
            return true;
          });
        }
        if(ready){client.Disconnect();return 0;}
      }
      Sleep(200);
    }while(GetTickCount64()<until);
    return 5;
  }
  // /ensure is idempotent: never stop an existing instance.
  const bool autostart=!wcscmp(L"/autostart",lpstrCmdLine);
  if (autostart) {
    DWORD enabled=1, bytes=sizeof(enabled);
    if (RegGetValueW(HKEY_CURRENT_USER,L"Software\\CreeIME\\SystemInput",L"AutoStart",
                     RRF_RT_REG_DWORD,nullptr,&enabled,&bytes)==ERROR_SUCCESS && enabled==0) return 0;
  }
  const bool ensure=autostart||!wcscmp(L"/ensure",lpstrCmdLine);
  if(ensure){
    // A server started by any supported entry point owns this instance mutex.
    // During startup/maintenance IPC may not accept clients yet. Never start
    // another server just because the current pipe is temporarily unavailable.
    const std::wstring instance=L"(CreeIME)ServerInstance-"+getUsername();
    HANDLE existing=OpenMutexW(SYNCHRONIZE,FALSE,instance.c_str());
    const DWORD instanceError=GetLastError();
    if(existing){CloseHandle(existing);return 0;}
    if(instanceError==ERROR_ACCESS_DENIED)return 0;
    const std::wstring name=L"Local\\CreeIMEEnsure-"+getUsername();
    HANDLE gate=CreateMutexW(nullptr,FALSE,name.c_str());
    const DWORD err=GetLastError();
    if(!gate)return 1;
    if(err==ERROR_ALREADY_EXISTS){CloseHandle(gate);return 0;}
    // Keep the mutex handle alive until this independent process exits.
    cree::Client client;
    if(client.Connect())return 0;
  }
  // command line option /q stops the running server
  bool quit = !wcscmp(L"/q", lpstrCmdLine) || !wcscmp(L"/quit", lpstrCmdLine);
  // restart if already running
  {
    cree::Client client;
    if (client.Connect())  // try to connect to running server
    {
      if (ensure) return 0;
      client.ShutdownServer();
      if (quit)
        return 0;
      int retry = 0;
      while (client.Connect() && retry < 10) {
        client.ShutdownServer();
        retry++;
        Sleep(50);
      }
      if (retry >= 10)
        return 0;
    } else if (quit)
      return 0;
  }

  CreateDirectory(CreeUserDataPath().c_str(), NULL);

  int nRet = 0;
  try {
    CreeServerApp app;
    RegisterApplicationRestart(NULL, 0);
    nRet = app.Run();
  } catch (...) {
    // bad luck...
    nRet = -1;
  }

  _Module.Term();
  ::CoUninitialize();

  return nRet;
}
