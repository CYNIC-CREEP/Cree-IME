// Installed DLL and RichEdit probes. Use disposable profiles (commits learn).
#define UNICODE
#define _UNICODE
#define NOMINMAX
#include <windows.h>
#include <msctf.h>
#include <ctfutb.h>
#pragma comment(lib,"gdi32")
#include <richedit.h>
#include <wrl/client.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <filesystem>
#include <atomic>
#include <thread>
#include <functional>
#include <string>
#include <vector>
#pragma comment(lib, "ole32")
#pragma comment(lib, "oleaut32")
#pragma comment(lib, "user32")
#pragma comment(lib, "uuid")
using Microsoft::WRL::ComPtr;
using Clock = std::chrono::steady_clock;
static void check(bool ok, const char* phase) {
  if (!ok) { std::printf("FAIL %s\n",phase); std::exit(1); }
}
static GUID guid(const wchar_t* text) {
  GUID id{};
  check(SUCCEEDED(CLSIDFromString(text,&id)), "GUID");
  return id;
}
static const GUID cree = guid(L"{E2390AC5-899F-4F8C-9D15-B3F780B6A127}");
static void factory(bool baseline) {
  HMODULE dll=LoadLibraryExW(L"creeime.dll",nullptr,LOAD_LIBRARY_SEARCH_SYSTEM32);
  check(dll!=nullptr,"installed DLL");
  auto unload=reinterpret_cast<HRESULT (STDAPICALLTYPE*)()>(GetProcAddress(dll,"DllCanUnloadNow"));
  auto create=reinterpret_cast<HRESULT (STDAPICALLTYPE*)(REFCLSID,REFIID,void**)>(
      GetProcAddress(dll,"DllGetClassObject"));
  check(create && unload && unload()==S_OK,"clean DLL");
  unsigned retained=0;
  for (int i=0;i<1000;++i) {
    ComPtr<IClassFactory> f;
    check(create(cree,IID_PPV_ARGS(&f))==S_OK,"factory");
    ITfTextInputProcessor* tip=nullptr;
    check(f->CreateInstance(nullptr,IID_PPV_ARGS(&tip))==S_OK,"TSF instance");
    if (tip->Release()!=0) ++retained;
  }
  std::printf("factory=1000 retained=%u can_unload=%d\n",retained,unload()==S_OK);
  check(baseline || (!retained && unload()==S_OK),"COM reference balance");
  if (unload()==S_OK) FreeLibrary(dll);
}
static void pump(int ms) {
  auto end=Clock::now()+std::chrono::milliseconds(ms);
  do {
    MSG msg;
    while (PeekMessageW(&msg,nullptr,0,0,PM_REMOVE)) {
      check(msg.message!=WM_QUIT,"closed");
      TranslateMessage(&msg);
      DispatchMessageW(&msg);
    }
    if (ms) MsgWaitForMultipleObjects(0,nullptr,FALSE,1,QS_ALLINPUT);
  } while (Clock::now()<end);
}
static void stats(const char* name,std::vector<long long> v) {
  std::sort(v.begin(),v.end());
  auto pct=[&](int p){return v[(v.size()*p+99)/100-1];};
  auto over=[&](int ms){return int(v.end()-std::upper_bound(v.begin(),v.end(),ms*1000));};
  std::printf("%s us n=%zu p50=%lld p95=%lld p99=%lld max=%lld >50ms=%d >100ms=%d >200ms=%d\n",
    name,v.size(),pct(50),pct(95),pct(99),v.back(),over(50),over(100),over(200));
}
// Deliberate stalls and one service shutdown are confined to a disposable
// test account. No external keyboard injection, only this thread's TSF manager.
template<class I>
class TestCom : public I {
  LONG refs=1;
protected:
  virtual ~TestCom()=default;
public:
  STDMETHODIMP QueryInterface(REFIID riid,void** out) override {
    if(!out)return E_POINTER;
    *out=nullptr;
    if(riid!=IID_IUnknown && riid!=__uuidof(I))return E_NOINTERFACE;
    *out=static_cast<I*>(this);
    AddRef();
    return S_OK;
  }
  ULONG STDMETHODCALLTYPE AddRef() override {return ++refs;}
  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG left=--refs;
    if(!left)delete this;
    return left;
  }
};

class ReadLock : public TestCom<ITfEditSession> {
  std::function<void()> action;
public:
  bool ran=false;
  explicit ReadLock(std::function<void()> fn):action(std::move(fn)){}
  STDMETHODIMP DoEditSession(TfEditCookie) override {
    ran=true;
    action();
    Sleep(75); // Test-only host read lock. Never runs in the shipping DLL.
    return S_OK;
  }
};
class UIReceiver : public TestCom<ITfUIElementSink> {
public:
  int begun=0,ended=0,updates=0;
  STDMETHODIMP BeginUIElement(DWORD,BOOL* show) override {
    if(!show)return E_POINTER;
    *show=FALSE;
    ++begun;
    return S_OK;
  }
  STDMETHODIMP EndUIElement(DWORD) override {++ended;return S_OK;}
  STDMETHODIMP UpdateUIElement(DWORD) override {++updates;return S_OK;}
};

static void signal_reconnect(){
  std::ofstream("paused.flag") << "idle";
  const auto t=Clock::now();
  while(GetFileAttributesW(L"ready.flag")==INVALID_FILE_ATTRIBUTES) {
    check(Clock::now()-t<std::chrono::seconds(90),"restart handshake");
    pump(20);
  }
}
static BOOL CALLBACK findPanel(HWND h,LPARAM arg){
  if(IsWindowVisible(h) && GetPropW(h,L"CreeIME.CandidateWindow")){
    *reinterpret_cast<HWND*>(arg)=h;
    return FALSE;
  }
  return TRUE;
}

// Exercise the DLL's real window hit-test and Win32 menu on an isolated
// desktop. Only generate navigation keys after finding our own active menu.
static void menuProbe(HWND root,HWND edit,ITfKeystrokeMgr* keys){
  check(std::getenv("RUNNER_ENVIRONMENT") &&
        std::string(std::getenv("RUNNER_ENVIRONMENT"))=="github-hosted","hosted menu fixture");
  auto send=[&](UINT vk){
    LPARAM lp=1|(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC)<<16);
    BOOL eat=FALSE;
    check(keys->TestKeyDown(vk,lp,&eat)==S_OK && eat && keys->KeyDown(vk,lp,&eat)==S_OK && eat,
          "probe key accepted");
    lp|=0xc0000000u;
    if(keys->TestKeyUp(vk,lp,&eat)==S_OK && eat)keys->KeyUp(vk,lp,&eat);
    pump(30);
  };
  for(auto ch:std::wstring(L"TIJIAO"))send(ch);
  HWND panel=nullptr;
  DWORD tid=GetCurrentThreadId();
  EnumThreadWindows(tid,findPanel,reinterpret_cast<LPARAM>(&panel));
  check(panel!=nullptr,"shown TSF panel");
  RECT rc{};
  check(GetClientRect(panel,&rc)!=0,"candidate bounds");
  std::printf("panel %ld x %ld\n",rc.right,rc.bottom);
  const int x=MulDiv(38,GetDpiForWindow(panel),96);
  const int y=rc.bottom/2;
  std::atomic<bool> opened{false};
  std::thread menu([&]{
    for(int i=0;i<200;++i) {
      GUITHREADINFO info{sizeof(info)};
      if(GetGUIThreadInfo(tid,&info) && (info.flags&GUI_INMENUMODE) &&
         info.hwndMenuOwner==panel && GetForegroundWindow()==root) {
        opened=true;
        for (WORD key:{VK_DOWN,VK_DOWN,VK_DOWN,VK_RETURN}) {
          INPUT input[2]{};
          input[0].type=input[1].type=INPUT_KEYBOARD;
          input[0].ki.wVk=input[1].ki.wVk=key;
          input[1].ki.dwFlags=KEYEVENTF_KEYUP;
          check(SendInput(2,input,sizeof(INPUT))==2,"menu navigation");
          Sleep(35);
        }
        return;
      }
      Sleep(10);
    }
    PostMessageW(panel,WM_CANCELMODE,0,0);
  });
  SendMessageW(panel,WM_RBUTTONDOWN,MK_RBUTTON,MAKELPARAM(x,y));
  SendMessageW(panel,WM_RBUTTONUP,0,MAKELPARAM(x,y));
  menu.join();
  pump(80);
  check(opened && GetFocus()==edit,"right-click focus retention");
  std::filesystem::path path(_wgetenv(L"APPDATA"));
  std::ifstream file(path/L"CreeIME"/L"cree-candidates-v036.tsv",std::ios::binary);
  std::string line;
  std::getline(file,line);
  std::printf("synthetic fixture: opened=%d stored=%d value=%s\n",
       opened.load()?1:0,file.is_open()?1:0,line.c_str());
  check(line==u8"tijiao\t提交\thide","hide clicked word");
  send(VK_ESCAPE);
  check(GetWindowTextLengthW(edit)==0,"rule change did not commit");
  std::puts("PASS: real candidate menu, hit target, retained focus and Esc");
}

// Read the actual TSF mode button immediately before the first Chinese key.
// Compare rendered pixels with the system-selected size of the installed icons.
static std::vector<DWORD> pixels(HICON icon) {
  check(icon!=nullptr,"mode icon");
  const int w=GetSystemMetrics(SM_CXSMICON),h=GetSystemMetrics(SM_CYSMICON);
  HDC dc=CreateCompatibleDC(nullptr);
  BITMAPINFO info{};
  info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth=w;info.bmiHeader.biHeight=-h;
  info.bmiHeader.biPlanes=1;info.bmiHeader.biBitCount=32;
  void* bits=nullptr;
  HBITMAP bmp=CreateDIBSection(dc,&info,DIB_RGB_COLORS,&bits,nullptr,0);
  check(dc && bmp && bits,"icon DIB");
  HGDIOBJ prev=SelectObject(dc,bmp);
  auto first=static_cast<DWORD*>(bits);
  std::fill(first,first+w*h,0xffffffffu);
  check(DrawIconEx(dc,0,0,icon,w,h,0,nullptr,DI_NORMAL)!=FALSE,"draw mode icon");
  GdiFlush();
  std::vector<DWORD> result(first,first+w*h);
  SelectObject(dc,prev);DeleteObject(bmp);DeleteDC(dc);DestroyIcon(icon);
  return result;
}

class LanguageMenu final : public TestCom<ITfMenu> {
 public:
  std::vector<UINT> commands;
  std::wstring first;
  STDMETHODIMP AddMenuItem(UINT id,DWORD flags,HBITMAP,HBITMAP,
                           const WCHAR* label,ULONG count,ITfMenu**) override {
    if(flags&TF_LBMENUF_SEPARATOR)return S_OK;
    if(!label || !count)return E_INVALIDARG;
    if(commands.empty())first.assign(label,count);
    commands.push_back(id);
    return S_OK;
  }
};

struct SettingsWindow {
  std::wstring path;
  HWND hwnd=nullptr;
  HANDLE process=nullptr;
  static BOOL CALLBACK find(HWND w,LPARAM arg) {
    if(!IsWindowVisible(w) || GetWindow(w,GW_OWNER))return TRUE;
    DWORD pid=0;GetWindowThreadProcessId(w,&pid);
    HANDLE p=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION|SYNCHRONIZE,FALSE,pid);
    if(!p)return TRUE;
    auto& self=*reinterpret_cast<SettingsWindow*>(arg);
    wchar_t image[MAX_PATH]{};DWORD size=_countof(image);
    if(QueryFullProcessImageNameW(p,0,image,&size) && !_wcsicmp(image,self.path.c_str())){
      self.hwnd=w;self.process=p;return FALSE;
    }
    CloseHandle(p);
    return TRUE;
  }
  bool visible(){EnumWindows(find,reinterpret_cast<LPARAM>(this));return hwnd!=nullptr;}
  // The native window can precede the WebView. Its existing draft
  // capability is published only after the listeners are registered.
  void waitUntilReady(){
    check(hwnd && process,"verified settings process");
    const DWORD pid=GetProcessId(process);
    const auto name=std::wstring(L"CreeIMESettingsAutoDraft-")+std::to_wstring(pid);
    for(int i=0;i<300;++i){
      check(WaitForSingleObject(process,0)==WAIT_TIMEOUT,"settings alive before close");
      HANDLE ready=OpenMutexW(SYNCHRONIZE,FALSE,name.c_str());
      if(ready){CloseHandle(ready);return;}
      pump(100);
    }
    check(false,"settings never published readiness");
  }
  ~SettingsWindow(){if(process)CloseHandle(process);}
};

// A temporary hosted user only. The real popup runs a nested message loop.
// Sending END/Enter must open settings, not commit or silently save a name.
static void nameMenuProbe(HWND root,HWND edit,ITfKeystrokeMgr* keys){
  check(std::getenv("GITHUB_ACTIONS") && std::string(std::getenv("GITHUB_ACTIONS"))=="true" &&
        std::getenv("RUNNER_ENVIRONMENT") &&
        std::string(std::getenv("RUNNER_ENVIRONMENT"))=="github-hosted" &&
        std::getenv("CREE_DISPOSABLE_TSF_TEST") &&
        std::string(std::getenv("CREE_DISPOSABLE_TSF_TEST"))=="1","disposable name fixture");
  wchar_t base[MAX_PATH]{};
  check(GetEnvironmentVariableW(L"ProgramFiles",base,_countof(base))>0,"name settings folder");
  SettingsWindow settings{std::wstring(base)+L"\\Cree IME\\CreeIMESettings.exe"};
  check(!settings.visible(),"no preexisting settings");
  check(_wgetenv(L"APPDATA")!=nullptr,"name fixture profile");
  const auto library=std::filesystem::path(_wgetenv(L"APPDATA"))/L"CreeIME"/L"cree_names.yaml";
  auto snapshot=[&](){
    std::string value;
    if(std::filesystem::exists(library)){
      check(std::filesystem::is_regular_file(library) &&
            std::filesystem::file_size(library)<=2*1024*1024,"bounded name fixture");
      std::ifstream in(library,std::ios::binary);
      check(in.is_open(),"read name fixture");
      value.push_back('1');
      value.append(std::istreambuf_iterator<char>(in),std::istreambuf_iterator<char>());
    }
    return value;
  };
  const auto before=snapshot();
  auto send=[&](UINT vk){
    BOOL eat=FALSE;
    LPARAM lp=1|(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC)<<16);
    check(keys->TestKeyDown(vk,lp,&eat)==S_OK && eat && keys->KeyDown(vk,lp,&eat)==S_OK && eat,
          "name key accepted");
    lp|=0xc0000000u;
    if(keys->TestKeyUp(vk,lp,&eat)==S_OK && eat)keys->KeyUp(vk,lp,&eat);
    pump(40);
  };
  check(GetWindowTextLengthW(edit)==0 && GetFocus()==edit,"empty name fixture");
  for(auto k:std::wstring(L"ZHANGWEI"))send(k);
  const DWORD tid=GetCurrentThreadId();
  HWND panel=nullptr;
  EnumThreadWindows(tid,findPanel,reinterpret_cast<LPARAM>(&panel));
  RECT rc{};
  check(panel && GetClientRect(panel,&rc) && GetForegroundWindow()==root,"name candidate shown");
  const int x=MulDiv(38,GetDpiForWindow(panel),96);
  const int y=rc.bottom/2;
  const auto timeout=SetTimer(nullptr,0,6000,[](HWND,UINT,UINT_PTR,DWORD){EndMenu();});
  check(timeout!=0,"name menu watchdog");
  std::atomic<bool> sent{false};
  std::thread choose([&]{
    auto ours=[&](){
      GUITHREADINFO info{sizeof(info)};
      return GetGUIThreadInfo(tid,&info) && (info.flags&GUI_INMENUMODE) &&
             info.hwndMenuOwner==panel && GetForegroundWindow()==root;
    };
    for(int i=0;i<250;++i){
      if(ours()){
        // End alone can dismiss the tracked popup without selecting a command.
        // Navigate the five enabled entries, the same path as menuProbe.
        for(WORD key:{VK_DOWN,VK_DOWN,VK_DOWN,VK_DOWN,VK_DOWN,VK_RETURN}){
          if(!ours())return;
          INPUT inputs[2]{};
          inputs[0].type=inputs[1].type=INPUT_KEYBOARD;
          inputs[0].ki.wVk=inputs[1].ki.wVk=key;
          inputs[1].ki.dwFlags=KEYEVENTF_KEYUP;
          check(SendInput(2,inputs,sizeof(INPUT))==2,"navigate name menu");
          Sleep(55);
        }
        sent=true;
        return;
      }
      Sleep(10);
    }
    PostMessageW(panel,WM_CANCELMODE,0,0);
  });
  SendMessageW(panel,WM_RBUTTONDOWN,MK_RBUTTON,MAKELPARAM(x,y));
  SendMessageW(panel,WM_RBUTTONUP,0,MAKELPARAM(x,y));
  KillTimer(nullptr,timeout);
  choose.join();
  check(sent,"name popup selected");
  for(int i=0;i<400 && !settings.visible();++i)pump(100);
  check(settings.hwnd && settings.process,"installed name editor opened");
  settings.waitUntilReady();
  DWORD pid=0;GetWindowThreadProcessId(settings.hwnd,&pid);
  check(pid && pid==GetProcessId(settings.process) && PostMessageW(settings.hwnd,WM_CLOSE,0,0),
        "close verified name editor");
  for(int i=0;i<150 && WaitForSingleObject(settings.process,0)==WAIT_TIMEOUT;++i)pump(100);
  check(WaitForSingleObject(settings.process,0)==WAIT_OBJECT_0,"name editor exited");
  SetForegroundWindow(root);SetFocus(edit);pump(200);
  HWND visible=nullptr;
  EnumThreadWindows(tid,findPanel,reinterpret_cast<LPARAM>(&visible));
  if(visible)send(VK_ESCAPE);
  check(!GetWindowTextLengthW(edit),"menu did not commit to document");
  check(snapshot()==before,"draft did not change name directory");
  std::puts("PASS: right-click name menu opens verified settings without commit or save");
}

static void checkLanguageBarMenu(ITfLangBarItemButton* button,ITfThreadMgr* manager,HWND edit) {
  check(std::getenv("RUNNER_ENVIRONMENT") &&
        std::string(std::getenv("RUNNER_ENVIRONMENT"))=="github-hosted" &&
        std::getenv("GITHUB_ACTIONS"),"hosted language-bar fixture");
  ComPtr<LanguageMenu> menu;
  menu.Attach(new LanguageMenu);
  check(button->InitMenu(menu.Get())==S_OK && menu->commands.size()==4 &&
        menu->commands.front()==40008 && (menu->first==L"Cree IME 设置" ||
        menu->first==L"Cree IME 設定" || menu->first==L"Cree IME Settings"),"TSF settings entry");
  ComPtr<ITfDocumentMgr> previous,empty;
  check(manager->GetFocus(&previous)==S_OK && previous &&
        manager->CreateDocumentMgr(&empty)==S_OK && manager->SetFocus(empty.Get())==S_OK,
        "switch TSF to document without an editor view");
  const DWORD tid=GetCurrentThreadId();
  const auto root=GetAncestor(edit,GA_ROOT);
  // Keep failures bounded even if a future popup stops reporting its owner.
  const auto timeout=SetTimer(nullptr,0,5000,[](HWND,UINT,UINT_PTR,DWORD){EndMenu();});
  check(timeout!=0,"mode menu watchdog");
  std::atomic<bool> finished{false},observed{false};
  std::thread cancel([&]{
    for(int i=0;i<400 && !finished;++i){
      GUITHREADINFO info{sizeof(info)};
      if(GetGUIThreadInfo(tid,&info) && (info.flags&GUI_INMENUMODE) &&
         info.hwndMenuOwner && GetWindowThreadProcessId(info.hwndMenuOwner,nullptr)==tid){
        observed=info.hwndMenuOwner!=root && !IsWindowVisible(info.hwndMenuOwner);
        PostMessageW(info.hwndMenuOwner,WM_CANCELMODE,0,0);
      }
      Sleep(10);
    }
  });
  RECT area{80,80,104,104};
  const auto hr=button->OnClick(TF_LBI_CLK_RIGHT,POINT{90,90},&area);
  KillTimer(nullptr,timeout);
  finished=true;
  cancel.join();
  check(hr==S_OK && observed,"mode right-click without a focused editor");
  wchar_t path[MAX_PATH]{};
  check(GetEnvironmentVariableW(L"ProgramFiles",path,_countof(path))>0,"settings folder");
  SettingsWindow settings{std::wstring(path)+L"\\Cree IME\\CreeIMESettings.exe"};
  check(!settings.visible(),"cancel menu leaves settings closed");
  check(button->OnMenuSelect(menu->commands.front())==S_OK,"TSF settings command");
  for(int i=0;i<400 && !settings.visible();++i)pump(100);
  check(settings.hwnd && settings.process,"installed settings window visible");
  settings.waitUntilReady();
  DWORD pid=0;GetWindowThreadProcessId(settings.hwnd,&pid);
  check(pid && pid==GetProcessId(settings.process) && PostMessageW(settings.hwnd,WM_CLOSE,0,0),
        "close only the verified settings window");
  for(int i=0;i<150 && WaitForSingleObject(settings.process,0)==WAIT_TIMEOUT;++i)pump(100);
  check(WaitForSingleObject(settings.process,0)==WAIT_OBJECT_0,"settings closed normally");
  check(manager->SetFocus(previous.Get())==S_OK,"restore TSF document");
  std::puts("PASS: right-click without editor view, cancel and open verified settings from TSF menu");
}

static void punctuationProbe(ITfThreadMgr* manager,ITfKeystrokeMgr* keys,HWND edit,bool englishPunct){
  ComPtr<ITfLangBarItemMgr> items;
  check(SUCCEEDED(manager->QueryInterface(IID_PPV_ARGS(&items))),"language bar manager");
  ComPtr<ITfLangBarItem> item;
  auto mode=guid(L"{2C77A81E-41CC-4178-A3A7-5F8A987568E6}");
  check(SUCCEEDED(items->GetItem(mode,&item)) && item,"input mode item");
  ComPtr<ITfLangBarItemButton> button;
  check(SUCCEEDED(item.As(&button)),"input mode button");
  auto icon=[&](){
    HICON h=nullptr;
    check(button->GetIcon(&h)==S_OK,"read icon");
    return pixels(h);
  };
  auto reference=[](const wchar_t* name){
    wchar_t program[MAX_PATH]{};
    check(GetEnvironmentVariableW(L"ProgramFiles",program,MAX_PATH)>0,"program directory");
    auto file=std::filesystem::path(program)/L"Cree IME"/L"data"/L"icons"/name;
    return pixels((HICON)LoadImageW(nullptr,file.c_str(),IMAGE_ICON,GetSystemMetrics(SM_CXSMICON),
                                  GetSystemMetrics(SM_CYSMICON),LR_LOADFROMFILE));
  };
  const auto cn=reference(L"cree_cn.ico"),en=reference(L"cree_en.ico");
  check(cn!=en && icon()==cn,"initial Chinese icon");
  auto tap=[&](WPARAM vk) {
    LPARAM down=1|(MapVirtualKeyW(static_cast<UINT>(vk),MAPVK_VK_TO_VSC)<<16),up=down|0xc0000000u;
    BOOL eat=FALSE;
    HRESULT tested=keys->TestKeyDown(vk,down,&eat);
    check(SUCCEEDED(tested),"test key down");
    if(tested==S_OK && eat) {
      check(keys->KeyDown(vk,down,&eat)==S_OK,"key down");
    } else if (vk==VK_OEM_COMMA) {
      // English punctuation deliberately passes through the TIP. A real
      // message loop translates that unconsumed key for the focused control.
      MSG msg{edit,WM_KEYDOWN,vk,down};
      check(TranslateMessage(&msg)!=FALSE,"translate unconsumed comma");
      DispatchMessageW(&msg);
    }
    if(keys->TestKeyUp(vk,up,&eat)==S_OK && eat)
      check(keys->KeyUp(vk,up,&eat)==S_OK,"key up");
    pump(75);
  };
  auto toggle=[&](){RECT area{};check(button->OnClick(TF_LBI_CLK_LEFT,POINT{},&area)==S_OK,"toggle mode");};
  toggle();check(icon()==en,"English icon");
  tap(VK_ESCAPE); // a normal response while in the English schema
  check(icon()==en,"English icon after response");
  toggle();
  const auto immediately=icon();
  pump(100);
  const auto idle=icon();
  std::printf("before first key: immediate CN=%d idle CN=%d idle EN=%d\n",immediately==cn,idle==cn,idle==en);
  check(GetWindowTextLengthW(edit)==0,"no text on mode change");
  tap(VK_OEM_COMMA);
  wchar_t text[8]{};
  GetWindowTextW(edit,text,8);
  std::printf("after key: CN=%d comma U+%04x\n",icon()==cn,unsigned(text[0]));
  check(text[0]==(englishPunct ? L',' : L'，') && !text[1],"actual per-app punctuation");
  check(icon()==cn,"Chinese icon after punctuation");
  tap(VK_SHIFT);check(icon()==en,"Shift enters English");
  tap(VK_SHIFT);check(icon()==cn,"Shift returns to Chinese before input");
  check(immediately==cn && idle==cn,"Chinese icon must precede first key");
  std::puts("PASS: mode button pixels, Shift and independent punctuation");
  auto chord=[&](const std::vector<UINT>& symbols){
    BYTE saved[256]{},held[256]{};
    check(GetKeyboardState(saved)!=FALSE,"read thread keyboard");
    std::copy(saved,saved+256,held);
    held[VK_SHIFT]=held[VK_LSHIFT]=0x80;
    check(SetKeyboardState(held)!=FALSE,"hold Shift");
    LPARAM shift=1|(0x2a<<16);
    BOOL consumed=FALSE;
    if(keys->TestKeyDown(VK_SHIFT,shift,&consumed)==S_OK && consumed)
      check(keys->KeyDown(VK_SHIFT,shift,&consumed)==S_OK,"Shift down");
    for(auto vk:symbols){
      check(SetKeyboardState(held)!=FALSE,"keep Shift held");
      tap(vk);
    }
    check(SetKeyboardState(saved)!=FALSE,"restore keyboard");
    if(keys->TestKeyUp(VK_SHIFT,shift|0xc0000000u,&consumed)==S_OK && consumed)
      check(keys->KeyUp(VK_SHIFT,shift|0xc0000000u,&consumed)==S_OK,"Shift up");
    pump(80);
  };
  auto checkText=[&](const wchar_t* value){
    wchar_t actual[128]{};GetWindowTextW(edit,actual,128);
    check(std::wstring(actual)==value,"mixed punctuation text");
    check(icon()==cn,"mixed symbol must leave Chinese active");
  };
  SetWindowTextW(edit,L"");pump(50);
  for(auto k:std::wstring(L"NIHAO"))tap(k);
  chord({VK_OEM_MINUS});checkText(L"nihao_");
  for(auto k:std::wstring(L"FUNC"))tap(k);
  chord({'9','0'});checkText(L"nihao_func()");
  if(!englishPunct){chord({VK_OEM_MINUS});checkText(L"nihao_func()——");}
  for(auto k:std::wstring(L"NIHAO "))tap(k);
  checkText(englishPunct?L"nihao_func()你好":L"nihao_func()——你好");
  std::puts("PASS: real TSF raw word + Shift punctuation, paired parentheses and normal Chinese commit");
  // This inline RichEdit fixture used to hide the panel as soon as the
  // English dictionary ran out of completions. Check every prefix.
  auto pending=[&](){
    HWND panel=nullptr;
    EnumThreadWindows(GetCurrentThreadId(),findPanel,reinterpret_cast<LPARAM>(&panel));
    check(panel && GetFocus()==edit && icon()==cn,"capital composition remains visible in Chinese");
  };
  SetWindowTextW(edit,L"");pump(50);
  chord({'M','A'});pending();tap(VK_SPACE);checkText(L"MA");
  chord({'M'});pending();
  for(auto k:std::wstring(L"ABCXZ")){tap(k);pending();}
  tap(VK_BACK);pending();tap(VK_SPACE);checkText(L"MAMabcx");
  chord({'M'});tap('Z');pending();tap(VK_ESCAPE);checkText(L"MAMabcx");
  for(auto k:std::wstring(L"QUERENG DAIQUERENG "))tap(k);
  checkText(L"MAMabcx确认待确认");
  std::puts("PASS: real TSF uppercase literal, visible mixed-case prefixes, cancel and corrected pinyin");
  if(!englishPunct)checkLanguageBarMenu(button.Get(),manager,edit);
}

// Only in a disposable RichEdit host. No synthetic OS keyboard events.
struct FrameProbeCounters {
  HANDLE map=nullptr;
  const LONG64* data=nullptr;
  explicit FrameProbeCounters(DWORD pid) {
    const auto name=std::wstring(L"Local\\CreeIME.Perf.v035.")+std::to_wstring(pid);
    map=OpenFileMappingW(FILE_MAP_READ,FALSE,name.c_str());
    if(map)data=static_cast<const LONG64*>(MapViewOfFile(map,FILE_MAP_READ,0,0,704*8));
    check(data && data[0]>=38,"expected service and host counters");
  }
  long long total(int phase) const {return data[64+phase*20+19];}
  ~FrameProbeCounters(){if(data)UnmapViewOfFile(data);if(map)CloseHandle(map);}
};

static void firstFrame(ITfKeystrokeMgr* keys,HWND edit){
  wchar_t pid[32]{};
  check(GetEnvironmentVariableW(L"CREE_TEST_PID",pid,32)>0,"service PID");
  FrameProbeCounters local(GetCurrentProcessId()),server(wcstoul(pid,nullptr,10));
  auto visible=[](){
    HWND h=nullptr;
    EnumThreadWindows(GetCurrentThreadId(),findPanel,reinterpret_cast<LPARAM>(&h));
    RECT rect{};
    return h && GetWindowRect(h,&rect) && !IsRectEmpty(&rect);
  };
  auto down=[&](UINT vk){
    check(GetFocus()==edit,"first-key focus");
    LPARAM lp=1|(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC)<<16);
    BOOL eat=FALSE;
    check(keys->TestKeyDown(vk,lp,&eat)==S_OK && eat &&
          keys->KeyDown(vk,lp,&eat)==S_OK && eat,"first-key accepted");
  };
  auto up=[&](UINT vk){
    LPARAM lp=1|(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC)<<16)|0xc0000000u;
    BOOL eat=FALSE;
    if(keys->TestKeyUp(vk,lp,&eat)==S_OK && eat)
      check(keys->KeyUp(vk,lp,&eat)==S_OK,"first-key release");
  };
  auto waitFor=[&](const auto& done){
    const auto end=Clock::now()+std::chrono::seconds(2);
    while(!done() && Clock::now()<end){
      pump(0);
      if(!done())MsgWaitForMultipleObjectsEx(0,nullptr,1,QS_ALLINPUT,MWMO_INPUTAVAILABLE);
    }
    check(done(),"first frame or committed text missing");
  };
  auto take=[&](){
    return std::vector<long long>{local.total(2),server.total(10),server.total(11),
      local.total(3),local.total(6),local.total(8),local.total(9),local.total(27),
      local.total(23),local.total(4),local.total(5),local.total(19),local.data[20],
      local.data[25],local.total(7),local.total(21)};
  };
  std::printf("host revision=%lld targets before input=%lld prepared=%lld prepare_us=%lld\n",
              local.data[0],local.data[25],local.data[46],local.data[47]);
  check(local.data[46]<=1,"preparation is one-shot");
  std::wstring expected;
  std::vector<long long> warm;
  for(int i=0;i<21;++i){
    check(!visible(),"no old candidate frame");
    auto delta=take();
    auto start=Clock::now();
    down('N');
    auto key=Clock::now();
    waitFor(visible);
    auto end=Clock::now();
    auto now=take();
    for(size_t k=0;k<now.size();k++)now[k]-=delta[k];
    auto elapsed=std::chrono::duration_cast<std::chrono::microseconds>(end-start).count();
    if(i)warm.push_back(elapsed);
    std::printf("first-frame sample=%d visible=%lld keydown=%lld",i,elapsed,
      std::chrono::duration_cast<std::chrono::microseconds>(key-start).count());
    const char* labels[]={"ipc","engine","reply","position","extent","refresh","paint","layout",
                          "publish","queue","apply","parse","frames","targets","inline","ensure"};
    for(size_t k=0;k<now.size();k++)std::printf(" %s=%lld",labels[k],now[k]);
    std::puts("");
    check(now[12]>0,"visible window must contain a newly published frame");
    if(local.data[0]>=39)check(now[12]==1,"no duplicate frame before first visibility");
    up('N');
    for(auto k:std::wstring(L"IHAO ")){down(k);up(k);pump(0);}
    expected+=L"你好";
    waitFor([&](){wchar_t actual[128]{};GetWindowTextW(edit,actual,128);
      return !visible() && expected==actual;});
    pump(10);
  }
  stats("subsequent-first-frame",warm);
  check(!local.data[21] && !local.data[17] && !local.data[18],"frame and edit balance");
}

// A focused, wrapped RichEdit document with the insertion point near its
// right edge. Inspect only synthetic text and the TIP's own candidate HWND.
static void wrapProbe(ITfKeystrokeMgr* keys,HWND edit,bool requireStable) {
  SendMessageW(edit,EM_SETTARGETDEVICE,0,0);
  SendMessageW(edit,WM_SETFONT,(WPARAM)GetStockObject(ANSI_FIXED_FONT),TRUE);
  auto text=[&](){
    wchar_t value[4096]{};
    GetWindowTextW(edit,value,4096);
    return std::wstring(value);
  };
  auto panel=[](){
    HWND w=nullptr;
    EnumThreadWindows(GetCurrentThreadId(),findPanel,reinterpret_cast<LPARAM>(&w));
    return w;
  };
  auto send=[&](UINT vk){
    check(GetFocus()==edit,"wrap focus");
    LPARAM d=1|(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC)<<16);
    BOOL eat=FALSE;
    check(keys->TestKeyDown(vk,d,&eat)==S_OK && eat && keys->KeyDown(vk,d,&eat)==S_OK && eat,"wrap down");
    LPARAM u=d|0xc0000000u;
    if(keys->TestKeyUp(vk,u,&eat)==S_OK&&eat)check(keys->KeyUp(vk,u,&eat)==S_OK,"wrap up");
    pump(8);
  };
  auto scroll=[&](){POINT p{};SendMessageW(edit,EM_GETSCROLLPOS,0,reinterpret_cast<LPARAM>(&p));return p.y;};
  for(int j=0;j<3;++j){
    std::wstring content;
    for(int i=0;i<45;++i)content+=L"test line\r";
    SIZE ch{};auto dc=GetDC(edit);
    auto old=SelectObject(dc,GetStockObject(ANSI_FIXED_FONT));
    GetTextExtentPoint32W(dc,L"a",1,&ch);
    SelectObject(dc,old);ReleaseDC(edit,dc);
    RECT room{};SendMessageW(edit,EM_GETRECT,0,(LPARAM)&room);
    const auto length=std::max(10L,(room.right-room.left)/std::max(ch.cx,1L)-4-j*2);
    content.append(length,L'x');content+=L' ';
    SetWindowTextW(edit,content.c_str());
    SendMessageW(edit,EM_SETSEL,0x7fffffff,0x7fffffff);
    SendMessageW(edit,EM_SCROLLCARET,0,0);
    pump(70);
    auto base=text();
    auto initial=scroll(),prevScroll=initial;
    int shifts=0,moves=0,miss=0,changed=0,rewrites=0,clamps=0;
    RECT prev{};bool positioned=false;
    std::wstring lastText=base;
    auto step=[&](UINT vk){
      send(vk);
      auto s=scroll();if(s!=prevScroll)++shifts;prevScroll=s;
      auto now=text();
      if(now!=base)++changed;
      if(now!=lastText)++rewrites;
      lastText=now;
      HWND w=panel();RECT r{};
      if(!w || !GetWindowRect(w,&r)){++miss;return;}
      if(positioned && (abs(r.top-prev.top)>8 || abs(r.left-prev.left)>50)){
        MONITORINFO m{};m.cbSize=sizeof(m);
        check(GetMonitorInfoW(MonitorFromWindow(w,MONITOR_DEFAULTTONEAREST),&m)!=FALSE,"host display");
        bool clamp=r.top==prev.top && r.left<prev.left &&
          prev.left+(r.right-r.left)>m.rcWork.right && r.right<=m.rcWork.right+1;
        std::printf("wrap reposition dx=%ld dy=%ld width=%ld clamp=%d\n",r.left-prev.left,r.top-prev.top,r.right-r.left,clamp);
        if(clamp)++clamps;else ++moves;
      }
      prev=r;positioned=true;
    };
    step('N');
    std::wstring tail=L"IHAOWOMENJINTIAN";
    for(int loop=0;loop<3;++loop){
      for(auto c:tail)step(c);
      for(size_t i=0;i<tail.size();++i)step(VK_BACK);
    }
    send(VK_ESCAPE);pump(40);
    std::printf("wrap trial=%d width=%ld scroll=%d jumps=%d gaps=%d changed=%d rewrites=%d clamps=%d cancel=%d\n",
          j,length,shifts,moves,miss,changed,rewrites,clamps,text()==base);
    std::fflush(stdout);
    check(text()==base && !panel(),"escape preserves document and hides panel");
    if(requireStable)check(positioned && !shifts && !moves && !miss && !rewrites,"stable external preedit");
    for(auto c:std::wstring(L"NIHAO "))send(c);
    pump(60);
    check(text()==base+L"你好" && !panel(),"wrapped line commits once");
  }
  // Compare the layered window itself on the disposable account. Capture only
  // this test process's synthetic candidate frame, never a user's desktop.
  const char* frame=std::getenv("CREE_WRAP_CAPTURE");
  if(frame && *frame){
    check(std::getenv("GITHUB_ACTIONS") && std::getenv("RUNNER_ENVIRONMENT") &&
          std::string(std::getenv("RUNNER_ENVIRONMENT"))=="github-hosted","hosted candidate image");
    SetWindowTextW(edit,L"");pump(80);
    for(auto k:std::wstring(L"YINYING"))send(k);
    pump(160);
    HWND window=panel();RECT rect{};DWORD pid=0;
    check(window && GetWindowThreadProcessId(window,&pid) && pid==GetCurrentProcessId() &&
          GetWindowRect(window,&rect) && IsWindowVisible(window),"own candidate HWND");
    const int w=rect.right-rect.left,h=rect.bottom-rect.top;
    check(w>0 && w<=2048 && h>0 && h<=768,"bounded frame");
    HDC screen=GetDC(nullptr),copy=CreateCompatibleDC(screen);
    BITMAPINFO format{};auto& info=format.bmiHeader;
    info.biSize=sizeof(info);info.biWidth=w;info.biHeight=-h;
    info.biPlanes=1;info.biBitCount=32;info.biCompression=BI_RGB;
    void* data=nullptr;
    HBITMAP image=CreateDIBSection(copy,&format,DIB_RGB_COLORS,&data,nullptr,0);
    check(screen && copy && image && data,"frame DIB");
    auto original=SelectObject(copy,image);
    check(BitBlt(copy,0,0,w,h,screen,rect.left,rect.top,SRCCOPY|CAPTUREBLT)!=FALSE,"frame capture");
    GdiFlush();
    BITMAPFILEHEADER file{};file.bfType=0x4D42;
    file.bfOffBits=sizeof(file)+sizeof(info);file.bfSize=file.bfOffBits+w*h*4;
    std::ofstream out(std::string(frame)=="prior"?"prior.bmp":"updated.bmp",std::ios::binary);
    out.write(reinterpret_cast<const char*>(&file),sizeof(file));
    out.write(reinterpret_cast<const char*>(&info),sizeof(info));
    out.write(static_cast<const char*>(data),w*h*4);out.close();
    SelectObject(copy,original);DeleteObject(image);DeleteDC(copy);ReleaseDC(nullptr,screen);
    check(out.good(),"save frame");
    send(VK_ESCAPE);
  }
  if(requireStable){
    SetWindowTextW(edit,L"selected");SendMessageW(edit,EM_SETSEL,1,4);pump(50);
    send('N');send('I');send(VK_ESCAPE);pump(40);
    check(text()==L"selected" && !panel(),"Notepad cancellation preserves selected text");
    std::puts("PASS: external Notepad selection preserved on Escape");
  }
}

// A clean synthetic profile from --ci-personal. The old version must not
// be able to pass merely by rendering initials in the settings list.
static void nameInitials(ITfKeystrokeMgr* keys,HWND edit,bool restarted) {
  check(std::getenv("GITHUB_ACTIONS") && std::getenv("RUNNER_ENVIRONMENT") &&
        std::string(std::getenv("RUNNER_ENVIRONMENT"))=="github-hosted","hosted name rankings");
  auto key=[&](UINT vk){
    check(GetFocus()==edit,"name initials focus");
    LPARAM lp=1|(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC)<<16);BOOL eat=FALSE;
    check(keys->TestKeyDown(vk,lp,&eat)==S_OK && eat && keys->KeyDown(vk,lp,&eat)==S_OK && eat,"initials key accepted");
    lp|=0xc0000000u;
    if(keys->TestKeyUp(vk,lp,&eat)==S_OK && eat)
      check(keys->KeyUp(vk,lp,&eat)==S_OK,"initials key up");
    pump(35);
  };
  std::wstring expected;
  auto confirm=[&](const wchar_t* code,const wchar_t* output,const char* why){
    for(wchar_t ch:std::wstring(code))key(ch);
    expected+=output;
    wchar_t value[256]{};
    for(int i=0;i<50;++i){
      GetWindowTextW(edit,value,256);
      if(expected==value)return;
      pump(20);
    }
    check(false,why);
  };
  if(!restarted){
    key('Y');key('J');key(VK_ESCAPE);
    check(!GetWindowTextLengthW(edit),"Escape does not commit or learn an initial");
    confirm(L"YJ4",L"袁菁","choose fourth homophone");
  }
  confirm(L"YJ3",L"袁菁","initials retain two ordinary words and promote selected name");
  confirm(L"YUANJING ",L"袁菁","full spelling shares preference");
  confirm(L"HJF3",L"韩锦帆","three-letter initials");
  std::puts(restarted?"PASS: personal initials persisted across server restart":"PASS: actual TSF initials selection and full spelling ranking");
}

// Keep the host responsible for deletion. The IME may undo learning, but it
// must not consume BackSpace or manufacture a document edit of its own.
static void undoLearning(ITfKeystrokeMgr* keys, HWND edit) {
  check(std::getenv("RUNNER_ENVIRONMENT") &&
        std::string(std::getenv("RUNNER_ENVIRONMENT"))=="github-hosted",
        "disposable correction fixture");
  auto press=[&](UINT vk){
    check(GetFocus()==edit,"correction focus");
    LPARAM lp=1|(MapVirtualKeyW(vk,MAPVK_VK_TO_VSC)<<16);
    BOOL eat=FALSE;
    HRESULT hr=keys->TestKeyDown(vk,lp,&eat);
    if(vk==VK_BACK){
      check(SUCCEEDED(hr) && !eat,"BackSpace belongs to editor");
      // RichEdit handles BackSpace on WM_KEYDOWN. WM_CHAR alone leaves
      // the document intact. Dispatch the same unconsumed key as a host.
      SendMessageW(edit,WM_KEYDOWN,vk,lp);
      SendMessageW(edit,WM_CHAR,L'\b',lp);
    }else{
      check(hr==S_OK && eat && keys->KeyDown(vk,lp,&eat)==S_OK && eat,"correction key accepted");
    }
    lp|=0xc0000000u;
    if(keys->TestKeyUp(vk,lp,&eat)==S_OK && eat)
      check(keys->KeyUp(vk,lp,&eat)==S_OK,"correction key up");
    if(vk==VK_BACK && !eat)SendMessageW(edit,WM_KEYUP,vk,lp);
    pump(30);
  };
  int step=0;
  auto expect=[&](const wchar_t* expected){
    ++step;
    wchar_t value[128]{};
    for(int i=0;i<50;++i){
      GetWindowTextW(edit,value,128);
      if(std::wstring(expected)==value)return;
      pump(15);
    }
    std::printf("correction fixture step=%d expected=%zu actual=%zu\n",
                step,std::wstring(expected).size(),std::wstring(value).size());
    check(false,"unexpected text after correction");
  };
  for(int i=0;i<3;++i) {
    for(wchar_t k:std::wstring(L"TIJIAO2"))press(k);
    expect(L"体教");
    press(VK_BACK);expect(L"体");
    press(VK_BACK);expect(L"");
  }
  for(wchar_t k:std::wstring(L"TIJIAO "))press(k);
  expect(L"提交");
  std::puts("PASS: real TSF three immediate corrections, six editor backspaces, normal first choice");
}

static int host(const std::wstring& mode) {
  bool microsoft=mode==L"--pinyin";
  GUID cls=microsoft?guid(L"{81D4E9C9-1D3B-41BC-9E6C-4B40BF79E35E}"):cree;
  GUID profile=guid(microsoft?L"{FA550B04-5AD7-411F-A5AC-CA038EC515D7}":
                               L"{A9F405E1-6325-4B2D-87AF-BA2981D4E730}");
  ComPtr<ITfThreadMgr> manager;
  ComPtr<ITfInputProcessorProfileMgr> profiles;
  ComPtr<ITfKeystrokeMgr> keys;
  TfClientId client;
  check(SUCCEEDED(CoCreateInstance(CLSID_TF_ThreadMgr,nullptr,CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(&manager))) && SUCCEEDED(manager->Activate(&client)) &&
        SUCCEEDED(manager.As(&keys)),"TSF manager");
  check(SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles,nullptr,
        CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&profiles))),"profiles");
  ComPtr<ITfInputProcessorProfiles> languages;
  check(SUCCEEDED(profiles.As(&languages)),"TSF language profiles");
  HRESULT enable=languages->EnableLanguageProfile(cls,0x804,profile,TRUE);
  HRESULT change=languages->ChangeCurrentLanguage(0x804);
  std::printf("enable=%08lx language=%08lx\n",enable,change);
  pump(200);
  HRESULT hr=profiles->ActivateProfile(TF_PROFILETYPE_INPUTPROCESSOR,0x804,cls,profile,
      nullptr,TF_IPPMF_ENABLEPROFILE|TF_IPPMF_FORPROCESS);
  pump(500);
  TF_INPUTPROCESSORPROFILE active{};
  if (FAILED(hr) || profiles->GetActiveProfile(GUID_TFCAT_TIP_KEYBOARD,&active)!=S_OK ||
      active.clsid!=cls || active.guidProfile!=profile) {
    std::printf("UNAVAILABLE profile activation hr=0x%08lx\n",hr);
    return 2;
  }
  std::printf("active=%s\n",microsoft?"Microsoft Pinyin":"Cree");
  check(LoadLibraryW(L"msftedit.dll")!=nullptr,"RichEdit");
  HWND root=CreateWindowW(L"STATIC",L"Cree TSF test",WS_OVERLAPPEDWINDOW|WS_VISIBLE,
      CW_USEDEFAULT,CW_USEDEFAULT,600,240,nullptr,nullptr,GetModuleHandle(nullptr),nullptr);
  HWND edits[2]{};
  for (int i=0;i<2;++i) {
    edits[i]=CreateWindowW(L"RICHEDIT50W",L"",WS_VISIBLE|WS_CHILD|WS_BORDER|ES_MULTILINE,
        8,8+90*i,550,80,root,nullptr,GetModuleHandle(nullptr),nullptr);
    check(edits[i]!=nullptr,"RichEdit control");
    SendMessageW(edits[i],EM_SETEDITSTYLE,SES_USECTF,SES_USECTF);
    const auto opts=SendMessageW(edits[i],EM_GETLANGOPTIONS,0,0);
    SendMessageW(edits[i],EM_SETLANGOPTIONS,0,opts & ~IMF_AUTOKEYBOARD);
    std::printf("ctf style=%d\n",!!(SendMessageW(edits[i],EM_GETEDITSTYLE,0,0)&SES_USECTF));
  }
  SetForegroundWindow(root);
  SetFocus(edits[0]);
  pump(200);
  hr=languages->ActivateLanguageProfile(cls,0x804,profile);
  std::printf("language profile hr=%08lx\n",hr);
  pump(400);
  ComPtr<ITfCompartmentMgr> modes;
  check(SUCCEEDED(manager.As(&modes)),"compartment manager");
  for (auto id : {GUID_COMPARTMENT_KEYBOARD_OPENCLOSE, GUID_COMPARTMENT_KEYBOARD_INPUTMODE_CONVERSION}) {
    ComPtr<ITfCompartment> mode;
    check(SUCCEEDED(modes->GetCompartment(id,&mode)),"input mode");
    VARIANT value{};
    mode->GetValue(&value);
    // Cree treats an OPEN notification as a language toggle, even on a
    // redundant SetValue. Only request conversion if it is actually off.
    bool ready=value.vt==VT_I4 && (value.lVal & 1);
    VariantClear(&value);
    if (ready) continue;
    value.vt=VT_I4;
    value.lVal=1;
    hr=mode->SetValue(client,&value);
    std::printf("mode hr=%08lx\n",hr);
  }
  pump(200);
  CLSID current{};
  hr=keys->GetForeground(&current);
  std::printf("foreground hr=%08lx match=%d thread=%d layout=%04x\n",hr,current==cls,
      GetForegroundWindow()==root,LOWORD(GetKeyboardLayout(0)));
  if (hr!=S_OK || current!=cls) {
    std::printf("UNAVAILABLE wrong foreground TIP %08lx\n",current.Data1);
    return 2;
  }
  if(mode==L"--wrap" || mode==L"--stable-wrap"){
    wrapProbe(keys.Get(),edits[0],mode==L"--stable-wrap");
    DestroyWindow(root);manager->Deactivate();return 0;
  }
  if(mode==L"--undo-learning"){
    undoLearning(keys.Get(),edits[0]);
    DestroyWindow(root);manager->Deactivate();return 0;
  }
  if(mode==L"--name-initials" || mode==L"--learned-initials"){
    nameInitials(keys.Get(),edits[0],mode==L"--learned-initials");
    DestroyWindow(root);manager->Deactivate();return 0;
  }
  if(mode==L"--name-menu"){
    nameMenuProbe(root,edits[0],keys.Get());
    DestroyWindow(root);manager->Deactivate();return 0;
  }
  if(mode==L"--first-frame"){
    firstFrame(keys.Get(),edits[0]);
    DestroyWindow(root);manager->Deactivate();return 0;
  }
  if (mode==L"--western" || mode==L"--chinese"){
    punctuationProbe(manager.Get(),keys.Get(),edits[0],mode==L"--western");
    DestroyWindow(root);manager->Deactivate();return 0;
  }
  ComPtr<UIReceiver> receiver;
  ComPtr<ITfSource> source;
  DWORD cookie=TF_INVALID_COOKIE;
  if(mode==L"--host-ui"){
    receiver.Attach(new UIReceiver);
    check(SUCCEEDED(manager.As(&source)) && SUCCEEDED(source->AdviseSink(IID_ITfUIElementSink,
      static_cast<ITfUIElementSink*>(receiver.Get()),&cookie)),"advise UI sink");
  }
  std::wstring expected[2];
  std::vector<long long> latency,commit;
  auto text=[&](int n){
    wchar_t data[256]{};
    GetWindowTextW(edits[n],data,256);
    return std::wstring(data);
  };
  for (int i=0;i<40;++i) {
    if(i==20 && mode==L"--reconnect")signal_reconnect();
    int target=i%2;
    HWND box=edits[target];
    SetFocus(box);
    pump(10);
    ComPtr<ITfDocumentMgr> doc;
    ComPtr<ITfContext> top;
    if (GetFocus()!=box || manager->GetFocus(&doc)!=S_OK || !doc ||
        doc->GetTop(&top)!=S_OK || !top) {
      std::puts("UNAVAILABLE focused RichEdit TSF context");
      return 2;
    }
    if (i<2) {
      ComPtr<ITfContextView> view;
      HWND attached=nullptr;
      if (SUCCEEDED(top->GetActiveView(&view)) && view) view->GetWnd(&attached);
      std::printf("context view match=%d\n",attached==box);
      ComPtr<ITfCompartmentMgr> cm;
      if (SUCCEEDED(top.As(&cm))) {
        for (auto id:{GUID_COMPARTMENT_KEYBOARD_DISABLED,GUID_COMPARTMENT_EMPTYCONTEXT}) {
          ComPtr<ITfCompartment> c;
          VARIANT v{};
          if (SUCCEEDED(cm->GetCompartment(id,&c)) && c) c->GetValue(&v);
          std::printf("disabled/empty vt=%d val=%ld\n",v.vt,v.lVal);
          VariantClear(&v);
        }
      }
    }
    if (i==0 && mode==L"--menu")menuProbe(root,box,keys.Get());
    const bool typo=mode!=L"--cree" && !microsoft && i%4==1;
    const std::wstring sequence=typo?L"TIJAIAO ":i%4<2 ? L"NIHAO " : L"NIHX\bAO ";
    Clock::time_point last;
    unsigned index=0;
    const bool hold=mode==L"--lock" && i%5==4;
    auto send=[&]{
     for (WPARAM vk : sequence) {
      ++index;
      check(GetFocus()==box,"unexpected focus change");
      LPARAM down=1|(MapVirtualKeyW(static_cast<UINT>(vk),MAPVK_VK_TO_VSC)<<16);
      LPARAM up=down|0xc0000000u;
      BOOL eat=FALSE;
      last=Clock::now();
      HRESULT tested=keys->TestKeyDown(vk,down,&eat);
      BOOL testedEat=eat;
      HRESULT handled=(SUCCEEDED(tested) && eat)?keys->KeyDown(vk,down,&eat):S_FALSE;
      if (tested!=S_OK || !testedEat || handled!=S_OK || !eat) {
        std::printf("iteration=%d step=%u test=%08lx/%d key=%08lx/%d\n",
                    i,index,tested,testedEat,handled,eat);
        check(false,"TSF key down");
      }
      if (keys->TestKeyUp(vk,up,&eat)==S_OK && eat)
        check(keys->KeyUp(vk,up,&eat)==S_OK,"TSF key up");
      if (i>=4) latency.push_back(std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-last).count());
      if (!hold && vk!=VK_SPACE) pump(i%2 ? 0 : 8);
     }
    };
    if (hold){
      ComPtr<ReadLock> session;
      session.Attach(new ReadLock(send));
      HRESULT result=E_FAIL;
      HRESULT requested=top->RequestEditSession(client,session.Get(),TF_ES_SYNC|TF_ES_READ,&result);
      std::printf("read-lock request=%08lx result=%08lx ran=%d\n",requested,result,session->ran);
      check(requested==S_OK && result==S_OK && session->ran,"read lock");
      pump(10);
    } else send();
    expected[target]+=typo?L"提交":L"\u4f60\u597d";
    while(text(target)!=expected[target] && Clock::now()-last<std::chrono::seconds(2)) pump(1);
    check(text(target)==expected[target] && text(1-target)==expected[1-target],"commit order or focus isolation");
    if (i>=4) commit.push_back(std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-last).count());
  }
  stats("key-pair",latency);
  stats("space-to-observed-text",commit);
  pump(100);
  if(receiver) {
    std::printf("UI begun=%d updates=%d ended=%d\n",receiver->begun,receiver->updates,receiver->ended);
    check(receiver->begun>0 && receiver->begun==receiver->ended && receiver->updates>0,"balanced host UI");
    check(SUCCEEDED(source->UnadviseSink(cookie)),"unadvise UI sink");
  }
  HANDLE h=OpenFileMappingW(FILE_MAP_READ,FALSE,
      (std::wstring(L"Local\\CreeIME.Perf.v035.")+std::to_wstring(GetCurrentProcessId())).c_str());
  if(!microsoft){
    check(h!=nullptr,"new TSF statistics");
    auto data=static_cast<const LONG64*>(MapViewOfFile(h,FILE_MAP_READ,0,0,704*8));
    check(data && data[0]==46,"TSF revision");
    std::printf("reconnects=%lld pending=%lld peak=%lld merged=%lld abandoned=%lld rejected=%lld commits=%lld frames=%lld queue_max_us=%lld latest_max_us=%lld\n",
       data[13],data[14],data[15],data[16],data[17],data[18],data[19],data[20],data[162],data[482]);
    check(data[14]==0 && !data[17] && !data[18] && data[19]==40,"write session balance");
    if (mode==L"--lock")check(data[162]>=75000,"observed deferred queue");
    if (mode==L"--reconnect")check(data[13]>=2,"observed TSF reconnection");
    UnmapViewOfFile(data);
  }
  if (h)CloseHandle(h);
  DestroyWindow(root);
  manager->Deactivate();
  return 0;
}
int wmain(int argc,wchar_t** argv) {
  if (argc!=2) return 3;
  // Changes language on the disposable account only.
  if (!GetEnvironmentVariableW(L"CREE_DISPOSABLE_TSF_TEST",nullptr,0)) return 3;
  std::wstring mode=argv[1];
  check(SUCCEEDED(CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED)),"STA");
  int result=0;
  if (mode==L"--factory" || mode==L"--baseline") factory(mode==L"--baseline");
  else if (mode==L"--wrap" || mode==L"--stable-wrap" || mode==L"--first-frame" || mode==L"--western" || mode==L"--chinese" || mode==L"--cree" || mode==L"--pinyin" || mode==L"--lock" ||
           mode==L"--menu" || mode==L"--undo-learning" || mode==L"--name-initials" || mode==L"--learned-initials" || mode==L"--name-menu" || mode==L"--host-ui" || mode==L"--reconnect") result=host(mode);
  else result=3;
  CoUninitialize();
  return result;
}
