// Installed DLL and RichEdit probes. Use disposable profiles (commits learn).
#define UNICODE
#define _UNICODE
#define NOMINMAX
#include <windows.h>
#include <msctf.h>
#include <richedit.h>
#include <wrl/client.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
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
static int host(bool microsoft) {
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
  std::wstring expected[2];
  std::vector<long long> latency,commit;
  auto text=[&](int n){
    wchar_t data[256]{};
    GetWindowTextW(edits[n],data,256);
    return std::wstring(data);
  };
  for (int i=0;i<40;++i) {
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
    const std::wstring sequence=i%4<2 ? L"NIHAO " : L"NIHX\bAO ";
    Clock::time_point last;
    unsigned index=0;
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
      if (vk!=VK_SPACE) pump(i%2 ? 0 : 8);
    }
    expected[target]+=L"\u4f60\u597d";
    while(text(target)!=expected[target] && Clock::now()-last<std::chrono::seconds(2)) pump(1);
    check(text(target)==expected[target] && text(1-target)==expected[1-target],"commit order or focus isolation");
    if (i>=4) commit.push_back(std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-last).count());
  }
  stats("key-pair",latency);
  stats("space-to-observed-text",commit);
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
  else if (mode==L"--cree" || mode==L"--pinyin") result=host(mode==L"--pinyin");
  else result=3;
  CoUninitialize();
  return result;
}
