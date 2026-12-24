#pragma once
#include "Deserializer.h"

class ActionLoader : public cree::Deserializer {
 public:
  ActionLoader(cree::ResponseParser* pTarget);
  virtual ~ActionLoader();
  // store data
  virtual void Store(cree::Deserializer::KeyType const& key,
                     std::wstring const& value);
  // factory method
  static cree::Deserializer::Ptr Create(cree::ResponseParser* pTarget);
};
