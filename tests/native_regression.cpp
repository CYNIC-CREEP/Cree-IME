// Fixed synthetic text only. Run the IPC part against an installed CI instance.
#include <windows.h>
#include <CreeNativeWindowTrace.h>
#include <utility>
#include <algorithm>
#include <iterator>
#include <string>
#include <chrono>
#include <iomanip>
#include <vector>
#include <iostream>
#include <cstring>
#include <stdexcept>
#include <CreeIPC.h>
#include <boost/archive/text_wiarchive.hpp>
#include <sstream>
#include "template_caret_cases.h"

static void require(bool ok,const char* label) {
  if (!ok) throw std::runtime_error(label);
}
static void text_tests() {
  CreeTemplateCaretTests();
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
    const auto name=cree::GetPipeName();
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
  void send_only(CREE_IPC_COMMAND cmd,DWORD w,DWORD l,const std::wstring& body=L""){
    cree::PipeMessage msg{cmd,w,l};
    std::vector<char> packet(sizeof(msg)+(body.empty()?0:(body.size()+1)*sizeof(wchar_t)),0);
    memcpy(packet.data(),&msg,sizeof(msg));
    if(!body.empty())memcpy(packet.data()+sizeof(msg),body.c_str(),(body.size()+1)*sizeof(wchar_t));
    DWORD n=0;
    require(WriteFile(p,packet.data(),static_cast<DWORD>(packet.size()),&n,nullptr)&&n==packet.size(),"pipe write");
  }
  DWORD receive(std::wstring* result=nullptr){
    DWORD n=0;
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
  DWORD request(CREE_IPC_COMMAND cmd,DWORD w,DWORD l,std::wstring* result=nullptr,const std::wstring& body=L""){
    send_only(cmd,w,l,body);
    return receive(result);
  }
};
static void isolation_test(){
  TestPipe a,b;
  std::wstring r;
  const std::wstring hello=L"action=session\nsession.client_app=cree-regression.exe\nsession.client_type=tsf\n.\n";
  DWORD x=a.request(CREE_IPC_START_SESSION,0,0,&r,hello);
  DWORD y=b.request(CREE_IPC_START_SESSION,0,0,&r,hello);
  require(x && y && x!=y,"distinct sessions");
  a.send_only(CREE_IPC_ECHO,1,x);
  Sleep(100);
  require(b.request(CREE_IPC_ECHO,1,y,&r)==y,"unread client must not hold engine lock");
  require(a.receive(&r)==x,"first response preserved");
  a.request(CREE_IPC_END_SESSION,0,x);
  b.request(CREE_IPC_END_SESSION,0,y);
  std::cout<<"PASS: independent sessions while first reply is unread\n";
}
static std::vector<std::wstring> candidate_page(TestPipe& p,DWORD id,const char* code,bool keep=false){
  std::wstring r;
  p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
  for(const char* k=code;*k;++k)
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(*k,0)),id,&r);
  auto begin=r.find(L"ctx.cand=");
  auto end=r.find(L'\n',begin);
  std::vector<std::wstring> list;
  if(begin!=std::wstring::npos){
    const size_t start=begin+9;
    std::wistringstream stream(r.substr(start,end==std::wstring::npos?end:end-start));
    boost::archive::text_wiarchive archive(stream);
    cree::CandidateInfo info;
    archive >> info;
    for(const auto& c:info.candies)list.push_back(unescape_string(c.str));
  }
  if(!keep) p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
  return list;
}
static void candidate_edits(){
  const std::wstring hello=L"action=session\nsession.client_app=cree-rules.exe\nsession.client_type=tsf\nsession.client_revision=43\n.\n";
  TestPipe p,other;
  std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,hello);
  require(id!=0,"candidate editing session");
  for(const auto& entry:std::vector<std::pair<const char*,const wchar_t*>>{
      {"/rmzhangwei",L"张伟"},{"/rmouyangxue",L"欧阳雪"},{"/rmshanzhiyuan",L"单志远"},
      {"/renminglixiang",L"李想"},{"wojiaozhangwei",L"我叫张伟"},{"wanglaoshi",L"王老师"},
      {"lixiang",L"理想"},{"yangguang",L"阳光"},{"woshixuesheng",L"我是学生"},
      {"luyou",L"路由"},{"lvyou",L"旅游"},{"lvshui",L"绿水"},
      {"woyongpython",L"我用Python"},{"dakaivscode",L"打开VS Code"},
      {"githubxiangmu",L"GitHub项目"},{"weixin",L"微信"},
      {"/bqha",L"😂"},{"/ywzkaixin",L"(＾▽＾)"},{"/fhjiantou",L"→"}}){
    auto actual=candidate_page(p,id,entry.first);
    if(actual.empty() || actual.front()!=entry.second)std::cout<<"unexpected first candidate for "<<entry.first<<"\n";
    require(!actual.empty() && actual.front()==entry.second,"V0.42 first candidate");
  }
  for(const auto& entry:std::vector<std::pair<const char*,const wchar_t*>>{
      {"nuhai",L"女孩"},{"luyou",L"旅游"},{"weixin",L"WeChat"},
      {"codex",L"Codex"},{"photoshop",L"Photoshop"},{"shvrvfa",L"输入法"}}){
    auto actual=candidate_page(p,id,entry.first);
    if(std::find(actual.begin(),actual.end(),entry.second)==actual.end())std::cout<<"absent on page for "<<entry.first<<"\n";
    require(std::find(actual.begin(),actual.end(),entry.second)!=actual.end(),"V0.42 first page");
  }
  std::cout<<"PASS: personal name mode, common word protection, U/V, expressions and mixed software input\n";
  auto shortName=candidate_page(p,id,"wuyue");
  require(!shortName.empty() && shortName.front()==L"五月" &&
          std::find(shortName.begin(),shortName.end(),L"吾悦")!=shortName.end(),
          "wuyue: preserve month and show mall brand on first page");
  for(const auto& term:std::vector<std::pair<const char*,const wchar_t*>>{
      {"wuyueguangchang",L"吾悦广场"},{"wuyuefen",L"五月份"},
      {"wandaguangchang",L"万达广场"},{"chayanyuese",L"茶颜悦色"},
      {"haidilao",L"海底捞"},{"saliya",L"萨莉亚"},{"gaoqijichang",L"高崎机场"},
      {"zhujiangxinchengditiezhan",L"珠江新城地铁站"},{"shichahaizhan",L"什刹海站"},
      {"hefeinanzhan",L"合肥南站"},{"shanghaidishinileyuan",L"上海迪士尼乐园"}}){
    auto result=candidate_page(p,id,term.first);
    if(result.empty() || result.front()!=term.second)std::cout<<"unexpected top: "<<term.first<<"\n";
    require(!result.empty() && result.front()==term.second,"place first candidate");
  }
  for(const auto& entry:std::vector<std::pair<const char*,const wchar_t*>>{
      {"qidianzhan",L"起点站"},{"haidongxi",L"还东西"},{"dagefan",L"打个饭"}}){
    const auto current=candidate_page(p,id,entry.first);
    require(!current.empty() && current.front()==entry.second,"honor common homophones");
  }
  std::cout<<"PASS: built-in brands, month, rail, subway, airport and landmark candidates\n";
  auto words=candidate_page(p,id,"tijiao",true);
  require(!words.empty() && words.front()==L"提交","normal full pinyin");
  auto pos=std::find(words.begin(),words.end(),L"体教");
  require(pos!=words.end(),"full homophone retained");
  auto index=static_cast<WORD>(pos-words.begin());
  const std::wstring body=L"0\t体教";
  require(!other.request(CREE_IPC_CANDIDATE_RULE,MAKELONG(5,index),id,&r,body),"reject foreign name draft");
  require(!p.request(CREE_IPC_CANDIDATE_RULE,MAKELONG(5,index),id,&r,L"0\t过期候选"),"reject stale name draft");
  require(!other.request(CREE_IPC_CANDIDATE_RULE,MAKELONG(3,index),id,&r,body),"foreign edit rejected");
  require(!p.request(CREE_IPC_CANDIDATE_RULE,MAKELONG(3,index),id,&r,L"0\t过期候选"),"stale menu rejected");
  require(p.request(CREE_IPC_CANDIDATE_RULE,MAKELONG(1,index),id,&r,body)==1,"pin in place");
  require(r.find(L"commit=")==std::wstring::npos && r.find(L"status.composing=1")!=std::wstring::npos,"menu preserves composition");
  require(!p.request(CREE_IPC_CANDIDATE_RULE,MAKELONG(3,index),id,&r,body),"old index invalid after pin");
  require(p.request(CREE_IPC_CANDIDATE_RULE,MAKELONG(3,0),id,&r,body)==1,"hide new first candidate");
  require(r.find(L"体教")==std::wstring::npos && r.find(L"提交")!=std::wstring::npos,"immediate page refresh");
  p.request(CREE_IPC_END_SESSION,0,id);
  id=p.request(CREE_IPC_START_SESSION,0,0,&r,hello);
  words=candidate_page(p,id,"tijiao");
  require(!words.empty() && words.front()==L"提交" && std::find(words.begin(),words.end(),L"体教")==words.end(),"new session retains hide");
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
       {"tijaiao",L"提交"},{"tijao",L"提交"},{"tijaio",L"提交"},{"tijiaoo",L"提交"},
       {"tijiap",L"提交"},{"tijioa",L"提交"},{"gognzuo",L"工作"},{"jintain",L"今天"},
       {"weixni",L"微信"},{"xitnog",L"系统"},{"kaiifa",L"开发"},{"womeb",L"我们"},
       {"csehi",L"测试"},{"wojintianyaotijaiaoshenqing",L"我今天要提交申请"}}) {
    words=candidate_page(p,id,sample.first);
    auto end=words.begin()+std::min<size_t>(words.size(),3);
    require(std::find(words.begin(),end,sample.second)!=end,"general correction top three");
  }
  words=candidate_page(p,id,"tijaiao",true);
  require(!words.empty() && words[0]==L"提交","extra letter wins against weak split");
  p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(ibus::space,0)),id,&r);
  require(r.find(L"commit=提交\n")!=std::wstring::npos,"explicit corrected commit");
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"PASS: live pin, stale, foreign, hide, reconnect, typo recall and explicit commit\n";
}
// Exercise an upgraded real profile, not merely a mocked Lua candidate.
static void mor_upgrade(bool train){
  TestPipe p;std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-mor-upgrade.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"mor upgrade session");
  if(train){
    for(int i=0;i<8;++i){
      auto words=candidate_page(p,id,"mor",true);
      auto it=std::find_if(words.begin(),words.end(),[](const std::wstring& s){
        auto first=s.find_first_not_of(L" \t");auto last=s.find_last_not_of(L" \t");
        return first!=std::wstring::npos && s.substr(first,last-first+1)==L"mor";
      });
      require(it!=words.end(),"old profile has actual Latin mor candidate to select");
      const auto pos=std::distance(words.begin(),it);
      require(pos>=0&&pos<9,"candidate index for actual selection");
      p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(static_cast<unsigned>('1'+pos),0)),id,&r);
      require(r.find(L"commit=mor")!=std::wstring::npos||r.find(L"commit= mor")!=std::wstring::npos,"actual Latin commit during old profile training");
    }
    std::cout<<"PASS: eight actual Latin candidate commits in old profile (learning outcome engine-dependent)\n";
  } else {
    auto words=candidate_page(p,id,"mor");
    require(!words.empty()&&words.front()==L"默认","upgraded profile mor prefers 默认");
    for(const auto& word:words) require(word!=L"mor"&&word!=L"mor ","hidden mor must not appear in upgraded first page");
    std::cout<<"PASS: mor top1 on upgraded model-enabled profile\n";
  }
  p.request(CREE_IPC_END_SESSION,0,id);
}
static void quality(){
  TestPipe p;std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-quality.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"quality session");
  unsigned top1=0,top5=0,total=0;
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
    {"mor",L"默认"},{"nihao",L"你好"},{"xiexie",L"谢谢"},{"women",L"我们"},
    {"meiyou",L"没有"},{"ranhou",L"然后"},{"zuijin",L"最近"},{"queding",L"确定"},
    {"shiyong",L"使用"},{"shujuku",L"数据库"},{"shagnxin",L"伤心"},
    {"womenjintianquxuexiao",L"我们今天去学校"},{"woxiangxuexibiancheng",L"我想学习编程"}}){
    const auto words=candidate_page(p,id,sample.first);
    const bool first=!words.empty()&&words.front()==sample.second;
    const auto fifth=words.begin()+std::min<size_t>(5,words.size());
    const bool five=std::find(words.begin(),fifth,sample.second)!=fifth;
    top1+=first;top5+=five;++total;
    std::cout<<sample.first<<" top1="<<first<<" top5="<<five<<" candidates="<<words.size()<<"\n";
  }
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"Synthetic quality exact matches: top1="<<top1<<"/"<<total<<" top5="<<top5<<"/"<<total<<"\n";
}
static void abbreviation_quality(){
  TestPipe p;std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-abbreviation.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"abbreviation quality session");
  unsigned top3=0,total=0;
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
    {"nh",L"你好"},{"wm",L"我们"},{"my",L"没有"},{"rh",L"然后"},{"wsm",L"为什么"},{"srf",L"输入法"},{"sjk",L"数据库"},{"bzd",L"不知道"}}){
    const auto words=candidate_page(p,id,sample.first);
    const auto end=words.begin()+std::min<size_t>(3,words.size());
    const bool hit=std::find(words.begin(),end,sample.second)!=end;
    top3+=hit;++total;
    std::cout<<sample.first<<" abbreviation top3="<<hit<<" candidates="<<words.size()<<"\n";
  }
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"Abbreviation quality top3="<<top3<<"/"<<total<<"\n";
  require(top3>=6,"Common abbreviation top3 quality minimum 6/8");
}
static void mixed_quality(){
  TestPipe p;std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-mixed-quality.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"mixed quality session");
  unsigned mixedHits=0,longHits=0;
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
    {"nih",L"你好"},{"nhao",L"你好"},{"wom",L"我们"},{"wmen",L"我们"},
    {"shujk",L"数据库"},{"sjuku",L"数据库"}}){
    auto words=candidate_page(p,id,sample.first);
    auto end=words.begin()+std::min<size_t>(5,words.size());
    bool hit=std::find(words.begin(),end,sample.second)!=end;mixedHits+=hit;
    std::cout<<sample.first<<" mixed top5="<<hit<<"\n";
  }
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
    {"womenjintianquxuexiao",L"我们今天去学校"},{"woxiangxuexibiancheng",L"我想学习编程"}}){
    auto words=candidate_page(p,id,sample.first);
    auto end=words.begin()+std::min<size_t>(5,words.size());
    longHits+=std::find(words.begin(),end,sample.second)!=end;
  }
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"Mixed quality top5="<<mixedHits<<"/6, long sentence top5="<<longHits<<"/2\n";
  require(mixedHits>=4 && longHits>=1,"Mixed spelling and long sentence quality gate");
}
static void ipc_tests(bool completion=true){
  TestPipe p;
  std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-regression.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"start session");
  require(p.request(CREE_IPC_ECHO,0,id,&r)==id,"echo");
  require(r.empty(),"plain echo has no response body");
  require(p.request(CREE_IPC_ECHO,1,id,&r)==id,"read-only status");
  require(r.find(L"status.ascii_mode=")!=std::wstring::npos,"status field");
  require(r.find(L"\ncommit=")==std::wstring::npos,"status query must not return commit");
  require(p.request(CREE_IPC_UPDATE_INPUT_POS_FULL,0,id,&r,L"-7680 2160 -7680 2190")==1,"Full signed physical caret IPC");
  require(p.request(CREE_IPC_UPDATE_INPUT_POS_FULL,0,id,&r,L"8000 4200 8000 4224")==1,"Full positive caret beyond legacy saturation");
  require(p.request(CREE_IPC_UPDATE_INPUT_POS_FULL,0,id,&r,L"1 2 3")==0,"Reject malformed full caret");
  require(p.request(CREE_IPC_UPDATE_INPUT_POS_FULL,0,id,&r,L"1 2 3 4x")==0,"Reject trailing caret payload");
  auto menu=[&](const char* code){return candidate_page(p,id,code);};
  auto candidate=[&](const char* code,const wchar_t* expected){
    auto list=menu(code);return std::find(list.begin(),list.end(),expected)!=list.end();
  };
  auto ordered=[&](const char* code,std::initializer_list<const wchar_t*> values){
    auto list=menu(code);auto pos=list.begin();
    for(auto v:values){pos=std::find(pos,list.end(),v);if(pos==list.end())return false;++pos;}
    return true;
  };
  std::wstring preview;
  const DWORD preview_ok=p.request(CREE_IPC_QUERY_CANDIDATES,0,0,&preview,L"mor");
  require(preview_ok==1 && preview.rfind(L"creeq1\n",0)==0,"real isolated candidate query");
  require(preview.find(L"e9bb98e8aea4")!=std::wstring::npos,"candidate preview includes 默认");
  require(preview.find(L"\n6d6f72\n")==std::wstring::npos,"candidate preview excludes hidden mor");
  require(p.request(CREE_IPC_ECHO,1,id,&r)==id,"original session survives preview");
  auto mor=menu("mor");
  require(!mor.empty() && mor.front()==L"默认","Chinese mor must prefer 默认 on a clean profile");
  for(const auto& word:mor) require(word!=L"mor"&&word!=L"mor ","hidden mor must not appear in clean first page");
  require(candidate("nihao",L"你好"),"Initial Chinese session: nihao");
  auto select_exact=[&](const char* code,const wchar_t* word) {
    auto words=candidate_page(p,id,code,true);
    auto hit=std::find(words.begin(),words.end(),word);
    require(hit!=words.end() && hit-words.begin()<9,"exact unpadded candidate");
    auto number=static_cast<unsigned>('1'+(hit-words.begin()));
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(number,0)),id,&r);
    require(r.find(std::wstring(L"commit=")+word+L"\n")!=std::wstring::npos,"unaltered English selection");
  };
  require(candidate("python",L"Python"),"Chinese exact Python name candidate");
  require(candidate("github",L"GitHub"),"Chinese exact GitHub name candidate");
  require(candidate("chatgpt",L"ChatGPT"),"Chinese exact ChatGPT name candidate");
  select_exact("python",L"Python");
  select_exact("github",L"GitHub");
  std::cout<<"PASS: Chinese-mode Latin selections without automatic spaces\n";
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
  for(const auto& symbol:std::vector<std::pair<const char*,const wchar_t*>>{
    {"douhao",L"，"},{"dunhao",L"、"},{"gantanhao",L"！"},{"jingtanhao",L"！"},
    {"wenhao",L"？"},{"juhao",L"。"},{"fenhao",L"；"},{"maohao",L"："},
    {"shuminghao",L"《》"},{"shengluehao",L"……"}})
    require(candidate(symbol.first,symbol.second),"Exact punctuation-name candidate");
  require(candidate("kaixin",L"😊"),"Full pinyin happy emoji");
  require(candidate("shangxin",L"😢"),"Full pinyin sad emoji");
  require(candidate("weiqu",L"🥹"),"Expanded emotion emoji");
  require(candidate("chigua",L"🍉"),"Expanded slang emoji");
  require(candidate("weiqu",L"(╥﹏╥)"),"Expanded kaomoji");
  require(candidate("women",L"我们"),"Common phrase women");
  require(candidate("meiyou",L"没有"),"Common phrase meiyou");
  require(candidate("nininininini",L"你你你你你你"),"personal word missing from real candidates");
  require(candidate("ciyuanyusuan",L"词元预算"),"domain word missing from real candidates");
  unsigned hits=0,top1=0,top5=0,total=0;
  for(const auto& sample:std::vector<std::pair<const char*,const wchar_t*>>{
    {"nihao",L"你好"},{"xiexie",L"谢谢"},{"renzhigongneng",L"认知功能"},
    {"shujuku",L"数据库"},{"jiansuozengqiangshengcheng",L"检索增强生成"},
    {"shangxiawenxuanze",L"上下文选择"},
    {"nihoa",L"你好"},{"shagnxin",L"伤心"},{"zhegnque",L"正确"},
    {"womenjintianquxuexiao",L"我们今天去学校"},{"woxiangxuexibiancheng",L"我想学习编程"},
    {"ruguoniyoushijian",L"如果你有时间"},{"wozaikandianying",L"我在看电影"},
    {"yinweixiayusuoyimeiqu",L"因为下雨所以没去"},
    {"chongxinanzhuangshurufa",L"重新安装输入法"}}) {
    auto words=menu(sample.first);
    if(!words.empty()&&words.front()==sample.second)++top1;
    auto fifth=words.begin()+std::min<size_t>(5,words.size());
    if(std::find(words.begin(),fifth,sample.second)!=fifth)++top5;
    if(std::find(words.begin(),words.end(),sample.second)!=words.end())++hits;
    ++total;
  }
  std::cout<<"Synthetic corpus exact matches: top1="<<top1<<"/"<<total
           <<" top5="<<top5<<"/"<<total<<" current_page="<<hits<<"/"<<total<<"\n";
  // IPC-only synthetic timing. Never equate this with real editor/paint latency.
  std::vector<double> samples;
  for(int run=0;run<30;++run){
    const auto start=std::chrono::steady_clock::now();
    require(candidate("nihao",L"你好"),"Repeated synthetic candidate");
    samples.push_back(std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-start).count());
  }
  std::sort(samples.begin(),samples.end());
  std::cout<<"Synthetic nihao full-query IPC ms p50="<<samples[15]<<" p95="<<samples[28]<<" n=30\n";
  auto shift=[&](unsigned key){
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(key,0)),id,&r);
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(key,ibus::RELEASE_MASK)),id,&r);
  };
  p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
  auto sendKey=[&](unsigned key,unsigned mask){
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(key,mask)),id,&r);
  };
  auto mixed=[&](const char* raw,unsigned symbol,const std::wstring& expected,unsigned side){
    for(const char* k=raw;*k;k++)sendKey(*k,0);
    sendKey(side,0);
    sendKey(symbol,ibus::SHIFT_MASK);
    require(r.find(L"commit="+expected+L"\n")!=std::wstring::npos,"literal symbol text");
    require(r.find(L"status.ascii_mode=0")!=std::wstring::npos &&
            r.find(L"status.composing=0")!=std::wstring::npos,"mixed symbol clears preedit only");
    sendKey(symbol,ibus::SHIFT_MASK|ibus::RELEASE_MASK);
    require(r.find(L"\ncommit=")==std::wstring::npos,"symbol release has no duplicate commit");
    sendKey(side,ibus::RELEASE_MASK);
    require(r.find(L"status.ascii_mode=0")!=std::wstring::npos &&
            r.find(L"\ncommit=")==std::wstring::npos,"chord does not become a Shift tap");
  };
  mixed("nihao",'_',L"nihao_",ibus::Shift_L);
  mixed("test",'(',L"test(",ibus::Shift_R);
  mixed("name",')',L"name)",ibus::Shift_L);
  mixed("abc",'!',L"abc!",ibus::Shift_L);
  mixed("",'_',L"——",ibus::Shift_L);
  require(candidate("nihao",L"你好"),"normal Chinese selection after mixed symbol");
  std::cout<<"PASS: literal Shift symbols, idle punctuation and Chinese language retained\n";
  for(char k:std::string("hello"))
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(k,0)),id,&r);
  shift(ibus::Shift_R);
  require(r.find(L"commit=hello\n")!=std::wstring::npos && r.find(L"status.ascii_mode=0")!=std::wstring::npos,
          "Temporary Shift commits literal hello and stays Chinese");
  require(candidate("nihao",L"你好"),"Next input Chinese after literal commit");
  if (!completion) {
    shift(ibus::Shift_L);
    require(r.find(L"status.ascii_mode=1")!=std::wstring::npos,"Disabled completion: ordinary English");
    require(r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Disabled completion: no schema switch");
    require(!candidate("hell",L"hello"),"Disabled completion must not suggest English");
    shift(ibus::Shift_L);
    require(candidate("nihao",L"你好"),"Disabled completion: Chinese returns");
    shift(ibus::Shift_R);
    require(r.find(L"status.ascii_mode=1")!=std::wstring::npos,"Temporary raw English");
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(ibus::space,0)),id,&r);
    require(r.find(L"status.ascii_mode=0")!=std::wstring::npos,"Raw boundary restores Chinese");
    p.request(CREE_IPC_END_SESSION,0,id);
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
  select_exact("hell",L"hello");
  select_exact("hell",L"hello");
  std::cout<<"PASS: consecutive English completions without automatic spaces\n";
  shift(ibus::Shift_L);
  require(r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Shift returns to Pinyin");
  require(candidate("nihao",L"你好"),"Pinyin candidate after English mode");
  auto type=[&](const char* text){
    for(const char* k=text;*k;++k)
      p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(*k,0)),id,&r);
  };
  auto press=[&](unsigned key){
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(key,0)),id,&r);
  };
  shift(ibus::Shift_R);
  require(r.find(L"status.schema_id=wanxiang_english")!=std::wstring::npos,"Temporary English schema");
  type("hell");
  require(r.find(L"hello")!=std::wstring::npos,"Temporary English candidate");
  press(ibus::space);
  require(r.find(L"commit=")!=std::wstring::npos&&r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Temporary English commits and restores Chinese");
  shift(ibus::Shift_L);
  shift(ibus::Shift_R);
  require(r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Temporary Chinese schema");
  type("nihao");
  require(r.find(L"你好")!=std::wstring::npos,"Temporary Chinese candidate");
  press(ibus::space);
  require(r.find(L"commit=你好")!=std::wstring::npos&&r.find(L"status.schema_id=wanxiang_english")!=std::wstring::npos,"Temporary Chinese commits and restores English");
  shift(ibus::Shift_R);type("nihao");press(ibus::Escape);
  require(r.find(L"status.schema_id=wanxiang_english")!=std::wstring::npos,"Temporary Chinese cancel restores English");
  shift(ibus::Shift_L);
  require(candidate("nihao",L"你好"),"Stable Chinese after temporary tests");
  for(int i=0;i<4;++i){
    shift(ibus::Shift_L);
    require(candidate("hell",L"hello"),"Repeated toggle English");
    shift(ibus::Shift_L);
    require(candidate("nihao",L"你好"),"Repeated toggle Chinese");
  }
  // Return to Chinese from English with an unfinished composition.
  shift(ibus::Shift_L);
  for(char k:std::string("nihao"))
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(k,0)),id,&r);
  shift(ibus::Shift_R);
  require(r.find(L"commit=nihao\n")!=std::wstring::npos && r.find(L"status.schema_id=wanxiang_english\n")!=std::wstring::npos,
          "Right Shift commits literal pending English and retains English");
  shift(ibus::Shift_R);
  require(r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Idle Right Shift enters temporary Chinese");
  type("nihao");
  require(r.find(L"你好")!=std::wstring::npos,"Temporary Chinese after pending composition");
  p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
  require(candidate("hell",L"hello"),"Cancel returns stable English");
  shift(ibus::Shift_L);
  // Separate English application must not leak its schema into a Chinese session.
  DWORD chinese=id;
  id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cmd.exe\nsession.client_type=tsf\n.\n");
  require(id!=0&&candidate("hell",L"hello"),"Independent English application");
  DWORD english=id;
  id=chinese;
  p.request(CREE_IPC_FOCUS_IN,0,id);
  require(p.request(CREE_IPC_ECHO,1,id,&r)==id && r.find(L"status.schema_id=wanxiang\n")!=std::wstring::npos,"Chinese focus restores schema status");
  require(candidate("nihao",L"你好"),"Chinese session unaffected by English application");
  p.request(CREE_IPC_END_SESSION,0,english);
  p.request(CREE_IPC_END_SESSION,0,id);
  require(p.request(CREE_IPC_ECHO,1,id)==0,"closed session rejected");
  id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cmd.exe\nsession.client_type=tsf\n.\n");
  require(id!=0 && r.find(L"status.schema_id=wanxiang_english")!=std::wstring::npos,"App initial English state uses completion");
  require(candidate("hell",L"hello"),"English app candidate");
  shift(ibus::Shift_L);
  require(candidate("nihao",L"你好"),"English app can return to Chinese");
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"PASS: installed service IPC status, echo and session removal\n";
}
static void wechat_preedit(){
  TestPipe p;std::wstring r;
  for(const auto* app:{L"wechat.exe",L"weixin.exe",L"notepad.exe"}){
    const auto id=p.request(CREE_IPC_START_SESSION,0,0,&r,
      std::wstring(L"action=session\nsession.client_app=")+app+L"\nsession.client_type=tsf\n.\n");
    require(id!=0,"WeChat TSF session");
    require(r.find(L"config.inline_preedit=0")!=std::wstring::npos,"WeChat default external mode");
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent('c',0)),id,&r);
    require(r.find(L"config.inline_preedit=0")!=std::wstring::npos &&
            r.find(L"ctx.preedit=c")!=std::wstring::npos,"WeChat TSF external preedit reply");
    p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
    p.request(CREE_IPC_END_SESSION,0,id);
  }
  std::cout<<"PASS: WeChat and Notepad executable names resolve external preedit on installed engine\n";
}
static void app_memory(){
  TestPipe p;std::wstring r;
  const auto create=[&](const std::wstring& app){
    return p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app="+app+L"\nsession.client_type=tsf\n.\n");
  };
  auto id=create(L"cree-app-memory-a.exe");
  require(id!=0 && r.find(L"status.ascii_mode=0")!=std::wstring::npos,"Memory A starts Chinese");
  auto tap=[&](DWORD sid,unsigned key){
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(key,0)),sid,&r);
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(key,ibus::RELEASE_MASK)),sid,&r);
  };
  tap(id,ibus::Shift_L);
  require(r.find(L"status.ascii_mode=1")!=std::wstring::npos,"Memory A stable English");
  p.request(CREE_IPC_END_SESSION,0,id);
  id=create(L"cree-app-memory-b.exe");
  require(id!=0 && r.find(L"status.ascii_mode=0")!=std::wstring::npos,"Memory B independent");
  tap(id,ibus::Shift_R);
  require(r.find(L"status.ascii_mode=1")!=std::wstring::npos,"Temporary B English");
  p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
  p.request(CREE_IPC_END_SESSION,0,id);
  id=create(L"cree-app-memory-b.exe");
  require(id!=0 && r.find(L"status.ascii_mode=0")!=std::wstring::npos,"Temporary B not remembered");
  p.request(CREE_IPC_END_SESSION,0,id);
  id=create(L"cree-app-memory-a.exe");
  require(id!=0 && r.find(L"status.ascii_mode=1")!=std::wstring::npos,"Recreated A remembers stable English");
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"PASS: per-application language memory and temporary isolation\n";
}
static BOOL CALLBACK find_candidate(HWND hwnd,LPARAM data){
  if(IsWindowVisible(hwnd)&&GetPropW(hwnd,L"CreeIME.CandidateWindow")==reinterpret_cast<HANDLE>(1)){
    *reinterpret_cast<HWND*>(data)=hwnd;return FALSE;
  }
  return TRUE;
}
static void window_delete_regression(){
  using namespace cree_window_trace;
  struct Capture {
    HANDLE handle=nullptr;
    volatile LONG* words=nullptr;
    ~Capture(){if(words){InterlockedExchange(words+1,0);UnmapViewOfFile(const_cast<LONG*>(words));}if(handle)CloseHandle(handle);}
  } capture;
  capture.handle=CreateFileMappingW(INVALID_HANDLE_VALUE,nullptr,PAGE_READWRITE,0,bytes,L"Local\\CreeIME.WindowTrace.v028");
  const DWORD creation=GetLastError();
  require(capture.handle&&creation!=ERROR_ALREADY_EXISTS,"fresh native trace mapping");
  capture.words=static_cast<volatile LONG*>(MapViewOfFile(capture.handle,FILE_MAP_WRITE,0,0,bytes));
  require(capture.words!=nullptr,"native trace mapping view");
  InterlockedExchange(capture.words,magic);
  InterlockedExchange(capture.words+2,static_cast<LONG>(GetTickCount()));
  InterlockedExchange(capture.words+1,1);
  TestPipe p;std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-window-regression.exe\nsession.client_type=imm\nsession.client_revision=43\n.\n");
  require(id!=0,"window test session");
  POINT point{0,0};const auto monitor=MonitorFromPoint(point,MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO mi{};mi.cbSize=sizeof(mi);
  require(GetMonitorInfo(monitor,&mi)!=0,"window test monitor");
  const long x=mi.rcWork.left+80,y=mi.rcWork.top+80;
  const std::wstring pos=std::to_wstring(x)+L" "+std::to_wstring(y)+L" "+std::to_wstring(x)+L" "+std::to_wstring(y+24);
  const auto position=[&](){require(p.request(CREE_IPC_UPDATE_INPUT_POS_FULL,0,id,&r,pos)==1,"window test caret");};
  const auto key=[&](unsigned k){p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(k,0)),id,&r);};
  HWND window=nullptr;RECT initial{};
  unsigned samples=0,moves=0,resizes=0;
  auto sample=[&](){
    // A subsequent request acts as a barrier after the previous key/UI work.
    require(p.request(CREE_IPC_ECHO,0,id)==id,"window test session barrier");
    HWND hwnd=nullptr;RECT rect{};
    for(int i=0;i<20;++i){
      hwnd=nullptr;EnumWindows(find_candidate,reinterpret_cast<LPARAM>(&hwnd));
      if(hwnd&&GetWindowRect(hwnd,&rect)&&rect.right>rect.left&&rect.bottom>rect.top)break;
      Sleep(10);hwnd=nullptr;
    }
    require(hwnd!=nullptr,"actual candidate HWND visible");
    if(!window){window=hwnd;initial=rect;}
    require(window==hwnd,"candidate HWND retained during composition");
    if(initial.left!=rect.left||initial.top!=rect.top)++moves;
    if(initial.right-initial.left!=rect.right-rect.left||initial.bottom-initial.top!=rect.bottom-rect.top)++resizes;
    ++samples;
  };
  auto assertPlainPreedit=[&](){
    const auto begin=r.find(L"ctx.preedit=");
    require(begin!=std::wstring::npos,"External candidate contains preedit");
    const auto end=r.find(L'\n',begin);
    const auto line=r.substr(begin,end==std::wstring::npos?end:end-begin);
    require(line.find(L'^')==std::wstring::npos &&
            line.find(L'\u2038')==std::wstring::npos &&
            line.find(L'\u2041')==std::wstring::npos,"External preedit has no soft-cursor glyph");
  };
  position();key('n');assertPlainPreedit();position();sample();
  key('i');assertPlainPreedit();position();sample();
  // Fixed caret, varied real engine candidates, no commit or final empty state.
  for(int i=0;i<40;++i){
    for(char ch:std::string("haozhong")){key(ch);position();sample();}
    for(int j=0;j<8;++j){key(0xff08);position();sample();}
  }
  p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"Actual server candidate HWND samples="<<samples<<" moves="<<moves<<" resized_samples="<<resizes<<"\n";
  require(samples==642&&moves==0,"Fixed caret first/second key and input/delete must not move candidate HWND");
  InterlockedExchange(capture.words+1,0);
  const LONG total=load(capture.words+3);
  require(total>0&&total<=capacity,"bounded native events");
  unsigned frames=0,actual=0,serverKeys=0,phaseEvents=0,revisionEvents=0;
  for(LONG j=0;j<total;++j){
    auto* slot=capture.words+header+j*fields;
    if(load(slot)!=1)continue;
    const LONG type=load(slot+2);
    if(type==Frame&&load(slot+8)==1)++frames;
    if(type==ActualFrame&&load(slot+8)==1)++actual;
    if(type==ServerKeyPath){++serverKeys;if(load(slot+3)==43&&load(slot+4)==43)++revisionEvents;}
    if(type==PhaseDuration && load(slot+3)>=1 && load(slot+3)<=12 && load(slot+4)>=0)++phaseEvents;
  }
  require(serverKeys>0,"installed server key-path diagnostic received");
  require(revisionEvents>0,"server received native client revision");
  require(phaseEvents>0,"installed server phase duration diagnostic received");
  require(frames>0&&actual>0,"native source and actual window events received from installed server");
  std::cout<<"Native shared trace events="<<total<<" successful frames="<<frames<<" actual geometry="<<actual<<"\n";
}
// Exercise the actual service with position changes while switching status,
// and repeated focus transitions. Real GPU/driver long-run validation is separate.
static void resource_soak(){
  TestPipe p;std::wstring r;
  const std::wstring hello=L"action=session\nsession.client_app=cree-resource-soak.exe\nsession.client_type=tsf\nsession.client_revision=43\n.\n";
  const DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,hello);
  require(id!=0,"resource soak session");
  POINT point{0,0};MONITORINFO mi{};mi.cbSize=sizeof(mi);
  require(GetMonitorInfo(MonitorFromPoint(point,MONITOR_DEFAULTTOPRIMARY),&mi)!=0,"resource soak monitor");
  const auto pos=[&](unsigned n){
    const long x=mi.rcWork.left+40+static_cast<long>(n%160),y=mi.rcWork.top+40+static_cast<long>(n%80);
    const std::wstring rect=std::to_wstring(x)+L" "+std::to_wstring(y)+L" "+std::to_wstring(x)+L" "+std::to_wstring(y+24);
    require(p.request(CREE_IPC_UPDATE_INPUT_POS_FULL,0,id,&r,rect)==1,"resource soak position");
  };
  for(unsigned i=0;i<100;++i){
    p.request(CREE_IPC_FOCUS_IN,0,id);
    pos(i*10);
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(ibus::Shift_L,0)),id,&r);
    p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(ibus::Shift_L,ibus::RELEASE_MASK)),id,&r);
    for(unsigned j=1;j<10;++j)pos(i*10+j);
    p.request(CREE_IPC_FOCUS_OUT,0,id);
  }
  require(p.request(CREE_IPC_ECHO,0,id)==id,"resource soak live session");
  p.request(CREE_IPC_END_SESSION,0,id);
  std::cout<<"PASS: 1000 position requests, 100 focus cycles, 200 Shift callbacks in one service batch\n";
}
static void benchmark(){
  TestPipe p;std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-benchmark.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"benchmark session");
  std::vector<double> samples;
  for(int run=-5;run<100;++run){
    auto begin=std::chrono::steady_clock::now();
    p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
    for(char k:std::string("nihao"))p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(k,0)),id,&r);
    require(r.find(L"你好")!=std::wstring::npos,"benchmark candidate");
    p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
    if(run>=0)samples.push_back(std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-begin).count());
  }
  p.request(CREE_IPC_END_SESSION,0,id);
  std::sort(samples.begin(),samples.end());
  std::cout<<"Cree synthetic query IPC only: n=100 p50_ms="<<samples[49]<<" p95_ms="<<samples[94]<<" max_ms="<<samples.back()<<"\n";
}
static void report(const char* label,std::vector<double> values){
  require(!values.empty(),"no timing samples");
  std::sort(values.begin(),values.end());
  auto percentile=[&](size_t n){return values[(values.size()*n+99)/100-1];};
  const auto slow=std::count_if(values.begin(),values.end(),[](double ms){return ms>=50.0;});
  std::cout<<label<<" n="<<values.size()<<" p50_ms="<<percentile(50)
    <<" p95_ms="<<percentile(95)<<" p99_ms="<<percentile(99)
    <<" max_ms="<<values.back()<<" over_50ms="<<slow<<"\n";
}
static void stress(bool long_only){
  TestPipe p;
  std::wstring r;
  DWORD id=p.request(CREE_IPC_START_SESSION,0,0,&r,L"action=session\nsession.client_app=cree-benchmark.exe\nsession.client_type=tsf\n.\n");
  require(id!=0,"stress session");
  std::vector<double> key_samples,switch_samples;
  const std::string query=long_only?"jinriwoxiwangnenggouzaidian naoshangshuruzhongwenbingqiebuchuxiankadun":"nihaozhong";
  const std::string code=[&]{std::string t=query;t.erase(std::remove(t.begin(),t.end(),' '),t.end());return t;}();
  const int rounds=long_only?20:1000;
  for(int run=0;run<rounds;++run){
    p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
    for(char ch:code){
      const auto begin=std::chrono::steady_clock::now();
      p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(ch,0)),id,&r);
      key_samples.push_back(std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-begin).count());
    }
    require(r.find(L"status.ascii_mode=0")!=std::wstring::npos,"Chinese status during stress");
    if(run%50==0)require(p.request(CREE_IPC_ECHO,0,id)==id,"stress session lost");
  }
  if(!long_only){
    require(key_samples.size()==10000,"10k input sample count");
    p.request(CREE_IPC_CLEAR_COMPOSITION,0,id);
    for(int i=0;i<1000;++i){
      const auto begin=std::chrono::steady_clock::now();
      p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(ibus::Shift_L,0)),id,&r);
      p.request(CREE_IPC_PROCESS_KEY_EVENT,static_cast<DWORD>(cree::KeyEvent(ibus::Shift_L,ibus::RELEASE_MASK)),id,&r);
      switch_samples.push_back(std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-begin).count());
      require(r.find(i%2==0?L"status.ascii_mode=1":L"status.ascii_mode=0")!=std::wstring::npos,"language state after Shift");
    }
    report("synthetic_language_switch",switch_samples);
  }
  p.request(CREE_IPC_END_SESSION,0,id);
  report(long_only?"synthetic_long_sentence_keys":"synthetic_10000_keydowns",key_samples);
}
int wmain(int argc,wchar_t** argv){
  try {text_tests(); if(argc>1&&std::wstring(argv[1])==L"--candidate-edits")candidate_edits();else if(argc>1&&std::wstring(argv[1])==L"--ipc")ipc_tests();else if(argc>1&&std::wstring(argv[1])==L"--ipc-off")ipc_tests(false);else if(argc>1&&std::wstring(argv[1])==L"--isolation")isolation_test();else if(argc>1&&std::wstring(argv[1])==L"--learn-mor")mor_upgrade(true);else if(argc>1&&std::wstring(argv[1])==L"--mor-upgrade")mor_upgrade(false);else if(argc>1&&std::wstring(argv[1])==L"--quality")quality();else if(argc>1&&std::wstring(argv[1])==L"--abbreviation-quality")abbreviation_quality();else if(argc>1&&std::wstring(argv[1])==L"--mixed-quality")mixed_quality();else if(argc>1&&std::wstring(argv[1])==L"--wechat-preedit")wechat_preedit();else if(argc>1&&std::wstring(argv[1])==L"--app-memory")app_memory();else if(argc>1&&std::wstring(argv[1])==L"--window-delete")window_delete_regression();else if(argc>1&&std::wstring(argv[1])==L"--resource-soak")resource_soak();else if(argc>1&&std::wstring(argv[1])==L"--benchmark")benchmark();else if(argc>1&&std::wstring(argv[1])==L"--stress")stress(false);else if(argc>1&&std::wstring(argv[1])==L"--long-benchmark")stress(true); return 0;}
  catch(const std::exception& e){std::cerr<<e.what()<<"\n";return 1;}
}
