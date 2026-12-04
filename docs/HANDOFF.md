# 交接 V0.02

收到 73,442,438 字节的 `Cree-IME-Source.zip`（3804 个 ZIP 条目，199,324,290 字节解压总量），三个顶层目录 `weasel`, `wanxiang-source`, `wanxiang`，ZIP CRC 无错误；独立 Base ZIP 和原始交接 ZIP 同样通过 CRC。源文件没有 .git；版本身份依据用户原克隆日志和源码内部版本，不能在快照中验证提交签名。独立 Base 与上传 `wanxiang` 的运行时文件逐字节一致；两张示例 JPG 的路径在 Windows tar 包中有编码差异，使用独立官方 ZIP 的正确名称作为 Base，未重命名万象源码快照中的其他乱码路径。

源码改动列表/前后 SHA256：`native-changes.json`、`native-file-hashes.json`。实际生成共享数据 `weasel/output/cree-data/`，包含 120 个受哈希保护文件与 manifest；107 自定义词条全部追加，保留 4 上游示例。尚未做 Windows 编译。原始项目交接包全部存于 `docs/history/original-handoff/`，旧管理器全量存 `legacy-v0.01/`。

下一步：先把完整 ZIP 解压到新的目录，安全执行 Python 构建数据验证；再检查 VS2022/MSBuild、Boost、SDK、NSIS。用户本地原 `D:\Cree-IME` Git 仓库及生产 Rime 继续保留。没有任何生产环境修改。未来可用前后哈希和差异把变更移植到 cree-ime Git 分支，不要删除 .git 或用快照替换整个仓库。

### GitHub CI 迁移候选
首次 Git 快照添加 Windows 自动构建、固定 SDK 下载和产物验证；修正 build.bat 错误退出码。先私有仓库、只编译不安装。详见 CI.md。待仓库创建、推送和首次 CI；尚未原生编译或发布。

## V0.03 Beta 交接
VM 候选提交 e835e44 已通过两项运行 47290993255 / 47293054502。用户双击 VM 版出现预期的 /CREE-TEST 拦截，现转普通 Beta 安装入口。新 CI 必须完成两阶段测试，最终 artifact 名为 Cree IME V0.03；待运行结果，不要让用户手动传参或搭建编译环境。后续优先实际中文输入、107 词条和 Typora 验收，极简设置中心后续开发。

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
