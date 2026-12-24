#include "stdafx.h"
#include "Deserializer.h"
#include "Styler.h"

using namespace cree;

Styler::Styler(cree::ResponseParser* pTarget) : Deserializer(pTarget) {}

Styler::~Styler() {}

void Styler::Store(cree::Deserializer::KeyType const& key,
                   std::wstring const& value) {
  if (!m_pTarget->p_style)
    return;

  UIStyle& sty = *m_pTarget->p_style;
  std::wstringstream ss(value);
  boost::archive::text_wiarchive ia(ss);

  TryDeserialize(ia, sty);
}

cree::Deserializer::Ptr Styler::Create(cree::ResponseParser* pTarget) {
  return Deserializer::Ptr(new Styler(pTarget));
}
