// Hosted, disposable account only. This is the Windows Server inbox
// Notepad, not a claim of coverage of the Windows 11 Store version.
#define NOMINMAX
#include <windows.h>
#include <msctf.h>
#include <wrl/client.h>
#include <string>
#include <initializer_list>
#include <cstdio>
#include <fstream>
#pragma comment(lib,"gdi32")
#include <cstdlib>
#pragma comment(lib,"ole32")
#pragma comment(lib,"uuid")
#pragma comment(lib,"user32")
using Microsoft::WRL::ComPtr;
void need(bool ok,const char* what){if(!ok){std::printf("UNAVAILABLE or failed: %s\n",what);std::exit(2);}}
GUID id(const wchar_t* s){GUID g{};need(CLSIDFromString(s,&g)==S_OK,"guid");return g;}
void pump(int ms){
 const auto until=GetTickCount64()+ms;
 do{MSG m;while(PeekMessageW(&m,nullptr,0,0,PM_REMOVE)){TranslateMessage(&m);DispatchMessageW(&m);}
 MsgWaitForMultipleObjects(0,nullptr,FALSE,2,QS_ALLINPUT);
 }while(GetTickCount64()<until);
}
DWORD process;
HWND top,edit,candidate;
BOOL CALLBACK enumerate(HWND wnd,LPARAM){
 DWORD pid=0;GetWindowThreadProcessId(wnd,&pid);
 if(pid!=process||!IsWindowVisible(wnd))return TRUE;
 if(GetPropW(wnd,L"CreeIME.CandidateWindow"))candidate=wnd;
 if(FindWindowExW(wnd,nullptr,L"Edit",nullptr))top=wnd;
 return TRUE;
}
// Record only our test Notepad's visible layered candidate, inside the
// disposable Windows desktop. Never take a screenshot of the whole screen.
void samplePanel(HWND window,const char* name){
 DWORD pid=0;RECT rect{};
 need(window && GetWindowThreadProcessId(window,&pid) && pid==process &&
      GetPropW(window,L"CreeIME.CandidateWindow") && IsWindowVisible(window) &&
      GetWindowRect(window,&rect),"own visible candidate panel");
 const int w=rect.right-rect.left,h=rect.bottom-rect.top;
 need(w>0 && w<=2048 && h>0 && h<=768,"candidate frame bounds");
 HDC screen=GetDC(nullptr),copy=CreateCompatibleDC(screen);
 BITMAPINFO format{};auto& info=format.bmiHeader;
 info.biSize=sizeof(info);info.biWidth=w;info.biHeight=-h;
 info.biPlanes=1;info.biBitCount=32;info.biCompression=BI_RGB;
 void* pixels=nullptr;
 HBITMAP bmp=CreateDIBSection(copy,&format,DIB_RGB_COLORS,&pixels,nullptr,0);
 need(screen && copy && bmp && pixels,"frame buffer");
 auto prior=SelectObject(copy,bmp);
 need(BitBlt(copy,0,0,w,h,screen,rect.left,rect.top,SRCCOPY|CAPTUREBLT)!=FALSE,"candidate capture");
 GdiFlush();
 BITMAPFILEHEADER file{};file.bfType=0x4D42;
 file.bfOffBits=sizeof(file)+sizeof(info);file.bfSize=file.bfOffBits+w*h*4;
 std::ofstream out(std::string("settings-proof/")+name+".bmp",std::ios::binary);
 out.write(reinterpret_cast<const char*>(&file),sizeof(file));
 out.write(reinterpret_cast<const char*>(&info),sizeof(info));
 out.write(static_cast<const char*>(pixels),w*h*4);out.close();
 SelectObject(copy,prior);DeleteObject(bmp);DeleteDC(copy);ReleaseDC(nullptr,screen);
 need(out.good(),"save candidate capture");
}
int main(){
 auto runner=std::getenv("RUNNER_ENVIRONMENT"),confirm=std::getenv("CREE_DISPOSABLE_TSF_TEST");
 if(!runner || std::string(runner)!="github-hosted" || !confirm || std::string(confirm)!="1" || !std::getenv("GITHUB_ACTIONS"))return 3;
 need(SUCCEEDED(CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED)),"STA");
 auto cls=id(L"{E2390AC5-899F-4F8C-9D15-B3F780B6A127}"),profile=id(L"{A9F405E1-6325-4B2D-87AF-BA2981D4E730}");
 ComPtr<ITfThreadMgr> mgr;ComPtr<ITfInputProcessorProfileMgr> prof;
 TfClientId client=0;
 need(SUCCEEDED(CoCreateInstance(CLSID_TF_ThreadMgr,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&mgr)))&&SUCCEEDED(mgr->Activate(&client)),"manager");
 need(SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&prof))),"profiles");
 ComPtr<ITfInputProcessorProfiles> lang;
 need(SUCCEEDED(prof.As(&lang)),"language");
 lang->EnableLanguageProfile(cls,0x804,profile,TRUE);lang->ChangeCurrentLanguage(0x804);
 pump(200);
 auto activate=[&](){auto hr=prof->ActivateProfile(TF_PROFILETYPE_INPUTPROCESSOR,0x804,cls,profile,nullptr,TF_IPPMF_FORSESSION|TF_IPPMF_ENABLEPROFILE|TF_IPPMF_DONTCARECURRENTINPUTLANGUAGE);
 printf("activation=%08lx\n",hr);need(hr==S_OK,"activate");pump(500);};
 activate();
 wchar_t sys[MAX_PATH]{};GetSystemDirectoryW(sys,MAX_PATH);
 auto exe=std::wstring(sys)+L"\\notepad.exe";
 STARTUPINFOW si{sizeof(si)};PROCESS_INFORMATION pi{};
 need(CreateProcessW(exe.c_str(),nullptr,nullptr,nullptr,FALSE,0,nullptr,nullptr,&si,&pi),"notepad");
 process=pi.dwProcessId;
 WaitForInputIdle(pi.hProcess,10000);
 for(int i=0;i<100&&!top;++i){pump(60);EnumWindows(enumerate,0);}
 need(top,"classic Notepad");
 edit=FindWindowExW(top,nullptr,L"Edit",nullptr);need(edit!=nullptr && SendMessageW(edit,WM_GETTEXTLENGTH,0,0)==0,"new blank buffer");
 SetForegroundWindow(top);pump(150);activate();
 auto ready=[&](){
   DWORD pid=0;DWORD tid=GetWindowThreadProcessId(edit,&pid);
   GUITHREADINFO g{};g.cbSize=sizeof(g);
   return pid==process && GetForegroundWindow()==top && GetGUIThreadInfo(tid,&g) && g.hwndFocus==edit;
 };
 need(ready(),"focus");
 auto read=[](){wchar_t s[4096]={}; SendMessageW(edit,WM_GETTEXT,4096,(LPARAM)s);return std::wstring(s);};
 auto view=[](){return SendMessageW(edit,EM_GETFIRSTVISIBLELINE,0,0);};
 auto tap=[&](WORD k){
   need(ready(),"retained foreground");
   INPUT keys[2]{};keys[0].type=keys[1].type=INPUT_KEYBOARD;
   keys[0].ki.wVk=keys[1].ki.wVk=k;keys[1].ki.dwFlags=KEYEVENTF_KEYUP;
   need(SendInput(2,keys,sizeof(INPUT))==2,"send to fixture");
   pump(120);
 };
 MoveWindow(top,10,10,620,310,TRUE);
 std::wstring rows;
 for(int i=0;i<45;++i)rows+=L"test line\r\n";
 rows.append(60,L'X');rows+=L' ';
 SendMessageW(edit,WM_SETTEXT,0,(LPARAM)rows.c_str());SendMessageW(edit,EM_SETSEL,rows.size(),rows.size());SendMessageW(edit,EM_SCROLLCARET,0,0);pump(180);
 need(read()==rows,"seed");
 int shifts=0,writes=0,frames=0,jumps=0;
 auto line=view();auto last=rows;RECT prev{};
 auto step=[&](WORD k){
   tap(k);auto content=read();if(content!=last)++writes;last=content;
   if(view()!=line)++shifts;line=view();
   candidate=nullptr;EnumWindows(enumerate,0);RECT rc{};
   if(candidate && GetWindowRect(candidate,&rc)){
     if(frames && (abs(prev.left-rc.left)>50||abs(prev.top-rc.top)>8)) ++jumps;
     prev=rc;++frames;
   }
 };
 step('N');
 for(int i=0;i<2;i++){for(auto k:std::wstring(L"IHAOWOMEN"))step(k);for(int j=0;j<9;j++)step(VK_BACK);}
 tap(VK_ESCAPE);
 bool intact=read()==rows;
 for(auto k:std::wstring(L"NIHAO "))tap(k);
 for(int i=0;i<50 && read()==rows;i++)pump(20);
 auto finalText=read();
 size_t same=0;while(same<rows.size() && same<finalText.size() && rows[same]==finalText[same])++same;
 auto match=finalText.find(L"你好");
 std::printf("document before=%zu after=%zu prefix=%zu match=%d\n",rows.size(),finalText.size(),same,match==std::wstring::npos?-1:int(match));
 for(size_t i=same;i<finalText.size()&&i<same+10;i++)std::printf("fixture U+%04x\n",(unsigned)finalText[i]);
 bool committed=finalText==rows+L"你好";
 printf("Windows Server Notepad: observed_frames=%d transient_changes=%d scroll=%d jumps=%d intact=%d commit=%d\n",frames,writes,shifts,jumps,intact,committed);

 // OS-level integration confined to the newly created blank editor.
 auto shifted=[&](std::initializer_list<WORD> vk,WORD shift){
   need(ready(),"only synthetic foreground");
   INPUT sequence[12]{};
   UINT n=0;
   auto key=[&](WORD k,bool up){
     INPUT& e=sequence[n++];e.type=INPUT_KEYBOARD;e.ki.wVk=k;
     e.ki.wScan=(WORD)MapVirtualKeyW(k,MAPVK_VK_TO_VSC);
     if(up)e.ki.dwFlags=KEYEVENTF_KEYUP;
   };
   key(shift,false);
   for(auto k:vk){key(k,false);key(k,true);}
   key(shift,true);
   need(SendInput(n,sequence,sizeof(INPUT))==n,"Shift chord");
   pump(200);
 };
 auto expected=rows+L"你好";
 auto verify=[&](const wchar_t* addition,const char* scenario){
   expected+=addition;
   for(int i=0;i<60 && read()!=expected;++i)pump(20);
   auto actual=read();
   std::printf("%s success=%d\n",scenario,actual==expected);
   if(actual!=expected){
     for(size_t i=rows.size();i<actual.size()&&i<rows.size()+32;++i)
       std::printf("fixture U+%04x\n",unsigned(actual[i]));
   }
   need(actual==expected,scenario);
 };
 for(auto k:std::wstring(L"NIHAO"))tap(k);
 shifted({VK_OEM_MINUS},VK_LSHIFT);verify(L"nihao_","raw nihao with left Shift and minus");
 for(auto k:std::wstring(L"FUNC"))tap(k);
 shifted({'9','0'},VK_RSHIFT);verify(L"func()","paired parentheses with right Shift");
 shifted({VK_OEM_MINUS},VK_LSHIFT);verify(L"——","idle Chinese dash");
 for(auto k:std::wstring(L"NIHAO "))tap(k);
 verify(L"你好","normal Chinese after Shift punctuation");
 // Existing test editor belongs to this disposable account.
 for(auto k:std::wstring(L"WUYUEGUANGCHANG "))tap(k);
 verify(L"吾悦广场","inbox Notepad wuyueguangchang");
 for(auto k:std::wstring(L"CHAYANYUESE "))tap(k);
 verify(L"茶颜悦色","inbox Notepad chayanyuese");
 for(auto k:std::wstring(L"HEFEINANZHAN "))tap(k);
 verify(L"合肥南站","inbox Notepad hefeinanzhan");
 for(auto k:std::wstring(L"WOJIAOZHANGWEI "))tap(k);
 verify(L"我叫张伟","personal-name context");
 tap(VK_OEM_2);
 for(auto k:std::wstring(L"RMOY"))tap(k);
 tap(VK_ESCAPE);
 verify(L"","cancel a name search");
 tap(VK_OEM_2);
 for(auto k:std::wstring(L"RMOUYANGXUE"))tap(k);
 tap(VK_SPACE);
 verify(L"欧阳雪","compound surname");
 for(auto k:std::wstring(L"DAKAIVSCODE "))tap(k);
 verify(L"打开VS Code","Chinese and software spelling");
 auto slash=[&](const wchar_t* code,const wchar_t* result,const char* label){
   tap(VK_OEM_2);
   for(auto k:std::wstring(code))tap(k);
   tap('1');
   verify(result,label);
 };
 slash(L"BQHA",L"😂","emoji search");
 slash(L"YWZKAIXIN",L"(＾▽＾)","kaomoji search");
 slash(L"FHJIANTOU",L"→","symbol search");
 for(auto k:std::wstring(L"SHVRVFA "))tap(k);
 verify(L"输入法","U/V keyboard alias");
 for(auto k:std::wstring(L"YJ4"))tap(k);
 verify(L"袁菁","choose the second synthetic homophone");
 for(auto k:std::wstring(L"YJ3"))tap(k);
 verify(L"袁菁","retained common words and learned initials");
 for(auto k:std::wstring(L"YUANJING "))tap(k);
 verify(L"袁菁","learned full spelling");
 for(auto k:std::wstring(L"HJF3"))tap(k);
 verify(L"韩锦帆","three initials");
 slash(L"RMOYX",L"欧阳雪","compound surname with initials");
 for(auto k:std::wstring(L"DUOSHAO "))tap(k);
 verify(L"多少","patch duoshao");
 for(auto k:std::wstring(L"DUOSHAOQIAN "))tap(k);
 verify(L"多少钱","patch duoshaoqian");
 for(auto k:std::wstring(L"DAOCHUBAOGAO "))tap(k);
 verify(L"导出报告","patch daochubaogao");
 for(auto k:std::wstring(L"HUANCHENGLUXIAN "))tap(k);
 verify(L"换乘路线","patch huanchengluxian");
 for(auto k:std::wstring(L"CHONGZHIPEIZHI "))tap(k);
 verify(L"重置配置","patch chongzhipeizhi");
 for(auto k:std::wstring(L"WENTIFUXIAN "))tap(k);
 verify(L"问题复现","patch wentifuxian");
 for(auto k:std::wstring(L"GOLANG "))tap(k);
 verify(L"Go","patch golang");
 for(auto k:std::wstring(L"VITE "))tap(k);
 verify(L"Vite","patch vite");
 // Start these samples on a fresh line, away from a wrap boundary.
 SendMessageW(edit,WM_SETTEXT,0,(LPARAM)L"");pump(150);
 expected.clear();
 int observed=0;
 auto pending=[&](const char* sample=nullptr){
   need(ready() && read()==expected,"pending input must not be committed");
   candidate=nullptr;
   EnumWindows(enumerate,0);
   need(candidate && IsWindowVisible(candidate),"pending candidate must remain visible");
   if(sample)samplePanel(candidate,sample);
   ++observed;
 };
 shifted({'M','A'},VK_LSHIFT);pending("capitals");tap(VK_SPACE);
 verify(L"MA","left Shift capitals first");
 shifted({'M'},VK_RSHIFT);pending();
 for(auto k:std::wstring(L"ABC")){tap(k);pending();}
 pending("mixed");
 tap('X');pending();tap('Z');pending();tap(VK_BACK);pending();tap(VK_SPACE);
 verify(L"Mabcx","right Shift and unmatched lowercase continuation");
 shifted({'Q'},VK_LSHIFT);pending();
 for(auto k:std::wstring(L"WER")){tap(k);pending();}
 tap(VK_ESCAPE);verify(L"","mixed case escape");
 shifted({'M','A'},VK_RSHIFT);pending();tap('2');verify(L"MAC","choose a recommendation by number");
 for(auto k:std::wstring(L"QUERENG"))tap(k);
 pending("confirm");tap(VK_SPACE);verify(L"确认","correction after Shift");
 for(auto k:std::wstring(L"DAIQUERENG"))tap(k);
 pending("pending");tap(VK_SPACE);verify(L"待确认","longer correction");
 for(auto k:std::wstring(L"QUERENGQUEREN "))tap(k);
 verify(L"确认确认","two whole inputs without truncation");
 for(auto k:std::wstring(L"RENGRAN "))tap(k);
 verify(L"仍然","unrelated genuine reading");
 std::printf("PASS: %d pending observations with visible panel and unchanged document\n",observed);
 need(ready(),"cleanup focus");
 SendMessageW(edit,WM_SETTEXT,0,(LPARAM)L"");SendMessageW(edit,EM_SETMODIFY,FALSE,0);PostMessageW(top,WM_CLOSE,0,0);
 WaitForSingleObject(pi.hProcess,5000);CloseHandle(pi.hThread);CloseHandle(pi.hProcess);
 mgr->Deactivate();need(intact && committed && frames>0 && !writes && !shifts && !jumps,"Notepad integration");
 return 0;
}
