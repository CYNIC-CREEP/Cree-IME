#ifdef _WIN32
#include <windows.h>
#endif
#include <CreeCandidateRules.h>
#include <cassert>
#include <iostream>
int main(){
  using namespace cree_rules;
  Table t;
  assert(decode("tijiao\t提价哦\thide\nnihao\t你好\ttop\n",t));
  assert(t.size()==2);
  Table copy;
  assert(decode(encode(t),copy) && copy==t);
  for(auto data:{"z\tw\ttop","A\tx\tup\n","z\t\tup\n","z\tx\tbad\n",
       "bad\n","z\tx\tup\nz\tx\tdown\n","x\tbad\tvalue\thide\n"})
    assert(!decode(data,t) && t==copy);
  assert(!valid("abc","   ","hide") && !valid(std::string(65,'a'),"x","top"));
  assert(valid("tijiao","提交","reset"));
  std::cout<<"PASS: candidate rule wire format and conflict validation\n";
}
