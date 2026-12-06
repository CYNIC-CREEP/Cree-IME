# Cree IME V0.23 Beta

Baseline: V0.22 5ed427d / run 47632498868, all 11 jobs passed.

- Remove both prior system integration switches and public default-input setting; retain legacy default override restoration on uninstall. Add independent startup-only UI using existing per-user registry preference and `/autostart`; no deploy or foreground window. Preserve preference on upgrade. Test real disabled and enabled startup in disposable Windows runners.
- Remove duplicate native deployment popup class and deploy candidate messages. Hide and invalidate before/after maintenance. Empty/non-drawn frames never published, 32-bit zero-initialized DIB, each HWND owns auto-hide timer; no stale global timer pointer. Hide and preposition candidate HWND on target monitor before publishing pixels. Physical mixed-monitor recording remains necessary; no claim of confirmed fix.
- Wizard logo uses high-resolution white-matted bitmap on white MUI2 pages, keep square size and app ICO, no alpha corner artifact. Header retains passed V0.22 fit/padding.
- Generate exact initials map from verified multi-syllable readings in pinned dictionaries, avoid complete pinyin codes, cap promotions at three with bounded lookahead (48); existing candidates only. Preserve leading learned and explicit custom candidates and downstream manual sequence. Real IPC quality minimum 6/8 top3; no absolute guarantee for every abbreviation.
- Preserve all prior CI gates; add V0.22 upgrade and actual startup tests. Versioned v020 and punctuation_v022 identifiers deliberately retained.

Review: extend abbreviation preferences with actual pinned jichu corpus entries of weight >=30000, validated syllables and 2–5 Han characters. Exclude exact full-pinyin keys; curated entries precede frequency-derived entries, up to eight stored. Early NSIS UI probe now executes the same wizard logo load/free functions and checks actual screenshot corner pixels (white), visible blue artwork and square geometry as well as header. Corrected V0.22→V0.23 title regex during final review.

Final checks add a real disabled/enabled login startup probe, absence of the removed native desktop deployment window after actual config changes, and abbreviation quality after model-enabled redeploy. Timer cleanup avoids Win32 calls on ordinary keypresses if no timeout is active.
