#pragma once
#include <windows.h>
#include <chrono>
#include <cstdint>
#include <cwchar>

// One fixed, anonymous statistics page per process. No event stream, user
// strings, keys, paths, pointers, handles or IPC identifiers. The collector
// only needs read access. Never use shared values for service decisions.
namespace cree_perf {
// Monotonic component revision, independent of the displayed release.
// Older clients and servers still use the same statistics page layout.
constexpr LONG native_revision=46;
enum Counter {
  Revision, Connections, ConnectionsPeak, Workers, WorkersPeak, Sessions,
  SessionsPeak, Created, Removed, Closed, Orphans, TransportErrors,
  Maintenance, Reconnect, Pending, PendingPeak, Merged, Abandoned, Rejected,
  Commits, Frames, PublishFailed, DrawBegin, DrawEnd, DrawText, Targets,
  TargetLost, Shown, Hidden, OwnerMismatch, NoReply, Callback, TargetReleased,
  Software, DefaultRenderer, Position, Accepted, EngineDestroyed, EngineMissing,
  SpareEngines, SpareSwitches,
  ChoiceFirst, ChoiceSecond, ChoiceThird, ChoiceRest, ChoiceLaterPage,
  Preparations, PreparationMicros,
  SlowEngineMeasured, SlowEngineWallUs, SlowEngineCpuUs, SlowEngineUnknown
};
static_assert(SlowEngineMeasured==48 && SlowEngineUnknown==51,"Service diagnostic ABI");
static_assert(ChoiceFirst == 41 && ChoiceLaterPage == 45, "Local report ABI");
enum Phase {
  Echo=1, Key, PositionIpc, Queue, Apply, Extent, InlineWrite, Refresh, Paint,
  ProcessKey, Respond, Request, LockWait, LockHold, ServerWrite, ClientWrite,
  ClientRead, ServerUI, Parse, Latest, Ensure, TsfKey, Publish, CommitWrite,
  Tray, Context, Layout, BuildReply, PipeRead, KeyToCommit, KeyToFrame, Count
};
constexpr unsigned words=64, stride=20;
constexpr unsigned buckets[]={100,250,500,1000,2000,4000,8000,12000,16000,
                              24000,33000,50000,75000,100000,150000,200000,500000};
struct Page {
  HANDLE mapping=nullptr;
  volatile LONG64* data=nullptr;
  Page() noexcept {
    wchar_t name[80]{};
    swprintf_s(name,L"Local\\CreeIME.Perf.v035.%lu",GetCurrentProcessId());
    constexpr DWORD bytes=(words+Count*stride)*sizeof(LONG64);
    mapping=CreateFileMappingW(INVALID_HANDLE_VALUE,nullptr,PAGE_READWRITE,0,bytes,name);
    if (!mapping || GetLastError()==ERROR_ALREADY_EXISTS) return;
    data=static_cast<volatile LONG64*>(MapViewOfFile(mapping,FILE_MAP_WRITE,0,0,bytes));
    if (data) InterlockedExchange64(data+Revision,native_revision);
  }
  ~Page() {
    if (data) UnmapViewOfFile(const_cast<LONG64*>(data));
    if (mapping) CloseHandle(mapping);
  }
};
inline volatile LONG64* page() noexcept {
  static Page shared;
  return shared.data;
}
inline void peak(volatile LONG64* value,LONG64 n) noexcept {
  auto old=InterlockedCompareExchange64(value,0,0);
  while (old<n) {
    auto prev=InterlockedCompareExchange64(value,n,old);
    if (prev==old) break;
    old=prev;
  }
}
inline void add(Counter id,LONG64 delta=1) noexcept {
  if (auto p=page()) InterlockedExchangeAdd64(p+id,delta);
}
// Separate long elapsed engine calls from CPU time on the calling
// thread. No event records or input classification. Windows accounts CPU
// coarsely, so aggregate it rather than labelling individual calls.
inline LONG64 thread_cpu_us() noexcept {
  FILETIME created{},exit{},kernel{},user{};
  if(!GetThreadTimes(GetCurrentThread(),&created,&exit,&kernel,&user)) return -1;
  auto units=[](FILETIME ft){
    return (static_cast<ULONGLONG>(ft.dwHighDateTime)<<32)|ft.dwLowDateTime;
  };
  return static_cast<LONG64>((units(kernel)+units(user))/10);
}
inline void slow_engine(LONG64 wall,LONG64 start,LONG64 end) noexcept {
  if(wall<=50000) return;
  if(start<0 || end<start){add(SlowEngineUnknown);return;}
  add(SlowEngineWallUs,wall);
  add(SlowEngineCpuUs,end-start);
  add(SlowEngineMeasured);
}
inline void clear_choices() noexcept {
  if (auto p=page()) for (int i=ChoiceFirst;i<=ChoiceLaterPage;++i) InterlockedExchange64(p+i,0);
}
inline void enter(Counter id) noexcept {
  if (auto p=page()) peak(p+id+1,InterlockedIncrement64(p+id));
}
inline void observe(int id,LONG64 us) noexcept {
  auto p=page();
  if (!p || id<=0 || id>=Count || us<0) return;
  p+=words+id*stride;
  unsigned bin=0;
  while (bin<_countof(buckets) && us>buckets[bin]) ++bin;
  InterlockedIncrement64(p+bin);
  peak(p+18,us);
  InterlockedExchangeAdd64(p+19,us);
}
using Clock=std::chrono::steady_clock;
inline void elapsed(Phase id,Clock::time_point start) noexcept {
  observe(id,std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-start).count());
}
// Correlate only within the owning TSF thread and its edit payload.
// A nested call restores the outer mark. No cross-process clock subtraction.
inline thread_local Clock::time_point origin{};
struct Origin {
  Clock::time_point saved=origin;
  explicit Origin(Clock::time_point mark=Clock::now()) { origin=mark; }
  ~Origin(){ origin=saved; }
};
inline void since_key(Phase phase) {
  if (origin!=Clock::time_point{}) elapsed(phase,origin);
}
struct Scope {
  Phase phase;
  Clock::time_point start=Clock::now();
  explicit Scope(Phase id):phase(id){}
  ~Scope(){elapsed(phase,start);}
};
}  // namespace cree_perf
