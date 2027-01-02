## V0.44.4 补丁版

默认矩阵保留八项并新增 V0.44.3，run 53174677514。使用相同基线做运行中更新、安装界面、首帧和换行对照。预检运行 literal_case_regression.lua，x86 和 x64 探针验证逐键候选、无提前提交、纠错和直接退格。安装后 RichEdit 复测组合窗口。

## V0.44.3 补丁版

默认矩阵保留原七项并增加 V0.44.2（53169820631）。以该版比较首帧、换行、运行中更新及安装界面。共用客户端的升级额外用 V0.44.0 旧映像对照。安装后在独立测试分支调用 tests/phrase_filters.cjs 核对同一暂存包。

## V0.44.2 补丁版

v0.44.2 主要升级基线 V0.44.1，run 52468959798。例行验证七个版本和两种架构。保留旧输入客户端文件身份验证。scripts/ci-rime-unicode.ps1 追加真实学习与导出检查，scripts/ci-mode-probe.ps1 追加 TSF 编辑器退格验证。

## V0.44.1

v0.44.1 以 V0.44.1 Beta 2（52450412028）为主要升级对照。例行升级覆盖 V0.42 至 Beta 2 共六个版本，保留同源输入客户端的来源、哈希和文件标识校验。

## V0.44.1 Beta 2

v0.44.1-beta.2 以 V0.44.1 Beta 1（52444064369）作为安装器和输入客户端基线。校验旧版安装包、输入源树和客户端 SHA-256 后保留四个输入客户端二进制。主流程仍完整编译并测试。V0.44.0（52435630279）作为旧组件对照。

## V0.44.1 Beta 1

v0.44.1-beta.1 从 V0.44.0（52435630279）验证启动中退出、纯消息循环和残留辅助窗口，常规升级覆盖 V0.42、V0.43、V0.44 和 V0.44.0。辅助窗口场景使用合成进程，旧版正常窗口和启动场景使用原版程序。

## V0.44.0

v0.44.0 默认测试 V0.42、V0.43、V0.44 三个旧包。向导、启动中退出、首帧和换行对照使用 V0.44 Beta 构建 52424273368。正式版流水线内保留签名验证，核对实际签名状态后再决定分发方式。

## V0.44 Beta

v0.44-beta 常规升级基线为 V0.42 的 52345253233 与 V0.43 的 52359545485。新增姓名简拼的 TSF 选取与重开后验证、学习重置保护、向导键帽和圆角检查。

## V0.43 Beta

v0.43-beta 常规升级基线为 V0.41 的 52099315111 与 V0.42 的 52345253233。增加启动和无窗口两种升级场景、蓝色向导截图及独立关闭测试。打包前运行 scripts/build-wizard.ps1。

## V0.42 Beta

v0.42-beta 的常规升级基线为 V0.40 的 52036372936 和 V0.41 的 52099315111。输入模式测试增加真实候选右键姓名入口、姓名库和快速造词部署、U/V 关闭和恢复。

## V0.41 Beta

v0.41-beta 常规升级基线为 V0.39 修订包 51895733669、V0.40 52036372936。安装后查询真实地名候选，输入模式任务测试无编辑焦点的右键菜单，换行任务采集相同主题的候选窗对照图。

## V0.40 Beta

v0.40-beta 增加 notepad-wrap 交付检查，比较 V0.39 与 V0.40 的长文行尾滚动及窗口位置。常规升级输入为 V0.38 的 51881045824 和 V0.39 修订包的 51895733669。

## V0.39 Beta

安装预检先验证窗口关闭后仍保留消息循环的情形。idle-upgrade 使用隔离的已安装旧版和测试消息循环，要求正常退出并保留配置。普通升级仍使用真实旧版设置程序。

v0.39-beta 新增 first-frame 交付检查，同机测量 V0.38 和 V0.39 的新进程首键与后续组合。默认升级输入为 V0.37 的 51498261021 和 V0.38 的 51881045824。

## V0.38 Beta

v0.38-beta 增加 input-mode 实际 TSF 宿主验收。默认升级使用 V0.36 的 51348957189 和 V0.37 的 51498261021。设置窗口打开和刚启动分别进行测试，清理验证只适用于完整匹配的历史发行包。

## V0.37 Beta

Windows 工作流在 v0.37-beta 构建。常规升级输入为 V0.35 的 51334061697 与 V0.36 的 51348957189。完整历史验证依赖未过期的旧产物。CI 验证原位冲突保护、升级残留、计数隔离和实际 TSF 对照。

## V0.36 Beta

V0.34、V0.35 原始 GitHub 安装包已过保留期。升级测试改用 [51334061697](https://github.com/CYNIC-CREEP/Cree-IME/actions/runs/51334061697) 从各自固定源码 c2f01fc、5424d3d 重新构建的内部测试包。旧分支和原始用户数据未改动。新装与自定义路径验收另测文件剪贴板、原生候选操作、实时刷新和冲突拒绝。

## V0.35 Beta

升级矩阵固定 V0.33 47960234076 和 V0.34 48688909971，保留完整历史选项。delivery 额外依赖 performance 的会话回收、连续输入和真实 RichEdit 三组 Windows 任务。保留原有安装、共存、升级和 GUI 门禁。

## V0.17 Beta
基线：V0.16 b26589b / CI 47526878176 六项成功。保持 librime、万象、TSF 标识和 IPC 数据布局。
- 移除每条消息同步 FlushFileBuffers，锁内快照回复、锁外写入；正常断开释放管道句柄，校验读写大小。TSF 测试按键匹配键、上下文和扫描标志；Deactivate 断开连接；未知按键避免 IPC；候选 UI 注册结束成对、修复 BSTR 所有权；Lua 缓存已收集候选键，跳过完全相同的光标提示位置更新。
- CREE_IME_PERF=1 为默认关闭的进程级诊断（新进程启动前设置），只输出阶段与微秒耗时到本地调试器，不记录输入内容或上传。正常关闭时不计时。
- 新增 10000 次合成按键、1000 次内部 Shift 切换、长句及模型开关对照、P50/P95/P99/最大耗时及超过50ms次数、资源快照。增加双客户端未读回包隔离测试。合成 IPC 不等同真实系统输入法切换，不能证明长期无泄漏；连接后的同步 ReadFile/WriteFile 仍可能阻塞。未认定桌面卡顿唯一根因。
- 侧栏版本自动同步，颜色框圆润无黑线、词库按钮底部留白、托盘首项改名。英文补全此前已默认关闭，新增真实初装验证及升级显式开启保留检查；不重置已有设置。
- NSIS 保留实际原生进度，简化图标背景、字体和自定义完成页；保留 V0.16 安全暂存升级、旧目录恢复与配置备份。仍非全自定义安装器；未签名 Beta 仍可能触发 SmartScreen。
- 本地 GCC 与 Clang 各执行 9 项按键身份和 8 项回复快照断言，4 个源文件 Git blob 哈希一致；Windows 原生、Vue/Rust/Lua、NSIS 与运行验收待 CI。六项全部成功才交付。

## V0.16 Beta（候选，待完整 Windows CI）

基线：V0.15 b56a9b0，四阶段成功构建 47509218585，独立分支 v0.16-beta。针对用户实际反馈，保留 V0.15 输入、学习、词库、配置及外观功能。

- 安装：NSIS MUI 原生进度控件保留，新增 Cree 品牌图、动态安装/升级标题、简洁完成页、实际阶段提示；首次安装保留许可页，取消额外普通确认。已知旧版默认覆盖。V0.15 固定路径/GUID/COM 注册符合预检时走原位升级，不执行旧卸载、不重新注册语言配置；V0.03–V0.14 继续原有兼容流程。替换 x86/x64 系统 DLL 前全部暂存，旧 DLL 使用唯一备份名，第二份替换失败尝试恢复，无法清理的旧映像安排重启删除。宿主仍持有旧 DLL 时需关闭重开。不是整包事务回滚。
- 升级前停止服务、检查进程退出、用旧客户端认识的部署互斥体阻止重复启动、原用户目录备份及模板历史迁移。服务 /ensure 幂等启动不杀已有实例，/ready 实际建立会话、验证 Rime 方案及未禁用状态后才结束安装。普通启动仍保留主动重启语义；更新自启、快捷方式和批处理使用 /ensure。安装器的探测有外部超时，普通 TSF IPC 仍有同步读取，不能保证所有阻塞消失。
- IPC：不自动重放可能已送达的按键/提交；传输异常关闭管道、清除旧会话 ID。修复 Echo 失败返回零时与被重置 session_id 错误相等的风险；TSF 短间隔重连限流、焦点时恢复重试、直接启动 /ensure。候选窗 Create 已有窗口时不重复创建。仍需实测 Win+Space、Ctrl+Shift 和各宿主切换延迟。
- 首页恢复四宫格，保留「应用部署」，首页/关于不显示右上角普通应用；其他设置页统一应用。主题导入导出等高右对齐，删除保存主题按钮，共享草稿在页面切换时保留，由应用先写主题再部署；浅/深模式预览随选择变化。指南删除公式汇总及 .exe 伪编码，独立编码拆分、分类别名规范化、八种公式提示附到原条目、单行摘要与按需展开完整内容，复制原内容或独立编码，不修改用户 Rime 词条。新增 ↩（zzhookleft）用于真实增量合并验收，内置 Cree 219 条。
- 测试：本地 GCC/Clang 的启动状态 9 项、Shift 状态及公式光标 18 项均通过；TypeScript 严格编译并运行指南 10 项断言通过。CI 预检加入启动状态及完整 Vue 类型检查/构建，保留 Lua、SCEL；Windows 验收增加 V0.15→V0.16 注册快照、两架构 DLL 哈希、实际会话就绪、重复 /ensure PID 不变、隔离进程 TSF ActivateProfile API。API 返回成功不等同于真实任务栏/键盘切换，也不等同于图形界面截图或物理多屏体验。保留安装、卸载、共存、数据完整性测试；全部通过才交付。
- SmartScreen：仍为未签名 Beta；不更改 Defender、安全策略、下载标记或信任存储。可信签名需独立发布者验证，参见 docs/SIGNING.md；未购证书或配置签名服务，不声称弹窗消失。
- 限制：本地没有 MSVC、NSIS、Rust 工具链及完整 Vue 依赖，不能宣称原生编译或真实宿主测试通过。安装器仍是 MUI 原生窗口而非自定义 Tauri 安装前端。若旧版注册异常或 DLL 占用无法替换则明确失败；保留用户备份，可能需要重启/修复安装。未实现所有应用的端到端延迟测量、完整自动回滚或长期压力测试。

---

## V0.15 Beta — 候选（待 Windows 验证）

基线：V0.14 e42f57b，成功构建 47494637758。V0.15 在 v0.15-beta 独立分支验证，不直接替换 main。保留原生 Weasel、万象、Tauri 设置端和已有词库。

- 性能：减少重复显示/隐藏、相同窗口尺寸和坐标更新、托盘重设及逐键创建延时线程，修正像素级坐标抖动判断；未知英文前缀预取 12 个候选，其他保持 96。未改变 IPC 协议或引入人为输入延迟。测量固定 nihao 查询的 IPC 整轮耗时，不代表真实桌面按键到画面延迟。
- 输入：独立右 Shift 短按临时双向状态机，完成、取消后恢复；左 Shift 持续切换。高频英文和中文排序固定开启，取消仅常用词限制。英文学词基于 Rime Memory，限定记事本/Notepad++/Typora TSF、单个 ASCII 单词、前缀匹配，至少两次确认后优先展示最多两个词。Lua 模拟测试通过；真实数据库持久化、密码框隔离与实际体验待验证，不能声称全面支持所有应用。
- 指南：单列表合并可编辑短语、表情和只读指南；共享右上角应用部署按钮。主题支持自定义配色、背景不透明度、JSON 导入导出及应用覆盖；快捷键可配置左 Shift 上屏行为和状态面板的有限安全预设、检测已知配置冲突，不是任意全局快捷键检测。
- 升级：已知旧版本自动进入覆盖流程，不再询问覆盖；NSIS 颜色及真实阶段提示调整，保留系统 UAC/失败提示。升级前保存用户目录及旧内置模板；按旧版编码及历史记录仅追加新版新编码，不恢复用户已删除的旧编码，保留自定义内容。旧版本缺少删除历史，无法区分过去未补齐与主动删除。新模板随安装部署；增加 218 条 Cree 内置短语测试。旧配置只迁移明确取消的三个排序参数及 Shift 行为，不清空词库/模型/其他配置。未实现完整程序自动回滚。
- 本地实测：GCC 与 Clang 各通过输入状态机及公式光标用例；Lua 模拟英文学习测试通过，相关文件 Git blob 哈希与仓库完全相同。当前无 MSVC/Windows TSF、Rust 编译器和完整 Vue 依赖，云端预检、编译、安装、升级、卸载、共存仍须验证。
- 未完成验证：真实 Typora 光标、各 IDE/终端、DPI 多屏物理效果、真实 SCEL 变体、大词库性能、10,000 连续按键、1,000 次切换、长时间 CPU/内存及端到端延迟。候选动画暂不增加，避免给输入增加等待。整包自动回滚、任意快捷键和全应用冲突探测仍不在已实现范围内。

---

## V0.14 预检门禁

preflight（Ubuntu，独立 C++ 与 SCEL 测试）成功后才启动 native（Windows）；Windows 原生回归、Vue、Rust 提前到 Boost/原生全量编译之前。升级和共存测试不变，最终 artifact 仍需全部成功。

# 当前 CI — V0.14

Windows 三阶段工作流保持不变，V0.13 运行 47473010043 作为升级测试基线，最终 artifact Cree IME V0.14；新构建结果待确认。新增 Rust SCEL/词库单元测试、C++ 光标偏移及 IPC 模板检查。不可将测试新增等同于通过。

# 当前 CI — V0.13

沿用 .github/workflows/cree-windows.yml；push main 后运行 Windows 构建与隔离安装测试、V0.12→V0.13 升级、官方 Weasel 共存测试。最终 artifact 为 Cree IME V0.13，安装器 Cree-IME-V0.13-Setup.exe。基线 V0.12 artifact 取自成功运行 47465814357。更新 artifact 上传/下载动作以消除旧 Node 20 运行时警告；新工作流结果待查，不能预先标记通过。

## 历史 CI 记录

# Cree IME Windows CI — V0.02 migration candidate

**Compile-only experiment. Do not run EXE, register DLL/IME, or install on a physical Windows machine.** The product still shares TSF/IPC/registry/user-data identities with Weasel. No installer or public Release is generated by this workflow. Native runtime and Typora compatibility remain unverified. This is not a V0.03 release.

Workflow: `.github/workflows/cree-windows.yml`, automatically on push to main or manually via Actions. Runner `windows-2022`, 60-minute timeout, read-only repository token, x86/x64 MSVC v143; Boost 1.84.0 and official librime 1.13.1 SDK assets. Upstream 1.13.1 release CI requests Lua, octagram and predict; actual module loading and Wanxiang 18.2.1 compatibility are not tested. Exact release assets chosen; download hashes recorded but upstream published digest absent, not independent verification. No automatic release or installation. Artifacts retained seven days. A CI success is not a Windows input-method acceptance test.

The initial Git snapshot intentionally excludes generated `cree-data`, historical personal configuration/operation records in `docs/history` and `legacy-v0.01/docs/history`, Python caches and private-data file types; the original V0.02 ZIP remains unchanged. Vendored upstream source and licenses are retained. Nested upstream workflows are not root workflows. Initial repo should be private pending license and privacy review; public release requires explicit review and independent registration/isolation. Private runner minutes/storage may count against account quotas.

Build diagnostics: `cree-build-diagnostics-*`; successful compile-only outputs: `cree-native-compile-only-*`. Do not treat these as installable releases. Follow up with actual CI logs, resolve failures, implement independent registration and VM tests before installer delivery.

## V0.03 installation candidate
Native IDs, named pipe, locks, system DLL filenames and application data/log directories changed to Cree-specific names. Original shared-identity installer is disabled. CI builds an x64 NSIS candidate requiring /CREE-TEST, not a production release. It retains user data on uninstall and does not upgrade prior builds. Real installation, coexistence, plugin compatibility and input tests remain outstanding. Do not run on a physical PC yet.

### Installation smoke test follow-up
Run 47287515393 verified installation, 32/64-bit COM registration, TSF profile, deployment, unchanged original-Weasel snapshot on a clean runner, and service start/stop. It failed because the uninstall entry remained. Corrected the WOW64 unregistration order and added actual uninstaller exit-code diagnostics. Main workflow now tests installation/uninstallation before publishing the VM-test installer artifact. This remains a gated, unsigned VM-only candidate; interactive typing, original-Weasel coexistence and Typora are not verified.

### Second uninstall-test follow-up
Run 47288926159 again passed native compilation, NSIS packaging, installation, registration, deployment and service start/stop. Its test used the incorrect NSIS argument `/_?=`, so a zero exit code did not establish that the actual uninstaller ran. Corrected to the documented `_?=` with no slash, last and unquoted, using raw ProcessStartInfo.Arguments. Added a negative path test, product registry/path validation and distinct uninstaller exit codes 20 (invalid path), 21 (service stop), 22 (native unregister), 23 (registry cleanup). No installation safety gate or post-uninstall assertions removed. Real uninstall and interactive input remain unverified until CI/desktop tests pass.

## V0.03 Beta candidate
The previous VM build e835e44 passed install/uninstall (47290993255) and coexistence with official Weasel 0.17.4 (47293054502). The Beta NSIS script now allows ordinary double-click install and silent install without the VM-only flag, retains platform and duplicate-install checks, and keeps the same native payload and guarded uninstall. Main CI builds the Beta, runs clean install/uninstall including duplicate-install rejection, then tests coexistence on a separate hosted Windows runner. Only successful coexistence uploads final artifact `Cree IME V0.03`; staging and compile-only artifacts are not delivery. New Beta runs are pending. Interactive desktop/Typora, signature, other-user elevation, and model compatibility still require validation. No public release.

## V0.04 候选
品牌图标独立生成，中文/英文 ICO 不改；Tauri 设置中心作为同一 NSIS 安装包组件，原生 C++ 继续独立运行。新工作流运行 Vue typecheck/build、Rust tests/build、安装后 Rust read_status 自检及原生安装卸载、共存测试。未获得新 CI 结果，不声称通过。交互式 WebView2/桌面、托盘打开、配置实际生效、Typora 仍需人工验收；依赖锁文件尚未生成。升级暂不支持覆盖，先备份、卸载旧 Cree 并安装新版。用户无需本地编译。


## V0.05 Beta 候选
- V0.04 的云端构建/安装/卸载/共存检查已通过（47300809599），用户已打开设置 GUI；仍反馈品牌显示为「中」。
- 品牌图标单独注册为安装目录中的版本化 CreeBrand-v005.ico；托盘服务固定品牌，中文/英文状态图标不改。实际 Windows Shell 缓存更新仍需验证。
- 两套原生菜单缩为打开 Cree IME、重新部署、用户文件夹、退出；词典、同步、程序/日志目录及重启入口移至 GUI 关于页的维护折叠区。菜单圆角及主题一致的自绘弹窗尚未实现，暂由系统渲染。
- 新增应用规则与短语的添加、编辑，修改真实用户配置/字典，保存前备份，应用部署才生效；只支持默认 Cree 用户目录。词典编辑为 Rime 原始文本，不是动态用户词频词库；保留未修改条目及原始转义。完整交互输入验收待做。
- 教程支持输出、编码、类别查询，含默认间隔号 zzdot / jiangehao、日期、计算器、Unicode、统计等；命令依据随附万象说明，需实际方案验证。设置窗口显示 Beta，搜索框用圆角焦点状态替代内部方形边框。
- 桌面安装固定 Cree IME.lnk（设置入口，不复制安装器），同名替换，卸载移除。
- 安装器识别 V0.03/V0.04 的已知安装路径，自动备份默认 Cree 用户目录、调用旧版卸载器，再检查残留并安装新版。重复安装/未知版本/残留仍拒绝；本次 CI 实际测试 V0.04→V0.05。备份位于 %LOCALAPPDATA%\CreeIME-backups。未实现事务式自动回滚；失败后保留数据，可能需要重启或重装旧版。
- 新 CI 运行尚未验证。保留 107 条内置短语、17 条默认规则及全部既有资源；实际 GUI、图标、输入、Typora 未宣称已修复。


## V0.05 CI 权限补测
运行 47307878215：native 成功（4 项 Rust 单测、Vue/C++/Tauri 编译、全新安装卸载、品牌 ICO 注册、桌面快捷方式、用户数据保留均通过）；upgrade 在下载 V0.04 artifact 时因 token 仅有 contents: read、缺少 actions: read 而失败，实际升级未执行，coexistence 被跳过。两版 artifact 尚未过期。本次只修复 CI 权限，使用只读 actions: read，不增加写权限。对直接继承原提交且仅修改限定 CI/文档文件的 push，复用原安装包并验证 EXE SHA256 E0C7F026CA62DEDED53B939210FC239CEB1F7F025984AC0373FFE47396F14BBD，再跑 clean install/uninstall、upgrade、coexistence，全部通过才交付。任何其他源码变更或后续手动运行仍走完整编译；复用不适用于其他版本。补测结果尚未确认。


## V0.06 Beta (0.0.6) 候选
- V0.05 最终构建 47310995658 已成功，用户已实际打开 V0.05 设置。V0.06 尚待新 CI。
- 配置部署 IPC 传回明确成功/失败结果；维护通知改为“正在修改配置中”，成功为“配置已更新”，失败单独提示。GUI 成功提示 2.2 秒自动消失，Windows 系统通知时长由系统控制。配置保存与部署区分，不把保存当成部署成功。设置端对实际 build YAML 中受管理字段进行匹配检查。
- 关于页取消“更多维护”标题和折叠，所有入口保留；列表与滚动条紧凑。应用规则支持按运行进程选择、原生 EXE 文件选择、手动输入、搜索、删除、重复名称提示；只匹配文件名，支持 Notepad++ 等带加号的进程。进程列表暂使用通用图标，真实应用图标待实现。
- 短语支持删除、按条目指定/新增分类、同码提示、权重说明；分类保存为真实字典行前的注释，原词条/编码/转义不变。删除及编辑自动备份，仍需部署；同编码不同输出合法。
- 教程将日期等备选编码独立复制，半角标点反引号候选增加第 3 项“·”，保留原始前两项和反查识别规则、原 zzdot/jiangehao 编码。修改通过 stage 脚本覆盖发行数据，原始万象包不变。
- 外观新增候选字体、字号、圆角配置与示意预览，不改默认主题。
- NSIS 接受 V0.05 升级，继续保护用户数据；复用旧版本安装包仅用于升级测试，新版完整编译。升级测试保留自定义 YAML 的原字节，验证部署后的符号表与设置。新增安装后后端配置写入、真实部署、删除测试及 Rust 单元测试。CI 通过才交付最终 artifact。
- 未实现自绘右键菜单、真实应用图标、完整升级回滚、Typora 与焦点状态 Bug 修复。实际按键反查、中文输入、通知样式/持续时长、文件选择器、窗口预览仍需 Windows 桌面体验；自动测试仅检查配置及部署，不等价于人工打字。依赖锁文件未固定。


## V0.07 Beta (0.0.7) 候选
基线 V0.06：构建 47336016130 成功，用户反馈实机体验一切正常。此版本以原生输入稳定性为主，不改变已有词库、107 条内置短语、默认 17 条应用规则、图标、默认键位或万象标点。
- TSF：每次 IPC 响应在申请写会话前独立解析，写会话持有自己的上下文、内容和代际；同一 write cookie 内执行 start/commit/end/preedit，避免嵌套异步写请求。无现有 composition 时直接使用 InsertTextAtSelection。过时上下文不允许写入；正常结束与外部终止区分，避免清理新 composition。修复 start 返回值、插入和选区错误处理及部分 COM 引用泄漏。修复线程焦点监听注销、文本与布局监听清理、compartment 错误及未初始化值。
- IPC：ECHO wParam=1 为只读状态查询，不发送虚拟按键或消费 commit；普通 ECHO 保持兼容。客户端响应只消费一次；服务端先独立接收再在 API 锁内使用共享缓冲。旧会话退出、清除、删除或迟到坐标不再直接夺取新活动会话。状态图标由服务端刷新，点击不再盲目翻转，保留中英文和独立品牌图标。修复同进程多会话 inline_preedit 配置跳过风险。
- 重连：去除捕获 TSF this 的分离线程，保留独立服务启动，限制启动频率；之后的按键/焦点在原拥有线程尝试重连。限制忙管道等待。尚未对阻塞的 ReadFile 全链路设置超时。
- 候选位置：检查光标范围有效性、释放 COM 范围、避免失败窗口坐标及缺失 DPI API 调用。仍存在坐标编码范围限制与高 DPI / 多显示器需人工专项验证。没有重新实现整个候选窗。
- 设置：新增输入设置页，左右 Shift 五种行为、全局中英文同步、Typora 专用行内预编辑开关，保存前备份，部署后验证实际 build YAML。默认行为不变。标点、状态面板、翻页、声调快捷键仅显示，不提供任意重绑定或完整冲突检测。关闭 Typora 行内预编辑仅是可选兼容措施，不宣称修复历史 Bug。
- 新增 Windows 原生 C++ 转义回归测试及安装后真实 Cree IPC echo / status / 会话删除检查，扩展 Rust 配置写入/部署测试；CI 继续要求全新安装、V0.06→V0.07 数据保留及与原版共存，通过才交付。测试不包含真实 TSF 宿主按键或 Typora 编辑行为。
- 暂缓：公式光标自动定位、自绘原生菜单、真实应用图标、完整回滚、任意快捷键冲突检测、依赖锁文件和 Actions 版本升级、完整隐私诊断开关。新诊断输出仅错误类型，不添加用户文本；原上游调试日志未全面审计。语法模型及 macOS 未纳入。
- 仍需通过 V0.07 云端测试与实机回归。历史 Typora、焦点图标异常标记为已提交候选修复、待复现验收。Windows 10/11 x64 未签名 Beta；升级前切换到其他输入法、关闭设置及相关应用。


## V0.08 Beta (0.0.8) 候选
基于 V0.07（构建 47349027981 三项通过，用户已安装反馈 GUI 样式）。本版不重写 TSF 核心，不改原有 107 条短语、17 条规则、默认键位、候选主题及万象 Base 18.2.1。
- Vue 统一组件：圆润自定义下拉选择（搜索、方向键、Enter、Esc、向上展开、点击外部关闭）、滑动开关、悬停帮助、间距/阴影/圆角 token、页面切换滚动归零。输入页分组、快捷键键帽，列表留白增加。实际 WebView2 外观待验收。
- 外观：通过 Windows PowerShell/.NET InstalledFontCollection 枚举已安装字体族（非硬编码四种，未使用 DirectWrite 原生绑定）；搜索和收藏、候选/序号/注释字体及字号、窗口/高亮圆角、间距、内边距、阴影可写入 YAML 并验证部署。预览非原生 DirectWrite 渲染；未实现字体缺字检测及主题一键恢复。
- 词库：原创整理数学、编程、AI、RAG 术语，构建时按字面词条和已有带声调音节去重/校验，仅将基础词库缺失的词加入 cree_professional.dict.yaml（权重100）。真实新增数量由构建清单记录，不把已有词冒充新增；不覆盖上游词频。与 cree_personal.dict.yaml 一同接入 wanxiang 主词库 import_tables，原始上游文件不改。
- 个人词库：UTF-8 TSV/TXT（汉字、带声调全拼、可选整数权重，以 Tab 分隔），可粘贴批量或文件导入、搜索、删除、导出到新文件。4 MiB、2 万条上限；校验字数/有效音节、重复词保留原权重，备份后原子写入 Cree 用户目录。需要部署，用户自定义主词典可能覆盖 import_tables，不自动强制迁移。内置词库只读清单，个人词频数据库不直接编辑。
- 模型：上游 LTS wanxiang-lts-zh-hans.gram，382250028 字节，SHA256 f01ab9c6343840d5e0a65f1397e1150e6d82a4c4521070a5264dfd7d59fe6aa7；官方发布源 https://github.com/amzxyz/rime-wanxiang-data/releases/tag/LTS 固定校验值。用户选择一键 HTTPS 下载或本地导入，不随安装包分发，不提交大型模型进 Git，已存在不自动覆盖。源是滚动资产，变更则校验失败，必须重新核验版本。上下文调频可选，输入学习可选；模型文件存在不等于已加载。模型兼容性及真实准确率需动态测试。
- CI：新增实际 IPC 普通拼音候选检查（个人词与专业词）、固定合成样例候选覆盖率报告，不当作总体准确率或 A/B 提升百分比；安装后在 disposable runner 下载、验证、加载官方模型并检查 Octagram 读取 trie，再跑候选测试。V0.07→V0.08 自动升级保留个人词库；更新 checkout/setup-node/setup-python/upload/download-artifact 主版本，MSBuild action 警告可能仍在。锁文件尚未固定。
- 尚未实现：真正原生自绘托盘菜单、应用真实图标、自动公式光标定位、任意快捷键重绑定/冲突检测、完整升级回滚、字体缺字检测、全链路隐私诊断和 IPC 超时。V0.07 的 Typora/焦点候选修复仍需专项实机验收；没有宣称已经解决。Windows 10/11 x64 未签名 Beta。
- 状态：源码已生成，V0.08 Windows CI 及模型加载结果待确认。通过全部 CI 后才下载最终 artifact Cree IME V0.08。


## V0.09 Beta (0.0.9) 候选
基于 V0.08 2a1b57f，保留万象 Base 18.2.1、71 条已部署专业增量词、个人词库、107 条内置快捷短语、默认规则与原生输入引擎。本版以用户截图反馈为范围，不调整 TSF、词频或语法模型版本。
- UI：侧栏与主内容区默认隐藏滚动条，保留滚轮/键盘纵向滚动；字体下拉保留纵向细条，禁止横向溢出；侧栏常态不显示重复原生 title；候选预览采用独立单行拼音注释、不可换行的候选项、按可用空间等比缩放，横排/竖排均不靠文字折行。实际 WebView2 缩放和窄窗口待人工验收。
- 模型：独立于全局 busy 的下载任务，轮询真实临时文件长度，显示字节数/百分比/瞬时速度，校验与安装阶段分开。取消在下载或 SHA256 校验阶段可用；下载子进程停止后自动清理临时文件，不发布部分模型。保留官方固定大小和 SHA256，不自动覆盖现有模型。仅最终持久化持有配置锁；下载期间可新增/编辑短语和词库、调整设置，部署与模型最终落盘串行化。任务状态跨页面保留，侧栏可返回模型任务，任务进行中避免直接关闭设置窗口。暂停/继续/跨重启断点续传尚未实现。模型下载失败重试从头开始。
- 词库：中文用途名称、原文件名、点击预览弹窗（64 KiB 采样上限、最多100条、文件头可展开、实际文件大小），用户个人词库优先使用用户副本。记事本打开原文件；仅安装清单列出的普通词库文件，拒绝路径穿越和重解析点。预览不写文件，不宣称展示完整词库或词条总数。
- 工程：保持已验证的 V0.08 构建链，版本映射 0.0.9，安装器允许 V0.08 安全升级；CI 基线 47359680688，升级测试增加含实际内容的个人词库保留检查。Rust 单元测试覆盖任务互斥、取消状态、配置锁隔离、完成后代际保护、路径校验、预览条数限制；安装后验证专业词库预览。继续真实拼音候选和官方模型加载测试。
- 尚未完成：暂停/断点续传、通用第三方 YAML/字典兼容导入（现有带声调 TSV/TXT 导入保留）、英文模式联想、词库完整搜索与统计；V0.07/V0.08 剩余原生兼容性、菜单、字体及回滚任务仍保留。GUI 实机外观及实际网络中途取消需要人工验收。未签名 Windows x64 Beta，需全部 CI 通过后再交付。


## V0.10 Beta (0.0.10) 候选
基于 V0.09 1415d0e（CI 47375064593 三项通过）。合并原计划 V0.10–V0.12 的开发方向，保留前版词库、快捷短语、用户配置及原生引擎。
- 模型下载：暂停、继续、取消；保留按固定模型摘要命名的 .part 文件，重新打开设置后识别并续传。curl HTTPS Range 续传，服务器不支持时明确报错，用户可取消并从头重试。采用文件锁阻止多个设置窗口同时处理同一模型；最终大小和 SHA256 不变，校验成功后同卷硬链接发布、不覆盖既有模型。暂停后允许关闭设置；取消清理部分文件。网络断开后保留部分文件。下载仍不占用全局配置写入锁。Windows 本地 NTFS 为测试目标；异常强制结束进程与任意文件系统兼容性尚需验收。
- 第三方词库：个人词库导入支持 UTF-8 TSV/TXT、独立 Rime .dict.yaml/.yaml/.yml，支持 columns 中 text/code/weight 不同顺序；不会执行第三方 YAML 中的配置。按空格分开的全拼音节支持原有带调格式、数字声调及普通拼音转换；不确定的多音字按内置单字词频推断并提示数量与样本，用户确认后再合并。保留原词权重，重复词跳过，备份及 4 MiB/20000 条限制仍有效。暂不支持依赖其他词库的 import_tables、搜狗 .scel、二进制词库、五笔/双拼编码及任意复杂格式；导入到个人词库而非直接安装任意方案。未经检查的原始字符音节配对可能仍需手动核对。
- 英文单词补全：输入设置新增开关，默认关闭。开启并应用后，空闲时 Ctrl+Shift+E 切换独立万象英文候选方案，再按返回万象拼音。复用万象英文词典及原有英文方案能力，启用前缀补全，使用英文状态图标。普通 Shift 英文直通保留，不改变默认编程应用行为；不自动把所有 ASCII 输入变成组合输入；未实现云端 AI、跨词预测或默认自动纠错。快捷键与目标应用可能冲突，暂不提供自由重绑定。
- 原生托盘：C++ Win32 非模态圆角菜单，四个原有命令，图标、浅/深色、高亮圆角、屏幕工作区定位、DPI、上下键/Enter/Esc、失焦关闭；高对比度或按住 Ctrl 右键使用原有系统菜单，创建/聚焦失败也回退。自绘菜单无完整 UI Automation 可访问性，显示和焦点实际体验待人工验收。
- 应用规则：运行进程、注册 App Paths、系统目录和手动选择 EXE 提取真实 Windows 图标；图标本地缓存，未找到图标回退通用图标，未枚举所有 UWP/商店应用；规则仍以进程名而非图标/路径匹配。不执行被选程序。
- 测试：新增真实官方模型限速下载、暂停、模拟重启状态恢复、续传、完整哈希验证及 Octagram 加载；Rust 校验导入、声调转换、任务状态，CI 真实应用图标提取与英文候选 IPC 测试，继续 V0.09→V0.10 升级保留数据及原版小狼毫共存。未签名 Windows x64 Beta，源码已提交后需全部 CI 通过才交付，不能将新增测试代码等同于测试通过。


## V0.11 Beta (0.0.11) 候选
基于 V0.10 914d9b8（CI 47384247945 通过），针对实机反馈修复，不删除既有词库、模型下载和原生菜单功能。
- 英文补全：移除 Cree 专属 Ctrl+Shift+E 拦截及 UI 提示。开启并应用后，正常 Shift/语言状态切换进入英文候选，再切回中文；关闭恢复英文直通。复用万象英文方案，在组合为空时切换，保留独立标点、全半角及应用行内预编辑选项。保持逻辑英文状态、应用初始规则及跨应用同步，其他正在组合的会话延后切换。右 Shift 临时英文语义仍由 librime 处理。中文模式的原万象混输候选保留；本版不是自动语言识别或跨词预测。
- 部署：普通应用按钮尝试快速更新 weasel.yaml；只在已有完整部署成功基线且其余源文件与编译产物指纹未变时启用。源文件内容哈希，编译二进制与语法模型使用大小/修改时间，用户学习库、缓存、备份等不参与。首次或词库、方案、快捷键、模型变化、指纹读取失败、快速校验失败时执行完整部署；关于页保留完整重新部署。原生部署互斥及部署结果验证保留，避免反复写入相同配置，同秒保存保证配置时间戳变化。记录耗时；尚无实机提速比例，首次和大型词库变更仍可能慢。非标准自定义配置建议完整部署。
- 图标：运行进程、App Paths 之外，补充 Windows PowerShell 系统路径、开始菜单/桌面快捷方式、卸载注册表、常见安装目录的有界查找，以及可访问的 Windows Terminal 包路径。未找到仍使用通用图标。可重新查找缺失图标，也可编辑现有规则时手动选择同名 EXE 获取图标；规则继续按进程名匹配，图标只在本地读取及缓存。不承诺识别所有便携版、自定义路径或受保护应用。
- 测试：增加左/右 Shift 双向切换、中英候选、应用初始英文、关闭后英文直通的真实 IPC 验证；快速部署命中及实际耗时记录，Windows PowerShell 路径测试；保留官方模型真实续传、加载、安装卸载、V0.10→V0.11 升级及小狼毫共存测试。Windows 原生编译与新增测试结果待 CI；实际桌面输入焦点、预编辑、图标覆盖、提速需实机验证。Windows x64 未签名 Beta，仍需全部 CI 通过才交付。


## V0.12 Beta (0.0.12) 候选
基于 V0.11 aba3350（CI 47393293837 通过）。保留原生 C++ 输入法、万象 Base 18.2.1、Tauri 设置中心、107 条初始短语、专业词库、默认应用规则及用户数据、模型续传功能。
- 英文：原始词库 73,171 条 Tab 数据行，按原始权重选取前 8,000 个不区分大小写的英文单词，加人工整理常用词形成核心层，余下原样进入补充层。构建检查两层并集完整且不交叠，原始字典保留。按实际前缀建有限候选索引，日常词优先并保留精确输入，针对 det/hel/hell/impor 等校正；保留大小写格式化、Shift 正常切换及英文补全默认关闭。新增原始排序/高频优先和仅常用词设置。该策略不是新训练的英文频率语料或自动纠错；单词权重来自上游，Cree 人工优先规则明确独立。
- 中文：23 个有效单字母入口、178 个经真实单字表校对的字/首字母关系；额外常见完整音节及日常词语编码校正，只有实际存在的带调读音进入 cree_priority.dict.yaml，构建时生成独立 Lua 索引。全拼整段输入才启用，最多提升前三个校正词，优先保留真正原候选及显式自定义短语；单字母未进入有界候选池时可补充已验证汉字。完整多字词只重排已有候选，不猜新读音。原词库权重不改，不将排序补丁作为重复导入表；原手动排序滤镜继续在后。声调、双拼、反查、长句未匹配编码不介入。人工校正与用户学习的长期平衡仍需真实使用验证。
- 符号和表情：jia/jiahao → +，jian/jianhao → − / -，cheng/chengyi → ×，chu/chuyi → ÷，jiajianchengchu 集中列出四种和组合候选。kaixin/shangxin 等完整拼音新增一至两个表情或颜文字，原文字保留；shagnxin 作为误输别名尝试支持。新增教程分类及查询，保留原始万象表情功能。
- 词库：保留原个人词库，新增独立导入词库页。支持原有 UTF-8 YAML/TSV/TXT 校验和拼音转换、单独命名、启用/禁用、删除确认、1–5 倍权重调整。原权重保存在元数据中，生效词条按优先级去重并限制权重；本地原子写入同一用户词典和备份，不触碰学习库。单文件导入 4 MiB，最多20个独立词库、累计20000条，导入文件元数据及生效词条不提交 Git。用户需应用部署才生效。词库预览添加实际直接词条计数（128 MiB 以下流式计数，非引用词库总数）、文件用途和样本，原文件可打开。复杂多文件、SCEL、双拼/五笔及更大型词库仍不支持。
- UI：侧栏和页标题“应用规则”改“规则”；键盘焦点在控件内部绘制，Esc 清理侧栏焦点；保留 Tab 可访问性和无必要横滚动条。原生右键菜单加大外层圆角（Win32 椭圆直径40逻辑像素，约20px半径）、高亮圆角、留白；不再因为前台激活被拒绝直接回退，仍保留 Ctrl+右键及高对比度系统菜单。需真实桌面验证。
- 图标：修复 V0.11 路径扫描脚本错误拼接导致的实际不可用；优先已知 Cursor/VS Code/JetBrains/Android Studio/Tencent/PowerShell 路径、Toolbox、快捷方式、安装注册表、Windows Terminal 包及 PATH；扫描失败不影响已找到图标，保留手动同名 EXE、重查及本地缓存。规则显示友好应用名与原进程名，wechat.exe/weixin.exe 各自独立，不根据名称断定具体微信版本。未安装、未发现、受权限限制仍可使用通用图标。
- 部署：保留快速/完整验证机制，完整部署跳过不必要的前置指纹计算。UI显示实际任务阶段（检查、快速/完整部署、验证），原生进度和终态改为同一个不抢焦点的圆角状态窗，停止使用旧 Windows 排队气泡；维护结束、异常退出及成功/失败自动关闭/更新。原生成功为部署器恢复服务的结果，GUI另行核验已编译配置，异常仍以GUI错误为准。无伪造百分比和提速承诺。
- 测试：新增词库两层完整性、中文真实读音、拼音映射、真实 IPC 排序/符号/表情、独立词库启用与权重、图标脚本执行检查。保留 V0.11→V0.12 原地升级、模型实际续传与加载、官方小狼毫共存及原有回归。实机菜单/焦点、系统 DPI、英文学习、中文长句、真实安装路径、通知时序及 Typora 仍需验收。Windows x64 未签名 Beta，CI 全通过才交付，不把新增测试等同于测试通过。

## V0.16 构建修复（首次运行 47515276368）

Ubuntu 预检、Windows IPC、Vue 与 Rust 均通过；原生 Win32 WeaselSetup 编译在 imesetup.cpp:714 因 RRF_SUBKEY_WOW6464KEY / RRF_SUBKEY_WOW6432KEY 未声明失败（C2065）。改用 RegOpenKeyExW + KEY_WOW64_32KEY/64KEY，再用 RegGetValueW 读取默认 REG_SZ，检查缓冲区及关闭句柄；不改 GUID 或降低路径检查。新增实际 MSVC Win32 /Zs 源文件预检，置于 SDK 准备后、Rust 和 Boost 全量编译之前。Windows 安装、升级、共存仍是交付硬门禁。

## V0.16 安装阶段修复（47518746784）

MSVC 源码预检、原生回归、Vue/Rust、x86/x64 完整构建、NSIS 均成功，首次安装约 5 秒失败（通用码 1），无阶段信息，不能确认唯一根因。审查发现安装注册存在性不应依赖进程内 TSF 查询缓存：校验固定 64 位语言配置注册键、两 COM 视图及两 DLL，实际 TSF 激活仍保留在隔离升级测试。注册表改用 RegQueryValueExW，检查 REG_SZ 类型、大小及终止符。安装阶段细分错误码 31–38，原生校验 11–18，记录阶段及子程序返回值；安装/共存/升级失败输出注册与服务诊断。保留未验证安装包内部 artifact 供故障分析，禁止当正式交付，最终四阶段门禁不变。

## V0.16 官方 LTS 模型漂移修复（47520751448）

首次安装、原生注册、配置自测及 IPC 测试成功；真实模型下载在旧固定 382250028 字节校验处拒绝。官方 LTS release 在 2026-12-05 13:01:22 UTC 更新同名资产（382088236 字节，SHA256 09f39924b91a5b5b51dd14da7b0c5af8cc912964020f06200885fd22ee125cd5）。新版从固定官方 GitHub API 获取资产 ID、大小、SHA256，拒绝缺失/不合法元数据；下载与暂停记录绑定版本，检测到官方版本变更才有限重试。保留旧已安装模型原始 pin，记录新校验模型收据，不自动覆盖；本地收据不是数字签名，不防同用户同时篡改模型和收据。旧版未完成的旧命名 partial 不自动删除。模型不打包分发。CI 将三项 Windows 运行验收独立并行，最终 delivery 仍须三项通过。

V0.16 模型修复验证：预检读取实际官方元数据；Rust 测试覆盖缺失摘要、错误大小/URL、收据读写、同版本续传与不同版本重置。安装验收独立以 PowerShell 再计算实际模型大小/SHA256 并归档版本记录。旧命名部分文件在新模型成功安装或用户明确取消之前保留；相同 SHA256/大小时可迁移续传。注意上游 API、网络及下载仍可能失败，故不保证绝对无错误。

## V0.16 覆盖升级修复（47523809592）

已确认 preflight/native/install/coexistence 全部成功，upgrade 在 extract/31 失败；日志中的 SysWow64 路径是旧 R0，未定位实际失败文件。原位升级改为同卷独立目录解压，逐文件检查，先生成卸载器并复制旧模板基线，再停止使用目标目录、重命名旧目录、激活新目录；激活失败尝试恢复旧目录，未进入 DLL 更新或注册阶段。旧程序树保留为恢复副本（包含手动放入的文件），不自动删除；用户 APPDATA 备份及原有注册验证仍保留。只在本次精确父提交和允许的安装器/测试/文档差异下复用 47523809592 已编译产物，固定 SHA256 清单并核对全部 153 文件；手动 workflow_dispatch 走完整编译。安装、升级、共存均重新执行，最终交付不跳过任何门禁。


## V0.18 Beta — 安装体验
基线 33c6ead；不改输入引擎与用户词库逻辑。恢复原生 MUI2 欢迎/完成页，统一白色页面与品牌图；系统 DPI 感知；真实阶段标题与部署阶段不定进度条。V0.17 原位升级保留配置、学习数据与旧程序目录。真实 GUI 截图任务要求捕获实际窗口并记录 DPI、页面文字及哈希，失败不可视为通过。100%、125%、150%、200% 缩放及动画质量仍需实际桌面验证；无虚假进度。签名默认关闭，只有获授权且签名及时间戳有效时才标记签名成功。


### V0.18 metadata preflight
Only the live metadata step receives the short-lived Actions token. HTTP redirects are rejected. Retryable network failures, 5xx and rate limits use a bounded retry budget, honoring Retry-After and reset headers; permanent failures or a reset beyond the budget fail closed. Offline tests cover credentials, rate limits, redirect rejection and unchanged asset integrity. No model checksum or source check is skipped.


### V0.18 installer UI follow-up
The first interactive run captured the fresh welcome, license, extract, configure, deploy, verify, finish and duplicate refusal windows. It failed clicking a fixed ID on the refusal dialog. The automation now distinguishes wizard navigation from modal confirmation; requires a unique visible enabled confirmation control in the matching dialog, uses its actual control ID, re-resolves after capture, and logs controls on failure. The original exit code 2, interactive upgrade, uninstall and screenshot gates remain mandatory. No production installer or payload change.


### V0.18 UI isolation / uninstall synchronization
The fixed confirmation handler worked: the actual refusal button was ID 2, caption OK. The subsequent old-version installation returned 2 after waiting only for the default NSIS uninstaller launcher. NSIS documents its temporary self-copy and the `_?=` option (https://nsis.sourceforge.io/Docs/Chapter3.html and https://nsis.sourceforge.io/When_I_use_ExecWait_uninstaller.exe_it_doesn%27t_wait_for_the_uninstaller%3F). Reuse the existing smoke-test raw ProcessStartInfo contract: copy uninstaller outside INSTDIR, pass `/S _?=<directory>` last and unquoted, wait for actual exit, assert cleanup in both registry views plus TSF/DLL/process/program-directory state, and verify user marker hash. Run fresh and upgrade interactive UI scenarios on independent Windows matrix runners with fail-fast false; both remain required for delivery. Upgrade starts from a verified V0.17 artifact, never downgrades a just-uninstalled V0.18. No cleanup bypass or production payload modification. Real Windows execution is still required.
