#pragma once
#include <windows.h>
#include <cstring>

// Only used during in-place setup. A PE timestamp, version or size match is
// insufficient to decide that the installed image is the intended payload.
enum class CreeDllComparison { error, different, identical };

inline CreeDllComparison CreeCompareDllFiles(const wchar_t* source,
                                              const wchar_t* target) {
  struct Image {
    HANDLE file = INVALID_HANDLE_VALUE;
    LARGE_INTEGER size = {};

    ~Image() {
      if (file != INVALID_HANDLE_VALUE) CloseHandle(file);
    }

    bool open(const wchar_t* path) {
      // Keep both images stable for the duration of this comparison.
      file = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ, nullptr,
                         OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT |
                         FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
      BY_HANDLE_FILE_INFORMATION info = {};
      return file != INVALID_HANDLE_VALUE && GetFileType(file) == FILE_TYPE_DISK &&
             GetFileInformationByHandle(file, &info) &&
             !(info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY |
                                        FILE_ATTRIBUTE_REPARSE_POINT)) &&
             GetFileSizeEx(file, &size) && size.QuadPart >= 0;
    }
  } a, b;
  if (!a.open(source) || a.size.QuadPart == 0 || !b.open(target))
    return CreeDllComparison::error;
  if (a.size.QuadPart != b.size.QuadPart) return CreeDllComparison::different;

  constexpr DWORD chunk = 16 * 1024;
  BYTE left[chunk], right[chunk];
  for (LONGLONG remaining = a.size.QuadPart; remaining > 0;) {
    const DWORD bytes = remaining < chunk ? static_cast<DWORD>(remaining) : chunk;
    DWORD n = 0, m = 0;
    if (!ReadFile(a.file, left, bytes, &n, nullptr) || n != bytes ||
        !ReadFile(b.file, right, bytes, &m, nullptr) || m != bytes)
      return CreeDllComparison::error;
    if (std::memcmp(left, right, bytes) != 0) return CreeDllComparison::different;
    remaining -= bytes;
  }
  return CreeDllComparison::identical;
}
