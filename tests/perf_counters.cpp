#include <CreePerfCounters.h>
#include <cassert>
#include <cstdio>
#include <thread>
#include <vector>
#include <string>
int main(int argc,char** argv){
  using namespace cree_perf;
  auto p=page();
  assert(p && p[Revision]==42 && Count==32);
  if (argc==2 && std::string(argv[1])=="--fixture") {
    for (int k=0;k<100;++k) {
      observe(Key,50000);
      observe(Key,200001);
      std::this_thread::sleep_for(std::chrono::milliseconds(100));
    }
    return 0;
  }
  assert(p[Pending]==0);
  assert(thread_cpu_us()>=0);
  slow_engine(50000,0,1);slow_engine(50001,100,1000);slow_engine(70000,-1,500);
  assert(p[SlowEngineMeasured]==1 && p[SlowEngineWallUs]==50001);
  assert(p[SlowEngineCpuUs]==900 && p[SlowEngineUnknown]==1);
  auto offset=words+Key*stride;
  std::vector<std::thread> group;
  const auto start=Clock::now();
  for (int i=0;i<4;++i) group.emplace_back([]{
    for(int k=0;k<25000;++k){
      enter(Pending);
      observe(Key,k%2 ? 50000 : 50001);
      add(Pending,-1);
    }
  });
  for (auto& t:group) t.join();
  assert(p[Pending]==0 && p[PendingPeak]>=1 && p[PendingPeak]<=4);
  assert(p[offset+11]==50000 && p[offset+12]==50000);
  assert(p[offset+18]==50001 && p[offset+19]==5000050000LL);
  std::printf("100000 concurrent observations plus enter/leave: %lld us\n",
    std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-start).count());
  const auto mark=Clock::now();
  for(int i=0;i<1000000;++i){Scope phase(LockWait);}
  std::printf("1000000 scoped timers: %lld us\n",
    std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-mark).count());
}
