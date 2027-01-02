## V0.44.4 补丁版

本人运行 Cree-IME-V0.44.4-Setup.exe 覆盖升级，无需卸载。[本版说明](V0444.md)。下方保留历史安装资料。

## V0.44.3 补丁版

使用 Cree-IME-V0.44.3-Setup.exe 在原安装上更新。[安装说明](V0443.md)。以下保留旧版资料。

## V0.44.2 补丁版

新补丁请看 [V0.44.2](V0442.md)。下方保留旧版安装说明。

## V0.44.1

当前正式版安装和更新见 [V0.44.1](V0441Stable.md)。下方保留各测试版本的历史说明。

## V0.44.1 Beta 2

点击「立即更新」，运行 Cree-IME-V0.44.1-Beta.2-Setup.exe 的升级流程。[安装和草稿恢复](V0441B2.md)

## V0.44.1 Beta 1

先保存编辑内容并等待下载部署完成，再运行 Cree-IME-V0.44.1-Beta.1-Setup.exe。参阅 [本次安装说明](V0441.md)。下方为历史记录。

## V0.44.0

本页下方保留 Beta 历史安装记录。当前安装请参阅 [V0.44.0](V0440.md)。

## V0.44 Beta

运行 Cree-IME-V0.44-Setup.exe，先保存编辑内容。已保存的姓名无需重新导入。使用首字母或 /rm 加首字母查找，详见 [V0.44](V044.md)。

## V0.43 Beta

使用 Cree-IME-V0.43-Setup.exe。先保存旧版正在编辑的内容，确认更新后等待设置和服务自动退出。新装请阅读使用许可，核对位置并勾选同意。详情见 [V0.43](V043.md)。

## V0.42 Beta

运行 Cree-IME-V0.42-Setup.exe。请先保存正在编辑的内容，升级后重新打开原应用。使用手册在「关于」。私人姓名可以单独导出，保存后点应用。

## V0.41 Beta

使用 Cree-IME-V0.41-Setup.exe 更新，先保存编辑内容。安装后重新打开仍在使用旧版输入组件的应用。右键任务栏「中」或「英」可从菜单进入设置。

## V0.40 Beta

使用 Cree-IME-V0.40-Setup.exe 更新，先保存编辑内容。升级后请重新打开原先运行的记事本。手动选择的预编辑方式会保留。

## V0.39 Beta

若旧安装器出现错误码 11 而找不到设置窗口，请取消旧安装器并使用本版修订包。保存正在编辑的内容后再更新，活动的模型任务需先结束。

使用 Cree-IME-V0.39-Setup.exe 更新。保存正在编辑的内容后再运行。升级保留个人词库和自定义规则，旧版内置纠错关闭标记按[本版说明](V039.md)处理。

## V0.38 Beta

运行 Cree-IME-V0.38-Setup.exe 前请保存编辑中的内容。安装器会等待窗口和服务退出。安装目录仍由已验证的注册信息确定。详见 [V0.38](V038.md)。

## V0.37 Beta

关闭设置后运行 Cree-IME-V0.37-Setup.exe。安装器读取 Cree 专用的旧注册项，迁移外观配置和模板索引。发生重名冲突时原文件全部保留。详细路径和升级说明见 [V0.37](V037.md)。

## V0.36 Beta

使用完整验收的 Windows x64 交付包。Beta 默认未签名。保存工作并备份自定义数据后原位升级。请重新打开仍加载旧 DLL 的应用，必要时保存并注销后再登录。输入页可恢复已隐藏的候选；Shift + Delete 针对学习记录，基础词仍可能出现。在关于页选择开始诊断，切换到要复现问题的应用，最多 30 秒后报告自动保存到文档目录。报告不会自动上传。

## V0.35 Beta

仅使用完整验收后的 Cree IME V0.35 包。本版采用官方 librime 1.18.0，覆盖升级前建议保留用户目录备份，尤其是有自定义 Lua 的配置。先核对 SHA256，Beta 默认未签名。保存工作后退出使用旧组件的应用，原位升级并在设置的关于页检查加载组件。仍有旧 DLL 时先保存数据，再自行重新登录或重启系统。不要清空用户目录。若出现追字，先标记卡顿并保留采样，再在需要时手动重启服务并标记重启后状态。

## V0.34 Beta — long-running service graphics resources

User reports marked improvement after restarting the service. V0.33 still unconditionally entered D2D drawing transactions on GDI-only status frames, matching the reproduction described in upstream issue rime/weasel#1940. This is a strong candidate, not proof of the user's root cause. V0.34 skips D2D BindDC/BeginDraw/EndDraw for no text work; holds the same render target until EndDraw; avoids reinitializing resources inside candidate drawing; uses software D2D by default only in CreeIMEServer.exe (host TSF unchanged). Local process environment CREE_IME_RENDERER=default or software provides A/B comparison, no automatic restarts. Native diagnostic adds text pass/skip events and throttles inactive/full mapping probes. CI samples four batches of actual installed service focus/position/Shift requests, checks handle growth <=128 after warmup, records private memory, working set and thread count. Portable tests check the draw predicate. No claim of 24h soak, driver-specific reproduction or user-visible latency measurement; COM and orphaned IPC session lifetime changes are intentionally deferred to separate validated patches. V0.32/V0.33 upgrade tests retained. No candidate placement or dictionary changes.

## V0.33 Beta — input latency and component status

V0.32 real-host audit found 15 program names with older loaded modules. User reports stable geometry but noticeable key-to-display delay. Preserve V0.31 geometry and Rime logic. Replace redundant pre-key Echo calls with a 120 ms bounded verified-session lease (no waiting or key buffering); reset on missing response, disconnect, maintenance and focus-out; never replay an ambiguous key. A session invalidated during the lease can still cause one unhandled key before revalidation. Always consume key-up responses even if an earlier write is asynchronous. Notify language-bar sink only on first update or icon/mode change. Avoid candidate-vector copies during equality checks. Portable lease test checks expiration and 84 Echo checks for a simulated 1000 callbacks at 10ms intervals, not an actual latency benchmark. Settings performs one asynchronous audit at startup; version indicator links to About, which lists applications and error categories. No process termination or restart automation. Actual physical input latency and stale module behavior still require Windows host acceptance. V0.31 and V0.32 upgrade gates retained.

## V0.32 Beta — native component lifecycle

V0.31 passed the user's WeChat acceptance after a Windows restart; the host audit found mismatched loaded PE headers in two WeChat processes despite matching disk DLLs. V0.32 preserves V0.31 input/layout algorithms. Adds read-only disk SHA256 and loaded PE identity audit, a settings action, installer audit before final version metadata, additive client revision reporting in server diagnostics, and an actual old-image mapping regression fixture. No forced process shutdown, DLL injection into other processes, automatic reboot, or changes to user dictionaries. Unknown/inaccessible processes remain explicitly unverified. Revision reporting is diagnostic, not a compatibility or authentication gate; PE header equality is not a complete memory hash. Old IMM files are reported, not silently replaced. Full Windows CI and user acceptance remain required.

## V0.31 Beta（原生审计候选，待实机验收）

V0.30 微信实机验收未通过。TSF 后台隐藏候选窗口的位置更新仅暂存锚点，不再主动绘制；保留可见窗口和状态通知行为。30 秒诊断增加 12 个阶段耗时及隐藏窗口锚点事件，保留原共享内存协议。未修改候选位置策略或按键处理语义，未确认根因；详见 docs/V031_NATIVE_AUDIT.md。升级门禁为 V0.29/V0.30，完整 CI 通过后才提供安装包。

## V0.30 Beta（候选，待实机验收）

V0.29 用户报告微信独立预编辑失效、两种模式均抖动、停止输入后仍有延迟字符。撤回 V0.29 的坐标策略至 V0.28；在同一 TSF 上下文、代次、状态、配置、样式下合并尚未执行的纯组合更新，保留上屏、取消与状态边界；避免重复写入同一行内预编辑；同步实际响应模式与候选 UI，修正配置解析目标判断。新增安装后模拟 wechat.exe/weixin.exe TSF 会话默认模式与拼音回复检查，非真实微信宿主测试。没有确认积压根因，未声明修复。保留 V0.28/V0.29 升级门禁。仅完整 CI 通过后交付。

## V0.29 Beta（候选，待实机验收）

基线 V0.28 e9aa1da / run 47797100925。首帧在宿主文字变更前读取插入点，后续同一视口的同一行锚点允许一个字形的偏差，远距离位置变化需连续一致样本，短暂裁剪/缺失保留有限旧锚点；真实视口、显示器变化不受该确认约束。保留普通占位空格和输入协议；诊断映射仍兼容 V0.28。可能延后同一视口内真实滚动的重定位；真实微信、跨屏仍待验证，合成测试不能替代。升级门禁为 V0.27/V0.28。仅完整 CI 通过后交付。

# Cree IME V0.27 Beta

完整 Windows CI 全部通过后使用正式 artifact。备份用户数据并彻底退出微信等宿主，覆盖安装后重新打开宿主。微信默认采用独立候选窗，已有显式设置不强制覆盖。关于 → 候选窗口诊断，开始后切换微信复现首字母位移，停止并导出。原生事件数为零表示没有采集到，不代表没有抖动。

# Cree IME V0.26 Beta

正常覆盖升级，备份用户目录并彻底退出微信等应用以释放旧 DLL。候选窗口诊断入口：关于 → 诊断 → 候选窗口诊断 → 开始；切换到微信复现后返回停止并导出。完整验收成功后使用最终交付 artifact（Cree IME V0.26）。

# Cree IME V0.25 Beta

仅在完整 Windows CI 全部成功后使用最终 artifact（Cree IME V0.25）。Windows 10/11 x64，需 WebView2。先暂停模型下载、退出设置、切换其他输入法并备份 `%APPDATA%\CreeIME`。运行 Cree-IME-V0.25-Setup.exe。升级沿用注册目录，保留学习、模型、词库与配置。新增 V0.24 实际暂存包升级门禁，原有 V0.20–V0.23 门禁不变。旧宿主可能仍持有 DLL，升级后彻底退出并重开微信等宿主；未签名 Beta 仍可能触发 SmartScreen。

微信弹跳、物理多屏及语言记忆须实机验收。详见 DEVELOPMENT_V025.md。以下为历史说明。

# Cree IME V0.17 Beta

仅使用六项 CI 全部成功的最终 artifact Cree IME V0.17。Windows 10/11 x64，未签名 Beta，需 WebView2。先退出设置、暂停模型下载、切换其他输入法并备份 `%APPDATA%\CreeIME`。运行 Cree-IME-V0.17-Setup.exe。V0.16/V0.15 保持同身份安全暂存原位覆盖；原程序保留 *.cree-previous 恢复副本。旧宿主若仍加载旧 DLL，请关闭后重新打开。保留用户数据与主动开启的英文补全。SmartScreen 仍可能提示。

## V0.17 Beta
基线：V0.16 b26589b / CI 47526878176 六项成功。保持 librime、万象、TSF 标识和 IPC 数据布局。
- 移除每条消息同步 FlushFileBuffers，锁内快照回复、锁外写入；正常断开释放管道句柄，校验读写大小。TSF 测试按键匹配键、上下文和扫描标志；Deactivate 断开连接；未知按键避免 IPC；候选 UI 注册结束成对、修复 BSTR 所有权；Lua 缓存已收集候选键，跳过完全相同的光标提示位置更新。
- CREE_IME_PERF=1 为默认关闭的进程级诊断（新进程启动前设置），只输出阶段与微秒耗时到本地调试器，不记录输入内容或上传。正常关闭时不计时。
- 新增 10000 次合成按键、1000 次内部 Shift 切换、长句及模型开关对照、P50/P95/P99/最大耗时及超过50ms次数、资源快照。增加双客户端未读回包隔离测试。合成 IPC 不等同真实系统输入法切换，不能证明长期无泄漏；连接后的同步 ReadFile/WriteFile 仍可能阻塞。未认定桌面卡顿唯一根因。
- 侧栏版本自动同步，颜色框圆润无黑线、词库按钮底部留白、托盘首项改名。英文补全此前已默认关闭，新增真实初装验证及升级显式开启保留检查；不重置已有设置。
- NSIS 保留实际原生进度，简化图标背景、字体和自定义完成页；保留 V0.16 安全暂存升级、旧目录恢复与配置备份。仍非全自定义安装器；未签名 Beta 仍可能触发 SmartScreen。
- 本地 GCC 与 Clang 各执行 9 项按键身份和 8 项回复快照断言，4 个源文件 Git blob 哈希一致；Windows 原生、Vue/Rust/Lua、NSIS 与运行验收待 CI。六项全部成功才交付。

## V0.16 历史说明
# Cree IME V0.16 Beta 候选

仅使用安装、升级、共存及最终交付 CI 全部成功的最终 artifact Cree IME V0.16。Windows 10/11 x64，未签名 Beta，需 WebView2。先退出设置、暂停模型下载、切换其他输入法并备份 `%APPDATA%\CreeIME`。运行 Cree-IME-V0.16-Setup.exe。V0.15 优先保持 TSF 注册原位覆盖；已知更早版本走兼容升级。升级成功前检查实际 Rime 会话就绪。旧进程仍加载旧 DLL 时关闭重开；失败时按提示修复或重启，用户备份位于 `%LOCALAPPDATA%\CreeIME-backups`。Windows SmartScreen 与 UAC 机制保持不变。

## V0.16 Beta（候选，待完整 Windows CI）

基线：V0.15 b56a9b0，四阶段成功构建 47509218585，独立分支 v0.16-beta。针对用户实际反馈，保留 V0.15 输入、学习、词库、配置及外观功能。

- 安装：NSIS MUI 原生进度控件保留，新增 Cree 品牌图、动态安装/升级标题、简洁完成页、实际阶段提示；首次安装保留许可页，取消额外普通确认。已知旧版默认覆盖。V0.15 固定路径/GUID/COM 注册符合预检时走原位升级，不执行旧卸载、不重新注册语言配置；V0.03–V0.14 继续原有兼容流程。替换 x86/x64 系统 DLL 前全部暂存，旧 DLL 使用唯一备份名，第二份替换失败尝试恢复，无法清理的旧映像安排重启删除。宿主仍持有旧 DLL 时需关闭重开。不是整包事务回滚。
- 升级前停止服务、检查进程退出、用旧客户端认识的部署互斥体阻止重复启动、原用户目录备份及模板历史迁移。服务 /ensure 幂等启动不杀已有实例，/ready 实际建立会话、验证 Rime 方案及未禁用状态后才结束安装。普通启动仍保留主动重启语义；更新自启、快捷方式和批处理使用 /ensure。安装器的探测有外部超时，普通 TSF IPC 仍有同步读取，不能保证所有阻塞消失。
- IPC：不自动重放可能已送达的按键/提交；传输异常关闭管道、清除旧会话 ID。修复 Echo 失败返回零时与被重置 session_id 错误相等的风险；TSF 短间隔重连限流、焦点时恢复重试、直接启动 /ensure。候选窗 Create 已有窗口时不重复创建。仍需实测 Win+Space、Ctrl+Shift 和各宿主切换延迟。
- 首页恢复四宫格，保留「应用部署」，首页/关于不显示右上角普通应用；其他设置页统一应用。主题导入导出等高右对齐，删除保存主题按钮，共享草稿在页面切换时保留，由应用先写主题再部署；浅/深模式预览随选择变化。指南删除公式汇总及 .exe 伪编码，独立编码拆分、分类别名规范化、八种公式提示附到原条目、单行摘要与按需展开完整内容，复制原内容或独立编码，不修改用户 Rime 词条。新增 ↩（zzhookleft）用于真实增量合并验收，内置 Cree 219 条。
- 测试：本地 GCC/Clang 的启动状态 9 项、Shift 状态及公式光标 18 项均通过；TypeScript 严格编译并运行指南 10 项断言通过。CI 预检加入启动状态及完整 Vue 类型检查/构建，保留 Lua、SCEL；Windows 验收增加 V0.15→V0.16 注册快照、两架构 DLL 哈希、实际会话就绪、重复 /ensure PID 不变、隔离进程 TSF ActivateProfile API。API 返回成功不等同于真实任务栏/键盘切换，也不等同于图形界面截图或物理多屏体验。保留安装、卸载、共存、数据完整性测试；全部通过才交付。
- SmartScreen：仍为未签名 Beta；不更改 Defender、安全策略、下载标记或信任存储。可信签名需独立发布者验证，参见 docs/SIGNING.md；未购证书或配置签名服务，不声称弹窗消失。
- 限制：本地没有 MSVC、NSIS、Rust 工具链及完整 Vue 依赖，不能宣称原生编译或真实宿主测试通过。安装器仍是 MUI 原生窗口而非自定义 Tauri 安装前端。若旧版注册异常或 DLL 占用无法替换则明确失败；保留用户备份，可能需要重启/修复安装。未实现所有应用的端到端延迟测量、完整自动回滚或长期压力测试。

语法模型：新版自动读取万象官方 LTS 资产元数据并验证大小与 SHA256，保留已安装旧模型，不自动覆盖；上游更新时不同版本的未完成下载不会混合。模型单独下载，不随安装包分发。

V0.15 原位升级会将旧程序目录保留在 Program Files 下唯一的 *.cree-previous 目录作为恢复副本，路径记于新安装目录 cree-install-stage.log。用户词库及配置仍在 APPDATA 并另有备份。旧程序副本不会自动运行或注册，不要手动运行其中程序；确认新版本可用后可由管理员清理该旧副本。若目录无法替换，安装会明确失败而非忽略错误；原位替换并非整包事务回滚。


## V0.18 Beta — 安装体验
基线 33c6ead；不改输入引擎与用户词库逻辑。恢复原生 MUI2 欢迎/完成页，统一白色页面与品牌图；系统 DPI 感知；真实阶段标题与部署阶段不定进度条。V0.17 原位升级保留配置、学习数据与旧程序目录。真实 GUI 截图任务要求捕获实际窗口并记录 DPI、页面文字及哈希，失败不可视为通过。100%、125%、150%、200% 缩放及动画质量仍需实际桌面验证；无虚假进度。签名默认关闭，只有获授权且签名及时间戳有效时才标记签名成功。

V0.18 云端最终产物含 SIGNATURE.json。普通 Beta 未签名，系统风险提示可能仍出现；不要关闭安全防护。若 GUI 截图任务失败则不生成最终交付。
