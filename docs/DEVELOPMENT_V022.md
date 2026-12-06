# Cree IME V0.22 Beta

Baseline: V0.21 8d45f60, successful run 47621052349.

- P0: literal temporary Shift commit, preserve original mode, keep idle temporary mode. Add real IPC cases for completion on/off and reverse pending commit.
- P0: obtain current TSF caret before publishing frame; invalidate stale position when layout unavailable; hide on monitor transition; D2D 96 DPI in pixel-space; optional geometry-only debug trace CREE_IME_DPI_TRACE=1. Physical mixed-DPI frame recording remains mandatory.
- P1: exact punctuation names via independent scoped Lua filter before manual sequence; Chinese and ASCII alternatives, no dependency on emoji switches, preserve native dictionary files.
- P1: square ICO and independent wizard logo, aspect-preserving header, silent path check via nsExec with existing report and x64 PowerShell.
- P1: separate default-input/autostart states and cache, native HKCU autostart read/write, bounded Windows PowerShell default-input request, explicit retry. Retain verified Windows default override API rather than switching to unvalidated TSF API.
- CI: maintain V0.20 legacy training and V0.21 baseline upgrade, all prior safety gates, add punctuation and literal-commit regression. Review and actual preflight required before native build; physical dual-monitor/desktop confirmation not implied by CI.

Final review: use independent monitor probes on cache miss (not old candidate HWND); cached settings remain interactive during background reads and reject stale responses by generation. Interactive installer checks the actual square logo control and loaded image in addition to screenshot capture. Full physical mixed-DPI and console visual acceptance remains outstanding.

Installer screenshot tests also measure the actual visible blue header logo's pixel bounding box (within a small raster tolerance), not merely the source bitmap dimensions. Navigation test follows the moved default-input invocation through its shared state module.
