#include <CreePipeReply.h>
#include <cassert>
#include <iostream>
int main() {
  std::vector<char> out, data(65536, 'x');
  std::uint32_t h=0;
  CreeBuildPipeReply(out, 7, nullptr, 0, false);
  assert(out.size()==4);
  std::memcpy(&h,out.data(),4);
  assert(h==7);
  CreeBuildPipeReply(out, 99, data.data(), data.size(), true);
  assert(out.size()==65536);
  std::memcpy(&h,out.data(),4);
  assert(h==99);
  assert(out[4]=='x' && out.back()=='x');
  data[4]='y';
  assert(out[4]=='x');
  CreeBuildPipeReply(out, 2, nullptr, 0, false);
  assert(out.size()==4);
  bool rejected=false;
  try { CreeBuildPipeReply(out, 1, nullptr, 2, true); }
  catch(const std::invalid_argument&) { rejected=true; }
  assert(rejected);
  std::cout<<"PASS: 8 pipe reply snapshot assertions\n";
}
