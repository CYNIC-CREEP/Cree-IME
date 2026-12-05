#pragma once
#include <cstdint>
#include <cstring>
#include <stdexcept>
#include <vector>
inline void CreeBuildPipeReply(std::vector<char>& reply, std::uint32_t header,
                              const char* data, std::size_t capacity, bool body) {
  if (body && (!data || capacity < sizeof(header)))
    throw std::invalid_argument("invalid pipe reply buffer");
  reply.resize(body ? capacity : sizeof(header));
  if (body) std::memcpy(reply.data(), data, capacity);
  std::memcpy(reply.data(), &header, sizeof(header));
}
