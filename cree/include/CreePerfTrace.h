#pragma once
#include <windows.h>
#include <chrono>
#include <cwchar>
// Opt-in local debugger output. No keycodes, text, candidates, app names,
// paths, session identifiers or remote logging. Read the flag once per process.
inline bool CreePerfEnabled(){
 static const bool enabled=[]{
  wchar_t flag[4]={};
  return GetEnvironmentVariableW(L"CREE_IME_PERF",flag,4)==1&&flag[0]==L'1';
 }();
 return enabled;
}
class CreePerfScope {
 using Clock=std::chrono::steady_clock;
 const wchar_t* phase_;
 bool enabled_;
 unsigned threshold_;
 Clock::time_point start_;
 public:
 explicit CreePerfScope(const wchar_t* phase,unsigned threshold=16):
  phase_(phase),enabled_(CreePerfEnabled()),threshold_(threshold),
  start_(enabled_?Clock::now():Clock::time_point{}){}
 ~CreePerfScope(){
  if(!enabled_)return;
  auto us=std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-start_).count();
  if(us<static_cast<long long>(threshold_)*1000)return;
  wchar_t line[160]={};
  swprintf_s(line,160,L"CreePerf phase=%ls duration_us=%lld\n",phase_,static_cast<long long>(us));
  OutputDebugStringW(line);
 }
};
