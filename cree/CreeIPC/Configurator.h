#pragma once
#include "Deserializer.h"

class Configurator : public cree::Deserializer {
 public:
  Configurator(cree::ResponseParser* pTarget);
  virtual ~Configurator();
  // store data
  virtual void Store(cree::Deserializer::KeyType const& key,
                     std::wstring const& value);
  // factory method
  static cree::Deserializer::Ptr Create(cree::ResponseParser* pTarget);
};
