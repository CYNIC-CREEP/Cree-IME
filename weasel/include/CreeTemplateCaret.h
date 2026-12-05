#pragma once
#include <string>
// Only exact empty formula templates request movement. Ordinary text is untouched.
inline long CreeTemplateCaretBack(const std::wstring& text) {
  if (text == L"$$" || text == L"$$$$") return text == L"$$" ? 1 : 2;
  if (text == L"\\(\\)" || text == L"\\[\\]") return 2;
  if (text == L"$$\n\n$$" || text == L"\\[\n\n\\]") return 3;
  if (text == L"$$\r\n\r\n$$" || text == L"\\[\r\n\r\n\\]") return 4;
  if (text == L"\\frac{}{}") return 3;
  if (text == L"\\sqrt{}" || text == L"\\text{}" || text == L"\\boxed{}") return 1;
  return 0;
}
