#pragma once
#include <cstdint>
// Match the actual tested event, not any subsequent key. Repeat count is
// excluded because hosts may report different counts for test/real callbacks.
struct CreePendingKey {
  std::uintptr_t key=0, context=0;
  std::uint32_t flags=0;
  void remember(std::uintptr_t k,std::uintptr_t c,std::uint32_t l) {
    key=k;context=c;flags=l&0xC1FF0000u;
  }
  bool matches(std::uintptr_t k,std::uintptr_t c,std::uint32_t l) const {
    return key==k&&context==c&&flags==(l&0xC1FF0000u);
  }
};
