#pragma once

namespace cree {
class Deserializr;
}

class Styler : public cree::Deserializer {
 public:
  Styler(cree::ResponseParser* pTarget);
  virtual ~Styler();
  // store data
  virtual void Store(cree::Deserializer::KeyType const& key,
                     std::wstring const& value);
  // factory method
  static cree::Deserializer::Ptr Create(cree::ResponseParser* pTarget);
};
