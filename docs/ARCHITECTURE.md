# 架构 V0.02

原生运行链路：Windows TSF/IMM (`weasel/WeaselTSF`, `WeaselIME`) → IPC → `WeaselServer` → `RimeWithWeasel` → librime + Lua/octagram 插件 → 万象词库和方案。候选界面仍由 `WeaselUI` 渲染；本版通过原生共享 YAML 调整默认外观，不引入 WebView 到按键链路。

构建链路：`wanxiang/` + `presets/` + 上游预览资源 → `scripts/stage_data.py` → `weasel/output/cree-data/` → `output/install.nsi` 递归打包。三份 patch 的键写入共享 YAML 而不是向用户目录投放 .custom 文件；布局仅覆盖预设指定的键，其他上游默认键保留。原始配置、JSON、词条追加文件不动；原版万象发行包仍可重建数据。

`weasel/` 保持上游目录，`wanxiang-source/` 供后续修改，`legacy-v0.01/` 为完整旧管理器。下一版需要平台边界：Windows TSF 注册、服务、IPC、注册表、日志和用户目录独立标识；未来 Squirrel 平台适配。Tauri 设置端作为辅助，与输入法进程解耦。当前所有旧标识未完全隔离，不能并行安装。

## V0.04 候选
品牌图标独立生成，中文/英文 ICO 不改；Tauri 设置中心作为同一 NSIS 安装包组件，原生 C++ 继续独立运行。新工作流运行 Vue typecheck/build、Rust tests/build、安装后 Rust read_status 自检及原生安装卸载、共存测试。未获得新 CI 结果，不声称通过。交互式 WebView2/桌面、托盘打开、配置实际生效、Typora 仍需人工验收；依赖锁文件尚未生成。升级暂不支持覆盖，先备份、卸载旧 Cree 并安装新版。用户无需本地编译。
