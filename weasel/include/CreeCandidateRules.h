#pragma once
#ifdef _WIN32
#include <windows.h>
#endif
#include <map>
#include <string>
#include <utility>
#include <algorithm>
#include <cstdint>

// The service is the only writer. An overlay leaves prior YAML, dictionaries
// and learning data intact. "reset" also masks an inherited user rule.
namespace cree_rules {
using Key = std::pair<std::string,std::string>;
using Table = std::map<Key,std::string>;
constexpr size_t MaxRows=4096, MaxBytes=1024*1024;
inline bool valid(const std::string& code,const std::string& text,const std::string& op){
  return !code.empty() && code.size()<=64 &&
    code.find_first_not_of("abcdefghijklmnopqrstuvwxyz")==std::string::npos &&
    !text.empty() && text.size()<=512 && text.front()!=' ' && text.back()!=' ' &&
    std::none_of(text.begin(),text.end(),[](unsigned char c){return c<32 || c==127;}) &&
    (op=="top" || op=="up" || op=="down" || op=="hide" || op=="reset");
}
inline bool decode(const std::string& data,Table& result){
  if(data.size()>MaxBytes)return false;
  Table rows;
  for(size_t pos=0;pos<data.size();){
    const size_t end=data.find('\n',pos);
    if(end==std::string::npos || end-pos>600 || rows.size()>=MaxRows)return false;
    const auto line=data.substr(pos,end-pos);
    const auto a=line.find('\t'),b=line.rfind('\t');
    if(a==b)return false;
    Key key{line.substr(0,a),line.substr(a+1,b-a-1)};
    auto op=line.substr(b+1);
    if(!valid(key.first,key.second,op) || !rows.emplace(key,op).second)return false;
    pos=end+1;
  }
  result.swap(rows);
  return true;
}
inline std::string encode(const Table& rows){
  std::string result;
  for(const auto& entry:rows)
    result+=entry.first.first+"\t"+entry.first.second+"\t"+entry.second+"\n";
  return result;
}
#ifdef _WIN32
// Storage operations run on initialization and explicit edits only.
class Store {
  std::wstring file_;
  std::string data_;
  bool loaded_=false;
  static bool ordinary(const std::wstring& path,bool directory=false){
    DWORD attr=GetFileAttributesW(path.c_str());
    return attr!=INVALID_FILE_ATTRIBUTES && !(attr&FILE_ATTRIBUTE_REPARSE_POINT) &&
           !!(attr&FILE_ATTRIBUTE_DIRECTORY)==directory;
  }
  bool read(std::string& out) const {
    out.clear();
    if(!ordinary(file_))return GetFileAttributesW(file_.c_str())==INVALID_FILE_ATTRIBUTES &&
                               GetLastError()==ERROR_FILE_NOT_FOUND;
    HANDLE h=CreateFileW(file_.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,
                         FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
    if(h==INVALID_HANDLE_VALUE)return false;
    LARGE_INTEGER size{};
    DWORD n=0;
    bool ok=GetFileSizeEx(h,&size) && size.QuadPart>=0 && size.QuadPart<=MaxBytes;
    if(ok){
      out.resize(static_cast<size_t>(size.QuadPart));
      ok=ReadFile(h,out.data(),static_cast<DWORD>(out.size()),&n,nullptr) && n==out.size();
    }
    CloseHandle(h);
    return ok && (out.empty() || MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,
                             out.data(),static_cast<int>(out.size()),nullptr,0)>0);
  }
 public:
  const std::string& data()const{return data_;}
  bool load(const std::wstring& root) {
    file_=root+L"\\cree-candidates-v036.tsv";
    data_.clear();
    Table rows;
    loaded_=ordinary(root,true) && read(data_) && decode(data_,rows);
    if(!loaded_)data_.clear();
    return loaded_;
  }
  bool edit(const std::string& code,const std::string& text,const std::string& op){
    if(!loaded_ || !valid(code,text,op))return false;
    Table rows;
    std::string before;
    if(!read(before) || before!=data_ || !decode(data_,rows))return false;
    rows[{code,text}]=op;
    auto next=encode(rows);
    if(rows.size()>MaxRows || next.size()>MaxBytes)return false;
    if(next==before)return true;
    const auto tmp=file_+L"."+std::to_wstring(GetCurrentProcessId())+L"."+
                   std::to_wstring(GetTickCount64())+L".tmp";
    HANDLE h=CreateFileW(tmp.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
    if(h==INVALID_HANDLE_VALUE)return false;
    DWORD written=0;
    bool ok=WriteFile(h,next.data(),static_cast<DWORD>(next.size()),&written,nullptr)
            && written==next.size() && FlushFileBuffers(h);
    CloseHandle(h);
    if(ok && ordinary(file_)){
      // Keep a recoverable copy even on an unsuccessful replacement.
      const auto bak=file_+L".previous";
      const auto pending=tmp+L".previous";
      const DWORD attr=GetFileAttributesW(bak.c_str());
      ok=(attr==INVALID_FILE_ATTRIBUTES || ordinary(bak)) &&
         CopyFileW(file_.c_str(),pending.c_str(),TRUE);
      if (ok && !MoveFileExW(pending.c_str(),bak.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)) {
        DeleteFileW(pending.c_str());
        ok=false;
      }
      if (ok) ok=MoveFileExW(tmp.c_str(),file_.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)!=FALSE;
    }else if(ok)ok=MoveFileExW(tmp.c_str(),file_.c_str(),MOVEFILE_WRITE_THROUGH)!=FALSE;
    if(!ok){DeleteFileW(tmp.c_str());return false;}
    data_.swap(next);
    return true;
  }
};
#endif
}
