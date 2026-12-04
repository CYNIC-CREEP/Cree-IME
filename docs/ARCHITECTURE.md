# 架构 V0.02

原生运行链路：Windows TSF/IMM (`weasel/WeaselTSF`, `WeaselIME`) → IPC → `WeaselServer` → `RimeWithWeasel` → librime + Lua/octagram 插件 → 万象词库和方案。候选界面仍由 `WeaselUI` 渲染；本版通过原生共享 YAML 调整默认外观，不引入 WebView 到按键链路。

构建链路：`wanxiang/` + `presets/` + 上游预览资源 → `scripts/stage_data.py` → `weasel/output/cree-data/` → `output/install.nsi` 递归打包。三份 patch 的键写入共享 YAML 而不是向用户目录投放 .custom 文件；布局仅覆盖预设指定的键，其他上游默认键保留。原始配置、JSON、词条追加文件不动；原版万象发行包仍可重建数据。

`weasel/` 保持上游目录，`wanxiang-source/` 供后续修改，`legacy-v0.01/` 为完整旧管理器。下一版需要平台边界：Windows TSF 注册、服务、IPC、注册表、日志和用户目录独立标识；未来 Squirrel 平台适配。Tauri 设置端作为辅助，与输入法进程解耦。当前所有旧标识未完全隔离，不能并行安装。
