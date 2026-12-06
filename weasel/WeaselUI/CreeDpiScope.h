#pragma once
// A TSF DLL must not change the host application's process-wide DPI policy.
// Resolve dynamically for older Windows 10 builds.
class CreeDpiScope {
  using SetContext=HANDLE (WINAPI*)(HANDLE);
  SetContext set_=nullptr;
  HANDLE previous_=nullptr;
 public:
  CreeDpiScope() {
    static auto fn=reinterpret_cast<SetContext>(GetProcAddress(GetModuleHandleW(L"user32.dll"),"SetThreadDpiAwarenessContext"));
    set_=fn;
    if (set_) {
      previous_=set_(reinterpret_cast<HANDLE>(static_cast<INT_PTR>(-4))); // PMv2
      if (!previous_) previous_=set_(reinterpret_cast<HANDLE>(static_cast<INT_PTR>(-3))); // PMv1
    }
  }
  ~CreeDpiScope(){if(set_&&previous_)set_(previous_);}
  CreeDpiScope(const CreeDpiScope&)=delete;
  CreeDpiScope& operator=(const CreeDpiScope&)=delete;
};
// Query the actual DPI of a hidden PM-aware top-level window on the target monitor.
// Never use the old candidate HWND's DPI when it still lies on another monitor.
inline UINT CreeMonitorDpi(HMONITOR monitor, HWND current) {
  using GetDpi=UINT (WINAPI*)(HWND);
  static auto get=reinterpret_cast<GetDpi>(GetProcAddress(GetModuleHandleW(L"user32.dll"),"GetDpiForWindow"));
  if(!monitor||!get)return 0;
  if(current && MonitorFromWindow(current,MONITOR_DEFAULTTONULL)==monitor) {
    const UINT dpi=get(current);
    if(dpi)return dpi;
  }
  MONITORINFO mi{};mi.cbSize=sizeof(mi);
  if(!GetMonitorInfo(monitor,&mi))return 0;
  CreeDpiScope scope;
  HWND probe=CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE,L"STATIC",L"",
    WS_POPUP,mi.rcMonitor.left+1,mi.rcMonitor.top+1,1,1,nullptr,nullptr,GetModuleHandleW(nullptr),nullptr);
  if(!probe)return 0;
  const UINT dpi=get(probe);
  DestroyWindow(probe);
  return dpi;
}
