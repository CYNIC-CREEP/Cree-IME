// Synthetic private SDK probe: full deployed Cree data, no server, TSF or IPC.
#define NOMINMAX
#include <windows.h>
#include <rime_api.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <vector>
#include <map>
#include <fstream>
#include <string>
namespace fs=std::filesystem;
using Clock=std::chrono::steady_clock;
static void require(bool ok,const char* phase){
  if(!ok){std::fprintf(stderr,"FAIL %s\n",phase);std::exit(1);}
}
int wmain(int argc,wchar_t** argv){
  if(argc!=3 || !std::getenv("GITHUB_ACTIONS"))return 3;
  const fs::path root=fs::absolute(argv[1]);
  const auto shared=(root/L"data").u8string(), user=(root/L"user").u8string(), logs=(root/L"logs").u8string();
  fs::create_directories(root/L"user");
  fs::create_directories(root/L"logs");
  RIME_STRUCT(RimeTraits,traits);
  traits.shared_data_dir=shared.c_str();
  traits.user_data_dir=user.c_str();
  traits.prebuilt_data_dir=traits.shared_data_dir;
  traits.distribution_name="Cree performance probe";
  traits.distribution_code_name="cree-performance";
  traits.distribution_version="0.0.37";
  traits.app_name="rime.cree-compare";
  traits.log_dir=logs.c_str();
  auto* api=rime_get_api();
  api->setup(&traits);
  if(std::wstring(argv[2])==L"--deploy"){
    api->deployer_initialize(nullptr);
    require(api->deploy() && api->deploy_config_file(fs::exists(root/"data"/"cree.yaml")?"cree.yaml":"weasel.yaml","config_version"),"deploy");
    return 0;
  }
  api->initialize(nullptr);
  auto create=[&]{
    auto id=api->create_session();
    require(id && api->select_schema(id,"wanxiang"),"session");
    api->set_option(id,"ascii_mode",False);
    return id;
  };
  const auto id=create();
  if(std::wstring(argv[2])==L"--coverage"){
    api->set_property(id,"client_type","tsf");
    api->set_option(id,"inline_preedit",True);
    std::ifstream in("cases.tsv");
    std::ofstream out(root/"result.tsv");
    std::string line;
    struct Counts{int samples=0,top=0,top3=0,page=0;};
    std::map<std::string,Counts> totals;
    int n=0;
    while(std::getline(in,line)){
      const auto l=line.find('\t'),r=line.rfind('\t');
      require(l<r && r<line.size(),"fixture");
      const auto kind=line.substr(0,l),code=line.substr(l+1,r-l-1),target=line.substr(r+1);
      api->clear_composition(id);
      for(unsigned char c:code)api->process_key(id,c,0);
      RIME_STRUCT(RimeContext,ctx);
      require(api->get_context(id,&ctx),"context");
      int rank=0;
      for(int i=0;i<ctx.menu.num_candidates;++i)if(ctx.menu.candidates[i].text && target==ctx.menu.candidates[i].text){rank=i+1;break;}
      auto& metric=totals[kind];
      metric.samples++;
      metric.top+=rank==1;
      metric.top3+=rank && rank<=3;
      metric.page+=rank!=0;
      out<<line<<'\t'<<rank<<'\t'<<(ctx.menu.num_candidates?ctx.menu.candidates[0].text:"")<<'\n';
      ++n;
      api->free_context(&ctx);
    }
    for(auto& pair:totals){
      auto& x=pair.second;
      std::printf("%s samples=%d top1=%d top3=%d page=%d\n",pair.first.c_str(),x.samples,x.top,x.top3,x.page);
    }
    require(n==2995 && out.good(),"complete corpus");
    require(api->destroy_session(id),"end");
    api->finalize();
    return 0;
  }
  if(std::wstring(argv[2])==L"--spelling"){
    api->set_property(id,"client_type","tsf");
    auto page=[&](const std::string& s) {
      api->clear_composition(id);
      for(char key:s) api->process_key(id,key,0);
      RIME_STRUCT(RimeContext,ctx);
      require(api->get_context(id,&ctx),"test context");
      std::vector<std::string> list;
      std::printf("%s",s.c_str());
      for(int j=0;j<ctx.menu.num_candidates;++j){
        list.push_back(ctx.menu.candidates[j].text);
        std::printf(" [%s]",list.back().c_str());
      }
      std::puts("");
      api->free_context(&ctx);
      return list;
    };
    int exact=0,corrected=0;
    const std::vector<std::pair<std::string,std::string>> reference={
      {"tijiao",u8"提交"},{"nihao",u8"你好"},{"gongzuo",u8"工作"},{"jintian",u8"今天"},
      {"weixin",u8"微信"},{"shurufa",u8"输入法"},{"xitong",u8"系统"},{"xiexie",u8"谢谢"}};
    const std::vector<std::pair<std::string,std::string>> mistakes={
      {"tijaiao",u8"提交"},{"tijao",u8"提交"},{"tijaio",u8"提交"},{"tijiaoo",u8"提交"},
      {"tijiap",u8"提交"},{"tijioa",u8"提交"},{"gognzuo",u8"工作"},{"jintain",u8"今天"},
      {"weixni",u8"微信"},{"xitnog",u8"系统"},{"kaiifa",u8"开发"},{"womeb",u8"我们"},
      {"csehi",u8"测试"},{"wojintianyaotijaiaoshenqing",u8"我今天要提交申请"}};
    for(const auto& row:reference){
      auto result=page(row.first);
      exact+=!result.empty() && result[0]==row.second;
    }
    for(const auto& row:mistakes){
      auto result=page(row.first);
      const auto end=result.begin()+std::min<size_t>(result.size(),3);
      corrected+=std::find(result.begin(),end,row.second)!=end;
    }
    std::printf("exact=%d/8 corrected=%d/14\n",exact,corrected);
    const auto symbols=page("weiqu");
    require(std::find(symbols.begin(),symbols.end(),u8"(╥﹏╥)")!=symbols.end(),"kaomoji preserved");
    require(std::find(symbols.begin(),symbols.end(),u8"🥹")!=symbols.end(),"emoji preserved");
    auto sample=page("tijaiao");
    require(exact==8 && corrected==14 && !sample.empty() && sample.front()==u8"提交","spelling gate");
    require(api->destroy_session(id),"end");
    api->finalize();
    return 0;
  }
  auto measure=[&](const char* label){
    std::vector<long long> times;
    for(int i=0;i<110;++i){
      for(int key:{110,105,0xff08,0xff1b}){
        auto t=Clock::now();
        api->process_key(id,key,0);
        RIME_STRUCT(RimeContext,ctx);
        require(api->get_context(id,&ctx),"context");
        if(key==110 || key==105)require(ctx.menu.num_candidates>0,"Chinese candidates");
        api->free_context(&ctx);
        if(i>=10)times.push_back(std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-t).count());
      }
    }
    std::sort(times.begin(),times.end());
    std::printf("%s %s n=400 us p50=%lld p95=%lld p99=%lld max=%lld\n",api->get_version(),label,
      times[199],times[379],times[395],times[399]);
    std::fflush(stdout);
  };
  measure("one");
  std::vector<RimeSessionId> other;
  for(int i=0;i<8;++i)other.push_back(create());
  measure("nine");
  for(auto session:other)require(api->destroy_session(session),"close");
  measure("one-after");
  require(api->destroy_session(id),"final");
  api->finalize();
}
