# Known issues — V0.01

| ID | 状态 | 内容 / 下一步 |
|---|---|---|
| IME-01 | 未解决 | Typora 实时编辑多行公式候选上屏异常；按历史对照在记事本和 Typora 源码模式正常。inline_preedit=false 与 super_tips=false 失败；预设未包含这两个临时补丁。先复现、记录 TSF/Lua/编辑器提交事件，定位根因。 |
| IME-02 | 未解决 | 固定品牌 Logo 为原版小狼毫，需修改原生资源/注册并验收。管理器图标不是系统 IME 品牌修复。 |
| IME-03 | 未解决 | 离开输入焦点可能恢复原版 A 图标，需独立调查状态资源/TSF。 |
| IME-04 | 未验证 | ltblockb 历史序列化、四种分隔符实际候选、107 条实机排名和上屏、6 候选/声调、17 规则、模型加载、深浅自动切换、所有万象指令、间隔号本机是否写入。 |
| IME-05 | 未实现 | 插入公式自动定位光标、源码修改、原生发行安装器、macOS 输入法。 |
| MGR-01 | 待验证 | npm registry DNS 失败且无 Rust，正式 Pinia/Vite/Tauri 构建、Windows 窗口控件和原生剪贴板未验证；lockfiles 缺失。 |
| MGR-02 | 待验证 | Chromium 环境 file/http 导航被管理策略阻止，使用 set_content 验证实际 Vue 运行时；独立双击、本地 origin 的持久化与 Windows WebView2 需实测。 |
| MGR-03 | 未实现 | 生产目录只读检测、CRUD、备份/恢复、实时统计、升级、部署等。当前仅内置预设查询和主题模拟。 |
| LIC-01 | 待审查 | Cree 新代码许可未选定，未核验上游/模型/图标全部分发权利。 |
| MGR-04 | 本轮已修复 | 浏览器 modal 复制 fallback 空剪贴板；修复后通过真实 Ctrl+V 多行断言。 |

历史详细复现与 T01–T16 回归清单见 `history/03_已知问题与验收测试.md`。不得把 UI 复制成功视为 Typora 上屏修复。
