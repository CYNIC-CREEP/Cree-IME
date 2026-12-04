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
