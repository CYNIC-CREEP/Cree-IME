#include <CreeChoice.h>
#include <cassert>
#include <initializer_list>

int main() {
  CreeChoice sample;
  sample.key(' ', true);
  assert(sample.finish(true) == CreeChoice::None);
  sample.menu(0, 6, 0, nullptr);
  sample.key(' ', true);
  assert(sample.finish(true) == CreeChoice::First);
  assert(sample.finish(true) == CreeChoice::None);
  sample.menu(0, 6, 0, "123456");
  sample.key('2', true);
  assert(sample.finish(true) == CreeChoice::Second);
  sample.menu(0, 6, 0, "abcdef");
  sample.key('2', true);
  assert(sample.finish(true) == CreeChoice::None);
  sample.menu(0, 6, 2, nullptr);
  sample.key(' ', true);
  assert(sample.finish(true) == CreeChoice::Third);
  sample.menu(1, 3, 0, nullptr);
  sample.pending = sample.rank(1);
  assert(sample.finish(true) == CreeChoice::LaterPage);
  for (int k : {0, 13, 27, 32, 49, 52, 57}) {
    sample.menu(0, 6, 0, nullptr);
    sample.key(k, true);
    assert(sample.finish(false) == CreeChoice::None);
    sample.menu(0, 6, 0, nullptr);
    sample.key(k, false);
    assert(sample.finish(true) == CreeChoice::None);
  }
  sample.menu(0, 4, 3, nullptr);
  assert(sample.rank(3) == CreeChoice::Rest);
  assert(sample.rank(4) == CreeChoice::None);
  assert(CreeSystemPanel(0xbe, true, false));
  assert(CreeSystemPanel(0xbe, false, true));
  assert(CreeSystemPanel(0xba, false, true));
  assert(!CreeSystemPanel(0xbe, false, false));
  assert(!CreeSystemPanel('A', true, false));
}
