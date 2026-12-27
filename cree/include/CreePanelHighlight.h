#pragma once
#include <cstdint>

// Pixel coordinates are already scaled by the host's monitor. Only inset
// the paint rectangle; caret anchors, text layout and hit testing stay fixed.
struct CreePanelInsets { int x, y; };
constexpr CreePanelInsets CreePanelHighlightInsets(bool separate, int inset,
                                                   int padX, int padY) {
  if (!separate || inset <= 0) return {0, 0};
  return {inset < padX ? inset : padX, inset < padY ? inset : padY};
}

// GDI uses ABGR. On a light custom fill the configured highlight text can
// be almost invisible. Only use the normal foreground if distinctly clearer.
constexpr int CreePanelLuma(std::uint32_t color) {
  return (54 * (color & 255) + 183 * ((color >> 8) & 255)
          + 19 * ((color >> 16) & 255)) >> 8;
}
constexpr int CreePanelDistance(int x, int y) { return x > y ? x - y : y - x; }
constexpr std::uint32_t CreePanelInk(std::uint32_t ink, std::uint32_t fill,
                                     std::uint32_t normal) {
  if ((ink >> 24) != 255 || (fill >> 24) != 255 || (normal >> 24) != 255)
    return ink;
  int bg = CreePanelLuma(fill);
  return CreePanelDistance(CreePanelLuma(ink), bg) < 64 &&
         CreePanelDistance(CreePanelLuma(normal), bg) >= 96 ? normal : ink;
}
