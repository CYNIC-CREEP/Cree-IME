# 架构 V0.02

原生运行链路：Windows TSF/IMM (`weasel/WeaselTSF`, `WeaselIME`) → IPC → `WeaselServer` → `RimeWithWeasel` → librime + Lua/octagram 插件 → 万象词库和方案。候选界面仍由 `WeaselUI` 渲染；本版通过原生共享 YAML 调整默认外观，不引入 WebView 到按键链路。

构建链路：`wanxiang/` + `presets/` + 上游预览资源 → `scripts/stage_data.py` → `weasel/output/cree-data/` → `output/install.nsi` 递归打包。三份 patch 的键写入共享 YAML 而不是向用户目录投放 .custom 文件；布局仅覆盖预设指定的键，其他上游默认键保留。原始配置、JSON、词条追加文件不动；原版万象发行包仍可重建数据。

`weasel/` 保持上游目录，`wanxiang-source/` 供后续修改，`legacy-v0.01/` 为完整旧管理器。下一版需要平台边界：Windows TSF 注册、服务、IPC、注册表、日志和用户目录独立标识；未来 Squirrel 平台适配。Tauri 设置端作为辅助，与输入法进程解耦。当前所有旧标识未完全隔离，不能并行安装。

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
