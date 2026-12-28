#ifdef _WIN32
#include <windows.h>
#endif
#include <CreeCandidateRules.h>
#include <CreeName.h>
#include <cassert>
#include <iostream>
int main(){
  using namespace cree_rules;
  assert(CreeNameEligible(L"张伟") && CreeNameEligible(L"欧阳雪") && CreeNameEligible(L"\U00020000张"));
  assert(!CreeNameEligible(L"张") && !CreeNameEligible(L"张三拼音abc") && !CreeNameEligible(L"张三🙂"));
  assert(!CreeNameEligible(L"一二三四五六七八九"));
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
