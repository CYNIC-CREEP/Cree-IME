# Architecture — V0.01

```text
Manager (independent process)
  Vue TSX page/components -> UIState / Pinia -> search + preset catalog
  browser runtime -> clipboard API/fallback, theme preferences
  Tauri runtime -> native window + write-only clipboard plugin
                    Rust platform_info (reserved platform modules)
  NO filesystem/shell/deploy/registration or key interception
  ---------------- future integration boundary ----------------
  platform/windows -> Weasel C++ / TSF / candidate UI / server
  platform/macos   -> Squirrel / InputMethodKit
  both -> librime -> Wanxiang Base YAML / Lua / lexicons / model
```

`presets/` is canonical for Cree defaults. `sync-data.mjs` derives `manager/src/data/generated.ts` (presets, ICO base64, rules, phrases) from those original files, not a second editable source. `catalog.ts` contains page metadata, shortcuts and manual-derived Wanxiang tool references; `search.ts` holds pure normalization/filtering and supplementary aliases. `pages/` handles UI; `components/` provides window layout, shared controls and icon components. `stores/ui.ts` shares typed state and navigation; `stores/pinia.ts` implements production Pinia state; `preview.ts` supplies an alternate reactive state only for offline testing. `services/native.ts` contains Tauri calls isolated from browser code. Tailwind is configured alongside the custom CSS design system; preview bundles CSS directly, not a Tailwind production build.

Rust `platform` separates Windows, macOS and unsupported OS fallback. V0.01 returns metadata only; no file access. `platform_info` exists but is not yet invoked in UI. Native capabilities allow only window drag/minimize/maximize/close and clipboard writes. No global hotkeys, filesystem, shell or updater plugins. CSP restricts production frontend sources; generated ICO data URI allowed. Web preview has no IPC, no native window controls. User preferences only are written to localStorage if available.

Future shared API: read snapshot -> plan diff -> validate -> explicit approval -> safe transaction -> platform deployment adapter -> verify -> rollback on failure. Separate data directories, configuration rules, native candidate windows, app identifiers and OS registration by platform. Never require manager for input service operation. Preserve upstream YAML unknown fields, user DB, tabs, Unicode and exact serialization. No write paths in this version.
