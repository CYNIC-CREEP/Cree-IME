#pragma once
#include "Deserializer.h"

class ContextUpdater : public cree::Deserializer {
 public:
  ContextUpdater(cree::ResponseParser* pTarget);
  virtual ~ContextUpdater();
  virtual void Store(cree::Deserializer::KeyType const& key,
                     std::wstring const& value);

  void _StoreText(cree::Text& target,
                  Deserializer::KeyType k,
                  std::wstring const& value);
  void _StoreCand(Deserializer::KeyType k, std::wstring const& value);

  static cree::Deserializer::Ptr Create(cree::ResponseParser* pTarget);
};

class StatusUpdater : public cree::Deserializer {
 public:
  StatusUpdater(cree::ResponseParser* pTarget);
  virtual ~StatusUpdater();
  virtual void Store(cree::Deserializer::KeyType const& key,
                     std::wstring const& value);

  static cree::Deserializer::Ptr Create(cree::ResponseParser* pTarget);
};
