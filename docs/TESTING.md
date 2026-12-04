# 测试 V0.02

环境：Linux 容器，Python 3.13、ruamel.yaml 0.18.17。未具备 Windows/MSVC、NSIS、librime 插件运行环境。

实际执行 `python scripts/stage_data.py`，生成 120 个数据文件（另有 manifest），追加 107 条词条。`python tests/test_stage.py`：7/7 通过。覆盖 manifest 完整性、Lua/字典/OpenCC 字节比对、词条与 JSON/原上游记录、三份配置键/17 规则/6 候选、方案及词库引用、图标与 C++ 文本及安装器安全限制静态检查。测试源码在 tests/。

这些是静态/资源生成测试，不能证明 C++ 编译、NSIS 编译、插件可用、部署成功或 Windows 输入正确。全部 Windows 回归 T01–T16 仍待执行，参见 `history/original-handoff/docs/03_已知问题与验收测试.md`。先验证原生 SDK，再使用干净 VM 进行新装、部署、图标、107 条词条、Typora、万象工具、模型、卸载及 DPI 测试；绝不在生产系统试装。

### CI 迁移候选
本地重新执行发行数据静态测试，工作流仅做 YAML 静态解析。Windows Actions、依赖下载、MSBuild、运行时测试尚未执行。详见 CI.md。

## V0.03
历史 VM 候选：8/8 静态测试、MSVC/NSIS、安装部署、服务启停、双架构注销、用户词库保留、错误路径防护、官方 Weasel 0.17.4 共存均通过云端运行 47290993255 和 47293054502。新 Beta 测试脚本采用普通 /S 参数而非 VM 标志，并增加重复安装拒绝；清洁和共存两项必须实际通过才发布最终 artifact。交互式安装界面、Win+Space 切换、打字、Typora、应用规则和用户真实场景尚未实测。新 Beta 结果待查。

## V0.04 候选
品牌图标独立生成，中文/英文 ICO 不改；Tauri 设置中心作为同一 NSIS 安装包组件，原生 C++ 继续独立运行。新工作流运行 Vue typecheck/build、Rust tests/build、安装后 Rust read_status 自检及原生安装卸载、共存测试。未获得新 CI 结果，不声称通过。交互式 WebView2/桌面、托盘打开、配置实际生效、Typora 仍需人工验收；依赖锁文件尚未生成。升级暂不支持覆盖，先备份、卸载旧 Cree 并安装新版。用户无需本地编译。
