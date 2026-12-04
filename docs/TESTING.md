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
