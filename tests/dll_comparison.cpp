// Windows-only. Exercise setup's exact image comparison in a private fixture.
#include "CreeDllComparison.h"
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <string>

namespace fs = std::filesystem;

static bool write(const fs::path& path, const std::string& bytes) {
  std::ofstream out(path, std::ios::binary | std::ios::trunc);
  out.write(bytes.data(), bytes.size());
  out.close();
  return out.good();
}

static bool check(const fs::path& source, const fs::path& target) {
  using Result = CreeDllComparison;
  auto compare = [&]() { return CreeCompareDllFiles(source.c_str(), target.c_str()); };
  if (compare() != Result::error) return false;
  std::string payload(32769, '\0');
  payload[0] = 'M';
  payload[1] = 'Z';
  payload.back() = 'x';
  if (!write(source, payload) || compare() != Result::error) return false;
  if (!write(target, payload) || compare() != Result::identical) return false;
  if (CreeCompareDllFiles(source.c_str(), target.parent_path().c_str()) !=
      Result::error) return false;
  for (size_t index : {0u, 16383u, 16384u, 32768u}) {
    auto changed = payload;
    changed[index] ^= 1;
    if (!write(target, changed) || compare() != Result::different) return false;
  }
  if (!write(target, "") || compare() != Result::different) return false;
  if (!write(source, "") || compare() != Result::error) return false;
  payload.pop_back();
  if (!write(source, payload) || !write(target, payload)) return false;
  HANDLE held = CreateFileW(target.c_str(), GENERIC_READ, 0, nullptr,
                            OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (held == INVALID_HANDLE_VALUE) return false;
  const auto locked = compare();
  CloseHandle(held);
  return locked == Result::error && compare() == Result::identical;
}

int main() {
  const auto dir = fs::temp_directory_path() /
      (L"Cree 对照 " + std::to_wstring(GetCurrentProcessId()) + L"-" +
       std::to_wstring(GetTickCount64()));
  if (!fs::create_directory(dir)) return 1;
  const auto source = dir / L"source.dll", target = dir / L"target.dll";
  const bool ok = check(source, target);
  fs::remove(source);
  fs::remove(target);
  fs::remove(dir);
  if (!ok) return 1;
  std::puts("PASS: exact DLL equality, changed bytes, truncation and read failures");
}
