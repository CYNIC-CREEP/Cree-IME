#pragma once

// Only transient menu geometry. No code, candidate, document or key history.
// Bins match the service statistics page. Zero means no comparable selection.
struct CreeChoice {
  enum Bin { None, First, Second, Third, Rest, LaterPage };
  int count = 0, highlight = -1;
  bool later = false, numeric = false;
  Bin pending = None;

  void menu(int page, int size, int current, const char* keys) {
    *this = {};
    if (page < 0 || size <= 0) return;
    count = size;
    later = page > 0;
    highlight = current;
    numeric = true;
    if (keys && *keys) {
      for (int i = 0; i < size && i < 9; ++i) {
        if (keys[i] != '1' + i) { numeric = false; break; }
      }
    }
  }
  Bin rank(int i) const {
    if (i < 0 || i >= count) return None;
    if (later) return LaterPage;
    return i < 3 ? static_cast<Bin>(First + i) : Rest;
  }
  void key(int symbol, bool plain) {
    pending = None;
    if (!plain) return;
    if (symbol == ' ') pending = rank(highlight);
    else if (numeric && symbol >= '1' && symbol <= '9') pending = rank(symbol - '1');
  }
  Bin finish(bool committed) {
    const Bin result = committed ? pending : None;
    *this = {};
    return result;
  }
};

// VK_OEM_PERIOD and VK_OEM_1. Let Windows open its own emoji/symbol panel.
// No global hotkey, clipboard access or synthesized input.
inline bool CreeSystemPanel(unsigned vk, bool leftWin, bool rightWin) {
  return (leftWin || rightWin) && (vk == 0xbe || vk == 0xba);
}
