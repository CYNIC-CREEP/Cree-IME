#pragma once
#include <gdiplus.h>
#pragma comment(lib, "gdiplus.lib")

namespace cree {
void DoGaussianBlur(Gdiplus::Bitmap* img, float radiusX, float radiusY);
}
