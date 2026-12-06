# V0.20 Beta — 输入稳定性与数据保护

基线 V0.19 424f51ec66ca0293e263c52897c54671319ecbb4。用户反馈：重新部署后 mor 仍居首；外接显示器候选窗大小变化；精简设置、删除小狼毫旧学习管理弹窗；LTS 模型不得被升级删除。手动调频本轮不新增。

## 依据与边界
- Microsoft High DPI guidance: https://learn.microsoft.com/windows/win32/hidpi/high-dpi-desktop-application-development-on-windows ; https://learn.microsoft.com/windows/win32/hidpi/wm-dpichanged ; https://learn.microsoft.com/windows/win32/api/shellscalingapi/nf-shellscalingapi-getdpiformonitor
- Weasel upstream: https://github.com/rime/weasel ; source and issue #1940 document redraw/position resource issues, not proof of same root cause.
- Wanxiang original schema and super_sequence/context_reorder/super_english from pinned Base 18.2.1: explicit ordering filter follows Cree ranking; contextual_suggestions is model prediction, context_reorder is independent learned context feature. https://github.com/amzxyz/rime-wanxiang
- librime-lua candidate types and ShadowCandidate: https://github.com/hchunhui/librime-lua/blob/master/src/types.cc
- NSIS MUI2 control handles and show callbacks: https://nsis.sourceforge.io/Docs/Modern%20UI%202/Readme.html ; native MUI2 labels, no custom backgrounds.

## Policy
Cree's versioned Chinese rank module runs before upstream explicit manual sequence. Rare auto-learned raw Latin may be display-demoted behind a complete Han candidate in Chinese mode; stored weights, learned words, real frequent English, explicit custom phrases and manual sorting records are not deleted or edited. User custom schema can still override shared filters. Fixed sample diagnostics opt-in via custom patch "cree_rank/diagnostic": true; only candidate type and Boolean flags, capped per component, no general keystroke/text logging. The user's exact cause remains unverified until actual profile is inspected. Do not claim clean IPC reproduces real user profile.

DPI anchor remains independent of clamped popup placement, font/position use same anchor monitor, failed DPI lookup retains current scale, prevent reentrant layout. Actual 100/125/150/175/200% and mixed-monitor display, edge border and flicker still require desktop validation.

Normal installer does not bundle or replace LTS, user dir retained. Real V0.19 model download/pause/resume/hash/enable before upgrade; compare model, receipt, config and separate representative partial fixture before/after. Partial fixture is not proof of resuming a transfer across upgrade. Model-on/off performance already gated by install test; no model binary in repository/artifacts. Existing user dictionary and learned data preserved, not direct DB rewrites.

Removed settings routes to native dictionary/sync dialogs; underlying Rime DB and upstream tools remain. UI label '模型上下文预测' accurately reflects existing translator/contextual_suggestions configuration; no change to independent context_reorder switch. Home four cards, system settings About, automatic status on mount/toggle, no manual refresh or explanatory footer. Controls and installation page layout require Windows UI screenshots.

## Release plan
SmartScreen accepted during Beta; final Beta to stable transition must obtain credible trusted signing if eligible, verify certificate identity/timestamp and binary hashes, assess actual SmartScreen reputation, do not disable OS protections. No certificate purchased or repo visibility changed. Retain existing optional signing CI.

## Validation
Preserve all existing install, upgrade, coexistence, UI screenshot, model and performance gates. Static/fixture tests cannot prove Windows DPI or real desktop latency. New manual user frequency editing deliberately deferred.

### Fixed ranking probe
Optional explicit read-only report: `CreeIMESettings.exe --diagnose-ranking <new-output-file>`; compiled filter list, revision, shared/local Lua hashes, presence of full user schema override. Does not modify user configuration or log typed text. The optional `cree_rank/diagnostic` fixed-sample log records leading type and manual sequence active state; not enabled by default. Actual old profile training chooses Latin mor eight times through IPC; upgrade tests new profile top1 with official model loaded. This tests actual selection, not proof of a specific learning DB record or the user's exact profile.

### CI 47591724212 failure and repair
The 11-test integration suite correctly rejected an in-place edit of staged upstream super_sequence.lua (10 pass, 1 fail). Preserve the unchanged upstream file byte-for-byte; generate `lua/cree/sequence_v020.lua` from it with only the opt-in probe inserted. Switch both P and F together, at their original positions, keeping the same DB configuration and no manual-frequency feature additions. Existing user full-schema overrides may still select the old module; a custom Lua replacement of upstream super_sequence is not automatically imported into the versioned module. The original module remains available. Keep the original all-asset SHA256 test unchanged, check reversible overlay bytes and both hooks, add five targeted tests and repeat full integration in Ubuntu preflight and Windows. Local tests used the archived upstream Lua and schema with matching Git blob hashes; full current repository stage and Windows runtime require CI.
