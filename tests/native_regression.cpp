// Fixed synthetic text only. Run the IPC part against an installed CI instance.
#include <windows.h>
#include <utility>
#include <string>
#include <chrono>
#include <iomanip>
#include <vector>
#include <iostream>
#include <cstring>
#include <stdexcept>
#include <WeaselIPC.h>

static void require(bool ok,const char* label) {
  if (!ok) throw std::runtime_error(label);
}
static void text_tests() {
  const std::wstring examples[]={L"$$",L"$$\n\n$$",L"\\(\\)",L"\\[\n\n\\]",L"\\frac{a}{b}",L"\\n\\t\\",L"中文·\t\U0001F642"};
  for(const auto& x:examples) {
    require(unescape_string(escape_string(x))==x,"wide escape roundtrip");
    auto u=wtou8(x);
    require(u8tow(unescape_string(escape_string(u)))==x,"utf8 escape roundtrip");
  }
  std::cout<<"PASS: four formula templates, escapes, Unicode and tab roundtrip\n";
}
class TestPipe {
  HANDLE p=INVALID_HANDLE_VALUE;
 public:
  TestPipe() {
    const auto name=weasel::GetPipeName();
    for(int i=0;i<20;i++){
      p=CreateFileW(name.c_str(),GENERIC_READ|GENERIC_WRITE,0,nullptr,OPEN_EXISTING,0,nullptr);
      if(p!=INVALID_HANDLE_VALUE)break;
      Sleep(200);
    }
    require(p!=INVALID_HANDLE_VALUE,"connect Cree pipe");
    DWORD mode=PIPE_READMODE_MESSAGE;
    require(SetNamedPipeHandleState(p,&mode,nullptr,nullptr)!=0,"message mode");
  }
  ~TestPipe(){if(p!=INVALID_HANDLE_VALUE)CloseHandle(p);}
  DWORD request(WEASEL_IPC_COMMAND cmd,DWORD w,DWORD l,std::wstring* result=nullptr,const std::wstring& body=L""){
    weasel::PipeMessage msg{cmd,w,l};
    std::vector<char> packet(sizeof(msg)+(body.empty()?0:(body.size()+1)*sizeof(wchar_t)),0);
    memcpy(packet.data(),&msg,sizeof(msg));
    if(!body.empty())memcpy(packet.data()+sizeof(msg),body.c_str(),(body.size()+1)*sizeof(wchar_t));
    DWORD n=0;
    require(WriteFile(p,packet.data(),static_cast<DWORD>(packet.size()),&n,nullptr)&&n==packet.size(),"pipe write");
    DWORD reply=0;
    BOOL ok=ReadFile(p,&reply,sizeof(reply),&n,nullptr);
    DWORD error=GetLastError();
    require(n==sizeof(reply),"response header");
    if(result)result->clear();
    if(!ok){
      require(error==ERROR_MORE_DATA,"response read");
      std::vector<wchar_t> text(32768,0);
      require(ReadFile(p,text.data(),static_cast<DWORD>(text.size()*sizeof(wchar_t)),&n,nullptr)!=0,"response body");
      require(n%sizeof(wchar_t)==0,"response alignment");
      if(result)result->assign(text.data(),n/sizeof(wchar_t));
    }
    return reply;
  }
};
static void ipc_tests(bool completion=true){
  TestPipe p;
  std::wstring r;
  DWORD id=p.request(WEASEL_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-regression.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"start session");
  require(p.request(WEASEL_IPC_ECHO,0,id,&r)==id,"echo");
  require(r.empty(),"plain echo has no response body");
  require(p.request(WEASEL_IPC_ECHO,1,id,&r)==id,"read-only status");
  require(r.find(L"status.ascii_mode=")!=std::wstring::npos,"status field");
  require(r.find(L"\ncommit=")==std::wstring::npos,"status query must not return commit");
  auto candidate=[&](const char* code,const wchar_t* expected){
    p.request(WEASEL_IPC_CLEAR_COMPOSITION,0,id);
    for(const char* k=code;*k;++k)
      p.request(WEASEL_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(weasel::KeyEvent(*k,0)),id,&r);
    auto begin=r.find(L"ctx.cand=");
    auto end=r.find(L'\n',begin);
    auto list=begin==std::wstring::npos?L"":r.substr(begin,end-begin);
    bool found=list.find(expected)!=std::wstring::npos;
    p.request(WEASEL_IPC_CLEAR_COMPOSITION,0,id);
    return found;
  };
  require(candidate("nininininini",L"你你你你你你"),"personal word missing from real candidates");
  require(candidate("ciyuanyusuan",L"词元预算"),"domain word missing from real candidates");
  unsigned hits=0,total=0;
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
    {"nihao",L"你好"},{"xiexie",L"谢谢"},{"renzhigongneng",L"认知功能"},
    {"shujuku",L"数据库"},{"jiansuozengqiangshengcheng",L"检索增强生成"},
    {"shangxiawenxuanze",L"上下文选择"}}) {
    if(candidate(sample.first,sample.second))++hits;
    ++total;
  }
  std::cout<<"Synthetic candidate coverage (substring within current menu): "<<hits<<"/"<<total<<"\n";
  auto shift=[&](unsigned key){
    p.request(WEASEL_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(weasel::KeyEvent(key,0)),id,&r);
    p.request(WEASEL_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(weasel::KeyEvent(key,ibus::RELEASE_MASK)),id,&r);
  };
  if (!completion) {
    shift(ibus::Shift_L);
    require(r.find(L"status.ascii_mode=1")!=std::wstring::npos,"Disabled completion: ordinary English");
    require(r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Disabled completion: no schema switch");
    require(!candidate("hell",L"hello"),"Disabled completion must not suggest English");
    shift(ibus::Shift_L);
    require(candidate("nihao",L"你好"),"Disabled completion: Chinese returns");
    p.request(WEASEL_IPC_END_SESSION,0,id);
    return;
  }
  shift(ibus::Shift_L);
  require(r.find(L"status.schema_id=wanxiang_english")!=std::wstring::npos,"Shift enters English");
  require(r.find(L"status.ascii_mode=1")!=std::wstring::npos,"English logical status");
  require(candidate("hell",L"hello"),"English prefix candidate missing");
  shift(ibus::Shift_L);
  require(r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Shift returns to Pinyin");
  require(candidate("nihao",L"你好"),"Pinyin candidate after English mode");
  shift(ibus::Shift_R);
  require(candidate("hell",L"hello"),"Right Shift English candidate");
  shift(ibus::Shift_R);
  require(candidate("nihao",L"你好"),"Right Shift returns Chinese");
  p.request(WEASEL_IPC_END_SESSION,0,id);
  require(p.request(WEASEL_IPC_ECHO,1,id)==0,"closed session rejected");
  id=p.request(WEASEL_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cmd.exe\nsession.client_type=tsf\n.\n");
  require(id!=0 && r.find(L"status.schema_id=wanxiang_english")!=std::wstring::npos,"App initial English state uses completion");
  require(candidate("hell",L"hello"),"English app candidate");
  shift(ibus::Shift_L);
  require(candidate("nihao",L"你好"),"English app can return to Chinese");
  p.request(WEASEL_IPC_END_SESSION,0,id);
  std::cout<<"PASS: installed service IPC status, echo and session removal\n";
}
int wmain(int argc,wchar_t** argv){
  try {text_tests(); if(argc>1&&std::wstring(argv[1])==L"--ipc")ipc_tests();else if(argc>1&&std::wstring(argv[1])==L"--ipc-off")ipc_tests(false); return 0;}
  catch(const std::exception& e){std::cerr<<e.what()<<"\n";return 1;}
}
