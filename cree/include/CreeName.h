#pragma once
#include <string_view>

// Menu availability and the service use the same Unicode scalar policy.
// Count supplementary CJK characters once on UTF-16 Windows.
inline bool CreeNameEligible(std::wstring_view value) {
  unsigned count = 0;
  for (size_t i = 0; i < value.size(); ++i) {
    unsigned u = static_cast<unsigned>(value[i]);
    if (u >= 0xd800 && u <= 0xdbff) {
      if (++i == value.size()) return false;
      const unsigned trail = static_cast<unsigned>(value[i]);
      if (trail < 0xdc00 || trail > 0xdfff) return false;
      u = 0x10000 + ((u - 0xd800) << 10) + trail - 0xdc00;
    }
    if (!((u >= 0x3400 && u <= 0x4dbf) || (u >= 0x4e00 && u <= 0x9fff) ||
          (u >= 0x20000 && u <= 0x2fa1f) || (u >= 0x30000 && u <= 0x323af)))
      return false;
    if (++count > 8) return false;
  }
  return count >= 2;
}
