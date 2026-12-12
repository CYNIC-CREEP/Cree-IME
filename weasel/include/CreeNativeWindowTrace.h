#pragma once
#include <windows.h>
#include <chrono>
#include <CreePerfCounters.h>
// Diagnostic transport is created only by the settings process, in the current
// Windows session, with its default security descriptor. No file writes, input
// text, HWNDs, process names, key codes, or pointers are recorded.
namespace cree_window_trace {
constexpr LONG magic=0x43525728, capacity=8192, fields=9, header=4;
constexpr DWORD bytes=(header+capacity*fields)*sizeof(LONG);
enum Event:LONG {RawSync=1,RawAsync=2,Accepted=3,Suppressed=4,Frame=5,
                 Visible=6,Hidden=7,FirstDeferred=8,Miss=9,HostUI=10,ActualFrame=11,
                 TsfKeyPath=12,ServerKeyPath=13,PhaseDuration=14,ServerPositionStaged=15,D2DTextPass=16,D2DTextSkipped=17};
// PhaseDuration: a=phase, b=elapsed microseconds. No keys or text.
enum Phase:LONG {EchoRoundtrip=1,KeyRoundtrip=2,PositionRoundtrip=3,EditQueue=4,EditApply=5,HostTextExtent=6,HostInlineWrite=7,PanelRefresh=8,PanelPaint=9,EngineKey=10,ServerResponse=11,EditRequest=12};
inline LONG load(volatile LONG* p){return InterlockedCompareExchange(p,0,0);}
inline bool record(Event event,LONG a=0,LONG b=0,LONG c=0,LONG d=0,LONG extra=0,LONG result=0) {
  // Avoid a kernel lookup on every key when diagnostics are not running.
  static thread_local DWORD lastMiss=0;
  static thread_local bool throttled=false;
  const DWORD now=GetTickCount();
  if(throttled && now-lastMiss<100)return false;
  HANDLE map=OpenFileMappingW(FILE_MAP_WRITE,FALSE,L"Local\\CreeIME.WindowTrace.v028");
  if(!map){lastMiss=now;throttled=true;return false;}
  bool recorded=false;
  auto* v=static_cast<volatile LONG*>(MapViewOfFile(map,FILE_MAP_WRITE,0,0,bytes));
  if(v){
    if(load(v)==magic && load(v+1)==1){
      const DWORD elapsed=now-static_cast<DWORD>(load(v+2));
      if(elapsed<30000){
        // Saturating reservation: never overwrite a previous event.
        LONG index=load(v+3);
        while(index>=0 && index<capacity){
          const LONG previous=InterlockedCompareExchange(v+3,index+1,index);
          if(previous==index){
            volatile LONG* slot=v+header+index*fields;
            const LONG values[]={static_cast<LONG>(elapsed),event,a,b,c,d,extra,result};
            for(int i=0;i<8;++i)InterlockedExchange(slot+1+i,values[i]);
            InterlockedExchange(slot,1);
            recorded=true;
            break;
          }
          index=previous;
        }
      }
    }
    UnmapViewOfFile(const_cast<LONG*>(v));
  }
  CloseHandle(map);
  // An inactive, full or inaccessible capture must not cause a kernel mapping
  // attempt on every subsequent key. Active captures keep their original fidelity.
  throttled=!recorded;
  if(throttled)lastMiss=now;
  return recorded;
}
using TraceClock=std::chrono::steady_clock;
inline void duration(Phase phase,TraceClock::time_point start){
  const auto us=std::chrono::duration_cast<std::chrono::microseconds>(TraceClock::now()-start).count();
  cree_perf::observe(phase,us);
  record(PhaseDuration,phase,static_cast<LONG>(us>2147483647LL?2147483647LL:us));
}
class DurationScope {
  Phase phase_;TraceClock::time_point start_=TraceClock::now();
 public: explicit DurationScope(Phase phase):phase_(phase){}
  ~DurationScope(){duration(phase_,start_);}
};
}
