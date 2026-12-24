#pragma once
#include <string>
inline bool CreeReadyStatus(const std::wstring& response) {
  auto line=[&](const std::wstring& key) {
    size_t pos=0;
    while(pos<response.size()){
      size_t end=response.find(L'\n',pos);
      auto entry=response.substr(pos,end==std::wstring::npos?end:end-pos);
      if(!entry.empty()&&entry.back()==L'\r')entry.pop_back();
      if(entry.compare(0,key.size(),key)==0)return entry.substr(key.size());
      if(end==std::wstring::npos)break;
      pos=end+1;
    }
    return std::wstring{};
  };
  auto schema=line(L"status.schema_id=");
  return line(L"status.disabled=")==L"0"&&
      (schema==L"wanxiang"||schema==L"wanxiang_english")&&
      (line(L"status.ascii_mode=")==L"0"||line(L"status.ascii_mode=")==L"1");
}
