#pragma once
#include <cstddef>
#include <string>
// Registry byte count includes exactly one trailing NUL. No truncated or
// embedded-NUL paths are accepted; the caller independently checks REG_SZ.
inline bool CreeReadRegistryPath(const wchar_t* data,std::size_t bytes,
                                std::size_t capacity,std::wstring& out){
  out.clear();
  if(!data||bytes<sizeof(wchar_t)||bytes>capacity||
     bytes%sizeof(wchar_t))return false;
  const auto count=bytes/sizeof(wchar_t);
  if(count<2||data[count-1]!=L'\0')return false;
  const std::wstring path(data,count-1);
  if(path.find(L'\0')!=std::wstring::npos)return false;
  out=path;
  return true;
}
