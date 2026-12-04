# Cree IME V0.08 Beta 候选

Windows 原生输入法与同包设置中心。重点：全局视觉重构、专业术语、个人词库及可校验的万象 LTS 语法模型。安装包本体保持轻量，模型独立下载。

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

---
## 历史记录

# Cree IME V0.07 Beta 候选

基于 Weasel、librime 与万象 Base 的 Windows 原生输入法，Tauri 2 + Vue 3 + Rust 设置中心同包分发。V0.06 已通过构建与用户体验。V0.07 核心是 TSF、IPC、焦点与重连稳定性；最终安装器必须通过全部 CI 后才交付。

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

---
## 历史记录

# Cree IME V0.06 Beta 候选

Windows 原生输入法与同包 Tauri 设置中心，升级采用备份、旧版卸载、残留检查及重新注册。V0.05 已成功构建并实机安装。V0.06 仅在全部 CI 通过后下载最终 artifact `Cree IME V0.06`，不要下载 staging。见 [安装说明](docs/INSTALL_BETA.md)。

## V0.06 Beta (0.0.6) 候选
- V0.05 最终构建 47310995658 已成功，用户已实际打开 V0.05 设置。V0.06 尚待新 CI。
- 配置部署 IPC 传回明确成功/失败结果；维护通知改为“正在修改配置中”，成功为“配置已更新”，失败单独提示。GUI 成功提示 2.2 秒自动消失，Windows 系统通知时长由系统控制。配置保存与部署区分，不把保存当成部署成功。设置端对实际 build YAML 中受管理字段进行匹配检查。
- 关于页取消“更多维护”标题和折叠，所有入口保留；列表与滚动条紧凑。应用规则支持按运行进程选择、原生 EXE 文件选择、手动输入、搜索、删除、重复名称提示；只匹配文件名，支持 Notepad++ 等带加号的进程。进程列表暂使用通用图标，真实应用图标待实现。
- 短语支持删除、按条目指定/新增分类、同码提示、权重说明；分类保存为真实字典行前的注释，原词条/编码/转义不变。删除及编辑自动备份，仍需部署；同编码不同输出合法。
- 教程将日期等备选编码独立复制，半角标点反引号候选增加第 3 项“·”，保留原始前两项和反查识别规则、原 zzdot/jiangehao 编码。修改通过 stage 脚本覆盖发行数据，原始万象包不变。
- 外观新增候选字体、字号、圆角配置与示意预览，不改默认主题。
- NSIS 接受 V0.05 升级，继续保护用户数据；复用旧版本安装包仅用于升级测试，新版完整编译。升级测试保留自定义 YAML 的原字节，验证部署后的符号表与设置。新增安装后后端配置写入、真实部署、删除测试及 Rust 单元测试。CI 通过才交付最终 artifact。
- 未实现自绘右键菜单、真实应用图标、完整升级回滚、Typora 与焦点状态 Bug 修复。实际按键反查、中文输入、通知样式/持续时长、文件选择器、窗口预览仍需 Windows 桌面体验；自动测试仅检查配置及部署，不等价于人工打字。依赖锁文件未固定。

---
## 历史记录

# Cree IME V0.05 Beta 候选

基于 Weasel 0.17.4 / librime 1.13.1 / Wanxiang Base 18.2.1 的原生 Windows 输入法。Tauri 2 + Vue 3 + Rust 设置中心与 C++ 输入法由同一安装器分发；关闭设置不会停止输入法。

当前版本重点：安全自动升级、独立品牌图标、精简菜单、可编辑规则和短语、教程及桌面设置快捷方式。**新构建完成且全部检查通过后**，从 Actions 下载最终 artifact `Cree IME V0.05`，不要安装 staging 或 compile-only。详见 [安装说明](docs/INSTALL_BETA.md)。未签名测试版，Windows 10/11 x64，GUI 需要 WebView2。

## V0.05 Beta 候选
- V0.04 的云端构建/安装/卸载/共存检查已通过（47300809599），用户已打开设置 GUI；仍反馈品牌显示为「中」。
- 品牌图标单独注册为安装目录中的版本化 CreeBrand-v005.ico；托盘服务固定品牌，中文/英文状态图标不改。实际 Windows Shell 缓存更新仍需验证。
- 两套原生菜单缩为打开 Cree IME、重新部署、用户文件夹、退出；词典、同步、程序/日志目录及重启入口移至 GUI 关于页的维护折叠区。菜单圆角及主题一致的自绘弹窗尚未实现，暂由系统渲染。
- 新增应用规则与短语的添加、编辑，修改真实用户配置/字典，保存前备份，应用部署才生效；只支持默认 Cree 用户目录。词典编辑为 Rime 原始文本，不是动态用户词频词库；保留未修改条目及原始转义。完整交互输入验收待做。
- 教程支持输出、编码、类别查询，含默认间隔号 zzdot / jiangehao、日期、计算器、Unicode、统计等；命令依据随附万象说明，需实际方案验证。设置窗口显示 Beta，搜索框用圆角焦点状态替代内部方形边框。
- 桌面安装固定 Cree IME.lnk（设置入口，不复制安装器），同名替换，卸载移除。
- 安装器识别 V0.03/V0.04 的已知安装路径，自动备份默认 Cree 用户目录、调用旧版卸载器，再检查残留并安装新版。重复安装/未知版本/残留仍拒绝；本次 CI 实际测试 V0.04→V0.05。备份位于 %LOCALAPPDATA%\CreeIME-backups。未实现事务式自动回滚；失败后保留数据，可能需要重启或重装旧版。
- 新 CI 运行尚未验证。保留 107 条内置短语、17 条默认规则及全部既有资源；实际 GUI、图标、输入、Typora 未宣称已修复。

---
## 历史 README（以下旧状态仅供追溯）

# Cree IME V0.04 Beta 候选

V0.03 已通过云端编译、安装卸载及与官方小狼毫共存测试（47294183982），用户已实际安装并看到独立 Cree IME 输入法。V0.04 单独替换系统品牌图标（Cree 字样），保留中文「中」和英文「>_」状态图标；新增内置设置中心（Tauri 2 + Vue 3 + TypeScript + Pinia + Rust），原生输入法继续采用 C++/librime。

设置中心与输入法同一个 NSIS 安装包，托盘“输入法设定”或开始菜单 Settings 打开，原生设置仍可通过 Classic Settings 打开。关闭设置中心不影响输入。真实功能：候选栏横竖排列与候选数量设置（仅默认 Cree 用户目录，保存原文件备份，手动应用部署）、107 条短语搜索复制、应用规则只读、设置界面深浅主题。未实现完整词库编辑、升级迁移、Typora 修复。浏览器预览只读。

V0.04 尚待云端验证。通过 CI 两阶段测试后从最终 artifact Cree IME V0.04 下载；先备份并正常卸载 V0.03（保留用户目录），再双击新版安装器。Windows 10/11 x64；设置界面需要 WebView2 Runtime，输入本体不依赖它。未签名，不是稳定版。见 [安装说明](docs/INSTALL_BETA.md)。
 
## 开发
Python: pip install -r requirements-build.txt; python scripts/make_brand_icon.py; python scripts/stage_data.py; python tests/test_stage.py.
GUI: cd settings; npm install; npm run dev（浏览器预览）；npm run build; cd src-tauri; cargo test --release --features custom-protocol; cargo build --release --features custom-protocol（Windows MSVC）。
云端工作流负责整合二进制与 NSIS，用户无需这些环境。依赖清单已提供，npm/Cargo 锁文件尚未固定，首次 CI 后应补齐。
 
---
## 历史记录
# Cree IME V0.03 Beta

基于 Weasel 0.17.4、librime 1.13.1 和 Wanxiang Base 18.2.1 的原生 Windows 输入法。V0.03 VM 候选提交 e835e44 已通过 Windows 编译、安装卸载（47290993255）与官方小狼毫共存（47293054502）测试。本次改为普通双击安装的 Beta 候选，去除 VM 专用参数要求，保留独立注册、固定安装目录、重复安装拦截和卸载路径检查。新安装包必须重新通过云端测试后才能交付。实际桌面输入、Typora、多行公式、焦点图标、语法模型以及非同一管理员账户的安装情形尚未验证。不是稳定版。

普通用户无需本地编译；从成功的 GitHub Actions 下载名为 `Cree IME V0.03` 的最终产物，解压后双击 `Cree-IME-V0.03-Setup.exe`。参见 [安装说明](docs/INSTALL_BETA.md)。不下载 staging 或 compile-only 产物。源码保留原有词库、107 词条、17 规则和主题。仓库保持私有，软件未签名。

---

## 历史 V0.02 记录（不作为当前安装说明）

# Cree IME V0.02

基于 Weasel 0.17.4（用户克隆日志 commit 9cc96e20dc71b80876b12f689bb5863c76c2a7ed）与 Wanxiang Base v18.2.1 的 Windows 原生输入法实验源码。librime 子模块为 1.13.1（1c23358157934bd6e6d6981f0c0164f05393b497）。本版本首次直接修改 C++、资源及 NSIS 安装构建链路，不是独立管理器。

**未编译 Windows DLL/EXE、未注册输入法、未安装到现有系统。不得在生产环境运行本树的任何安装、部署、服务程序。** TSF GUID、IPC、注册表、用户目录等仍沿用小狼毫；隔离尚未完成。安装器源码有额外限制，但不能证明物理机安全。仅未来在全新可丢弃 Windows VM 中验证。

## 目录
- `weasel/`：实际修改后的 C++ 源码及全部上传子模块；`output/cree-data/` 是本轮实际生成的共享数据，`output/data/` 保留原上游资源。
- `wanxiang/`：原版官方 Base 发行包；`wanxiang-source/`：原版源码。
- `presets/`：原始交接配置、107 条词条、图标。
- `scripts/stage_data.py`：从版本固定的本地 Base 合成共享默认文件，不触碰用户目录；`tests/test_stage.py`：静态集成验证。
- `legacy-v0.01/`：完整旧管理端源码与 HTML，保留旧版本功能，不参与输入链路，不是新设置中心。
- `docs/`：测试、已知问题、交接记录、原始文档与文件哈希。

## 首次验证（安全，不安装）
解压到一个新目录，例如 `D:\Cree-IME-V0.02`，不要覆盖原 Git 仓库。进入包含 README.md 的目录：

```powershell
python --version
python -m pip install -r requirements-build.txt
python scripts/stage_data.py
python tests/test_stage.py
```

第二条仅安装 Python 构建依赖；最后两条只访问工程目录。已生成的 `weasel/output/cree-data` 可以直接检查。脚本必须拒绝非本项目或未标记的目标目录；生成内容属于构建产物，不需提交 Git。

## Windows 构建（后续逐步配置，未在本环境执行）
需要 Visual Studio 2022 C++ 桌面开发、ATL/MFC、Windows SDK、Boost 1.84.0、MSBuild、NSIS、Python 和包含 Lua + octagram 的配套 librime SDK（x86/x64）。官方 0.17.4 CI 使用预编译 SDK；其原生 librime 子模块并不包含这些插件源码。需确认 SDK 版本、插件 API 和二进制校验值，不直接执行不固定版本的 `get-rime.ps1`。上游脚本的下载成功不代表万象 18.2.1 可用。

在工具链与 SDK 验证完成后，使用 `weasel/env.vs2022.bat` 作为 `env.bat` 模板，按实际路径设置 `BOOST_ROOT`，通过 VS Developer Command Prompt 进入 `weasel/`，依次运行 `build.bat boost`、`build.bat weasel`；最后在干净 VM 确认 DLL 与插件后才考虑 `build.bat installer`（预期输出 `output/archives/Cree-IME-V0.02-VM-test.exe`）。不运行 `build.bat all`，本版阻止裸 librime 构建，`xbuild.bat` 暂停使用；原始 build 流程不是已验证结果。NSIS 构建若缺少 SDK、Win32 资源等须补齐，不应绕过检查。

语法模型 `wanxiang-lts-zh-hans.gram` 没有随上传包提供。模型版本、哈希及加载结果必须另行确认后再增加；本版不会自动联网下载，不承诺语法模型效果。

## 版本与许可
产品展示 V0.02，项目版本映射 0.0.2。上游 C++ 原生 ABI/文件内部版本沿用 0.17.4；NSIS 安装器展示 V0.02、资源版本 0.0.2.0。旧管理器仍为 0.0.1。保留 Weasel GPL 许可证与万象 CC BY 4.0 许可证、第三方声明和原始作者信息。正式发布前仍须逐项核查资源/词库/模型授权与完整源码对应关系；本版没有选定新的总括许可证。

## 云端构建迁移候选（仍为 V0.02）
参见 [CI 说明](docs/CI.md)。本快照提供 Windows GitHub Actions 首次编译流程；尚未在 GitHub 执行，不产生可安装发行版。原本地构建说明仅供维护者参考，普通用户不需配置 C++ 环境。
