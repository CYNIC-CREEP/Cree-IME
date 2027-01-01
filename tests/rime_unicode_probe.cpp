// CI only. Real pinned librime SDK, private synthetic directories, no TSF registration.
#include <windows.h>
#include <rime_api.h>
#include <filesystem>
#include <iostream>
#include <exception>
#include "learning_probe.h"
namespace fs=std::filesystem;
int wmain(int argc,wchar_t** argv){
  try{
    if((argc!=2 && argc!=3) || GetACP()!=CP_UTF8){
      std::cerr<<"Expected UTF-8 process ACP; actual="<<GetACP()<<"\n";
      return 2;
    }
    const fs::path root(argv[1]);
    const auto shared=root/L"data";
    const auto user=root/L"user";
    const auto logs=root/L"logs";
    fs::create_directories(user);
    fs::create_directories(logs);
    const auto shared_utf8=shared.u8string(),user_utf8=user.u8string(),log_utf8=logs.u8string();
    RIME_STRUCT(RimeTraits,traits);
    traits.shared_data_dir=shared_utf8.c_str();
    traits.user_data_dir=user_utf8.c_str();
    traits.prebuilt_data_dir=traits.shared_data_dir;
    traits.distribution_name="Cree IME CI Unicode";
    traits.distribution_code_name="cree-ime-ci";
    traits.distribution_version="0.44.3";
    traits.app_name="rime.cree-unicode-ci";
    traits.log_dir=log_utf8.c_str();
    auto* api=rime_get_api();
    if(!api)return 3;
    api->setup(&traits);
    if(argc==3) {
      if(!fs::is_regular_file(root/L"isolated-v442.flag"))return 7;
      const std::wstring flag(argv[2]);
      if(flag==L"--exercise")patch_test::exercise(api);
      else if(flag==L"--inspect")patch_test::inspect(api, root);
      else return 7;
      return 0;
    }
    api->deployer_initialize(nullptr);
    if(!api->deploy() || !api->deploy_config_file("cree.yaml","config_version"))return 4;
    if(!fs::is_regular_file(user/L"build"/L"wanxiang.schema.yaml") ||
       !fs::is_regular_file(user/L"build"/L"cree.yaml"))return 5;
    std::cout<<"PASS real librime deployment using UTF-8 program, user and log paths\n";
    return 0;
  }catch(const std::exception& ex){
    std::cerr<<"Unicode deployment exception: "<<ex.what()<<"\n";
    return 6;
  }
}
