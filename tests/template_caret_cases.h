#pragma once
#include <CreeTemplateCaret.h>
#include <stdexcept>
inline void CreeTemplateCaretTests() {
  auto require=[](bool ok,const char* label){if(!ok)throw std::runtime_error(label);};
  require(CreeTemplateCaretBack(L"$$")==1,"Inline math caret");
  require(CreeTemplateCaretBack(L"$$$$")==2,"Double dollar inline caret");
  require(CreeTemplateCaretBack(L"$$\n\n$$")==3,"Block math caret");
  require(CreeTemplateCaretBack(L"$$\r\n\r\n$$")==4,"CRLF dollar math caret");
  require(CreeTemplateCaretBack(L"\\(\\)")==2,"Bracket math caret");
  require(CreeTemplateCaretBack(L"\\[\\]")==2,"Square bracket inline caret");
  require(CreeTemplateCaretBack(L"\\[\n\n\\]")==3,"Square bracket block caret");
  require(CreeTemplateCaretBack(L"\\[\r\n\r\n\\]")==4,"CRLF math caret");
  require(CreeTemplateCaretBack(L"\\frac{}{}")==3,"Empty fraction caret");
  require(CreeTemplateCaretBack(L"\\sqrt{}")==1,"Empty square root caret");
  require(CreeTemplateCaretBack(L"\\text{}")==1,"Empty text caret");
  require(CreeTemplateCaretBack(L"\\boxed{}")==1,"Empty boxed caret");
  require(CreeTemplateCaretBack(L"普通文本")==0,"Normal commit unchanged");
  require(CreeTemplateCaretBack(L"$")==0,"Single dollar unchanged");
  require(CreeTemplateCaretBack(L"$\n\n$")==0,"Single dollar block unchanged");
  require(CreeTemplateCaretBack(L"$x$")==0,"Nonempty formula unchanged");
  require(CreeTemplateCaretBack(L"\\frac{a}{b}")==0,"Nonempty fraction unchanged");
  require(CreeTemplateCaretBack(L"")==0,"Empty input unchanged");
}
