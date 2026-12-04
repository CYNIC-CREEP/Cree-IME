# Testing — V0.01

执行环境：Linux sandbox；Node 22.16.0、npm 10.9.2、已有 TypeScript 及 Vue 3.5.13 浏览器运行时、Chromium/Playwright、Python/PyYAML/Pillow。Rust/Cargo 不存在。npm registry DNS EAI_AGAIN，无法安装完整依赖。

| 测试 | 结果 | 实际证据 |
|---|---|---|
| Node 单元测试 | 6/6 通过 | 107 条/9 组、JSON 与追加片段逐行等价、4 分隔符与间隔号、搜索与筛选、17 规则及补丁、版本号 |
| YAML | 3/3 通过 | PyYAML 解析，拒绝重复键；patch 数 2/2/30 |
| ICO | 2/2 通过 | 各 8 种尺寸（16/20/24/32/48/64/128/256）可解码 |
| 离线构建 | 通过 | TypeScript transpileModule 处理 14 模块并生成独立 HTML；仅转译/语法，不是完整类型检查 |
| Vue 浏览器回归 | 通过 | Playwright set_content 实际运行 Vue；13 页面、107/30/71 条与 17 规则、分类、英语/中文/符号/编码、空结果、详情、真实复制后 Ctrl+V 多行精确、主题模拟、深/系统主题、Ctrl+K、侧栏、YAML、内置日期工具、560px 横向无溢出，零 pageerror |
| 完整 Pinia/Vite/TS 类型检查 | 未执行 | npm DNS 不通，未安装依赖；不能宣称 build 成功 |
| Rust/Cargo/Tauri | 未执行 | 工具链缺失，原生窗口、剪贴板、配置 schema、打包未测试 |
| Windows/macOS IME T01–T16 | 未执行 | 未注册、未接入原生源码、未访问生产 Rime |
| 浏览器 file URL 与持久化 | 未验证 | 环境策略阻止 file/http 导航；set_content 不代表双击/同源 localStorage 已测 |

## 可重复执行

根目录：`node --experimental-strip-types --test tests/baseline.test.mjs`（Node >=22）。可选 Python 资产检查：安装 PyYAML/Pillow 后 `python tests/check_assets.py`。浏览器回归：准备 Playwright 与 Chromium，设置环境变量 `CHROMIUM_PATH` 为可执行路径，运行 `python tests/browser_smoke.py`。可选 `CREE_SCREENSHOTS` 指向输出目录。回归脚本实际使用内嵌 HTML，不需要 npm 网络。完整源码构建见 README。

## Windows 人工验收顺序

1. 解压并打开 `preview/Cree IME Preview.html`，测试导航、查询、主题/侧栏重启记忆、复制到记事本（特别是 ltblockb）、小窗口布局。
2. Node 依赖安装成功后，`npm run typecheck`、`npm run build`、`npm run dev`，验证同样功能，保存日志与 lockfile。
3. 验证 Rust/Tauri 环境后执行 `npm run tauri -- dev`，测试原生标题栏拖动、最小化/最大化/关闭、剪贴板、多 DPI/主题及正常小狼毫输入；关闭管理器不影响正常使用。
4. 原生输入法未来接入后，在独立测试环境逐项执行历史 T01–T16。不要以本版浏览器复制通过替代输入法上屏验收。
