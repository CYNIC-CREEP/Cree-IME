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
#include <CreeTemplateCaret.h>

static void require(bool ok,const char* label) {
  if (!ok) throw std::runtime_error(label);
}
static void text_tests() {
  require(CreeTemplateCaretBack(L"$")==1,"Inline math caret");
  require(CreeTemplateCaretBack(L"$\n\n$")==3,"Block math caret");
  require(CreeTemplateCaretBack(L"\\(\\)")==2,"Bracket math caret");
  require(CreeTemplateCaretBack(L"\\[\r\n\r\n\\]")==4,"CRLF math caret");
  require(CreeTemplateCaretBack(L"\\frac{}{}")==3,"Empty fraction caret");
  require(CreeTemplateCaretBack(L"普通文本")==0,"Normal commit unchanged");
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
  auto menu=[&](const char* code){
    p.request(WEASEL_IPC_CLEAR_COMPOSITION,0,id);
    for(const char* k=code;*k;++k)
      p.request(WEASEL_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(weasel::KeyEvent(*k,0)),id,&r);
    auto begin=r.find(L"ctx.cand=");
    auto end=r.find(L'\n',begin);
    auto list=begin==std::wstring::npos?L"":r.substr(begin,end-begin);
    p.request(WEASEL_IPC_CLEAR_COMPOSITION,0,id);
    return list;
  };
  auto candidate=[&](const char* code,const wchar_t* expected){return menu(code).find(expected)!=std::wstring::npos;};
  auto ordered=[&](const char* code,std::initializer_list<const wchar_t*> values){
    auto list=menu(code);size_t pos=0;
    for(auto v:values){pos=list.find(v,pos);if(pos==std::wstring::npos)return false;pos+=wcslen(v);}
    return true;
  };
  require(candidate("nihao",L"你好"),"Initial Chinese session: nihao");
  require(candidate("zzbiggamma",L"Γ"),"Expanded Greek alphabet");
  require(candidate("zzrustlet",L"let mut value = 0;"),"Rust template");
  require(ordered("t",{L"他",L"她",L"它"}),"Single-initial high-frequency order t");
  require(candidate("n",L"你"),"Single-initial n");
  require(candidate("w",L"我"),"Single-initial w");
  require(candidate("z",L"在"),"Single-initial z");
  require(candidate("jia",L"+"),"Pinyin plus");
  require(candidate("jian",L"−"),"Pinyin minus");
  require(candidate("chengyi",L"×"),"Pinyin multiply");
  require(candidate("chuyi",L"÷"),"Pinyin divide");
  require(ordered("jiajianchengchu",{L"+",L"−",L"×",L"÷"}),"Four math symbols");
  require(candidate("kaixin",L"😊"),"Full pinyin happy emoji");
  require(candidate("shangxin",L"😢"),"Full pinyin sad emoji");
  require(candidate("weiqu",L"🥹"),"Expanded emotion emoji");
  require(candidate("chigua",L"🍉"),"Expanded slang emoji");
  require(candidate("weiqu",L"(╥﹏╥)"),"Expanded kaomoji");
  require(candidate("women",L"我们"),"Common phrase women");
  require(candidate("meiyou",L"没有"),"Common phrase meiyou");
  require(candidate("nininininini",L"你你你你你你"),"personal word missing from real candidates");
  require(candidate("ciyuanyusuan",L"词元预算"),"domain word missing from real candidates");
  unsigned hits=0,total=0;
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
    {"nihao",L"你好"},{"xiexie",L"谢谢"},{"renzhigongneng",L"认知功能"},
    {"shujuku",L"数据库"},{"jiansuozengqiangshengcheng",L"检索增强生成"},
    {"shangxiawenxuanze",L"上下文选择"},
    {"nihoa",L"你好"},{"shagnxin",L"伤心"},{"zhegnque",L"正确"},
    {"womenjintianquxuexiao",L"我们今天去学校"},{"woxiangxuexibiancheng",L"我想学习编程"},
    {"ruguoniyoushijian",L"如果你有时间"},{"wozaikandianying",L"我在看电影"},
    {"yinweixiayusuoyimeiqu",L"因为下雨所以没去"},
    {"chongxinanzhuangshurufa",L"重新安装输入法"}}) {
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
  require(ordered("det",{L"detail",L"detect",L"determine"}),"English frequency ranking det");
  require(ordered("hell",{L"hello",L"hell"}),"English common completion hello");
  require(candidate("impor",L"import"),"English common import");
  require(candidate("hell",L"hell"),"Exact typed word retained");
  shift(ibus::Shift_L);
  require(r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Shift returns to Pinyin");
  require(candidate("nihao",L"你好"),"Pinyin candidate after English mode");
  shift(ibus::Shift_R);
  require(candidate("hell",L"hello"),"Right Shift English candidate");
  shift(ibus::Shift_R);
  require(candidate("nihao",L"你好"),"Right Shift returns Chinese");
  for(int i=0;i<4;++i){
    shift(ibus::Shift_L);
    require(candidate("hell",L"hello"),"Repeated toggle English");
    shift(ibus::Shift_L);
    require(candidate("nihao",L"你好"),"Repeated toggle Chinese");
  }
  // Return to Chinese from English with an unfinished composition.
  shift(ibus::Shift_L);
  for(char k:std::string("nihao"))
    p.request(WEASEL_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(weasel::KeyEvent(k,0)),id,&r);
  shift(ibus::Shift_R);
  p.request(WEASEL_IPC_CLEAR_COMPOSITION,0,id);
  require(candidate("nihao",L"你好"),"Right Shift pending return after clearing English composition");
  // Separate English application must not leak its schema into a Chinese session.
  DWORD chinese=id;
  id=p.request(WEASEL_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cmd.exe\nsession.client_type=tsf\n.\n");
  require(id!=0&&candidate("hell",L"hello"),"Independent English application");
  DWORD english=id;
  id=chinese;
  p.request(WEASEL_IPC_FOCUS_IN,0,id);
  require(p.request(WEASEL_IPC_ECHO,1,id,&r)==id && r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Chinese focus restores schema status");
  require(candidate("nihao",L"你好"),"Chinese session unaffected by English application");
  p.request(WEASEL_IPC_END_SESSION,0,english);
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
