#pragma once
#include "Deserializer.h"

class Committer : public cree::Deserializer {
 public:
  Committer(cree::ResponseParser* pTarget);
  virtual ~Committer();
  // store data
  virtual void Store(cree::Deserializer::KeyType const& key,
                     std::wstring const& value);
  // factory method
  static cree::Deserializer::Ptr Create(cree::ResponseParser* pTarget);
};
