# Cree IME V0.01

面向程序员和数学学习者的 Rime 衍生输入法发行版工程。本版交付独立管理器基础、真实默认预设及查询功能；**不是可注册的 Cree 输入法，也不是新的小狼毫安装器**。不访问或修改现有 Rime，不需要重新安装小狼毫。

## 立即体验（推荐第一步）

解压后双击 `preview/Cree IME Preview.html`，用 Edge/Chrome 打开。此文件内嵌 Vue 3.5.13、实际组件、CSS 和默认数据，无需联网、Node 或 Python。文件打开被企业浏览器策略限制时可使用 Vite 模式。浏览器剪贴板权限不足时可手动复制；仅主题和侧栏状态尝试写入浏览器 localStorage（禁止时自动降级）。离线模式使用 Vue reactive 代替 Pinia，不提供原生窗口控件或 IPC。

## Vue 开发模式（具备 Node.js >=22 时）

在已解压的项目根目录打开 PowerShell：

```powershell
cd manager
npm install
npm run dev
```

打开 http://127.0.0.1:1420 。首次依赖安装需联网。`npm run typecheck`、`npm run build`、`npm test` 分别执行 TypeScript 类型检查、生产前端构建、数据及搜索测试。`npm run preview:offline` 在已有依赖时重建离线 HTML（修改预设后先运行 `node ../scripts/sync-data.mjs`）。Vite 模式使用 Pinia。首版 npm/Cargo lock 文件因网络及工具链缺失未生成，首次 Windows 成功构建后提交锁文件；在此之前不是字节级可重复构建。

## Tauri Windows 桌面开发（待 Windows 验证）

需要 Node.js、Rust stable MSVC、Microsoft C++ Build Tools（Desktop development with C++，包含 Windows SDK）、WebView2 Runtime。参见 https://v2.tauri.app/start/prerequisites/ 。不必为了试验离线预览安装这些工具。

依赖和环境逐步核对后，在 `manager/` 运行 `npm run tauri -- dev`；构建 `npm run tauri -- build`。产物通常在 `manager/src-tauri/target/release/bundle/`，实际路径以 Cargo 输出为准。此时仅管理器，不注册/部署 IME。所有原生窗口及剪贴板插件、Rust 平台接口和打包产物需要本机验证；本版不提供 EXE。

macOS 后续验证，需相应 Xcode 工具链。当前只提供架构预留，不声称支持 macOS 原生输入法。

## 项目目录

- `manager/`：Vue 3、TypeScript（TSX 组件）、Pinia、Vite、CSS/Tailwind、Tauri 2、Rust。
- `presets/`：原始 3 YAML、107 条 JSON、对应追加片段及原始 ICO；保留原文件不变。
- `upstream/`：Weasel、Squirrel、librime、万象源码接入位置（未克隆）。
- `platform/`：Windows/macOS 原生集成边界。
- `preview/`：可离线使用的单文件 Vue 预览及 MIT 运行时。
- `scripts/`、`tests/`：数据生成、离线构建和回归测试。
- `docs/`：架构、路线、测试、交接与历史文档；历史需求冲突时以 V0.01 最新要求为准。

## 版本、许可与安全

产品 V0.01 对应工具 0.0.1；按整数发布序号递增，V0.10 对应 0.0.10，V1.00 对应 1.0.0。原始预设是历史重建，并非真实本机目录导出。没有真实用户词库、语法模型、原生上游代码或密钥。未选择 Cree 新代码许可证；正式公开发行前需选择兼容许可证并核对上游、词库、模型及资源授权。Vue 运行时 MIT 许可随包保留。请勿把当前工程当作已通过开源合规审查的输入法发行版。

完整测试状态参见 `docs/TESTING.md`，未解决问题见 `docs/KNOWN_ISSUES.md`。
