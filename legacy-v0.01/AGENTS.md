# Cree IME 开发约束

1. 当前产品 V0.01 / 工具 0.0.1。每次正式交付按 0.01 的整数序号递增；V0.99→V1.00。同步 package.json、Cargo.toml、tauri.conf.json、catalog.ts 和文档，不用浮点计算。ZIP 命名 `Cree IME Vx.xx.zip`。
2. 技术栈已锁定 Tauri 2/Vue 3/TS/Vite/Pinia/CSS/Tailwind/Rust，原生 Windows Weasel C++、macOS Squirrel、引擎 librime、方案万象 Base、Lua/YAML/JSON。管理端不在输入热路径，不与 IME 运行生命周期耦合。
3. `presets/` 是真实交接基线，保留 107 条编码/预期输出/权重/序列化、17 规则、2 ICO、3 YAML；追加片段不是完整字典。编辑前先保存基线并明确用户要求。默认 6 候选来自上游，不抢占 7–0。不要改掉间隔号或四个分隔符。新增搜索别名只作索引。
4. 禁止未经确认读私人数据、写入生产 Rime、注册实验 IME、替换 DLL、删除 build 或启动/停止服务。V0.01 无生产环境访问；只读内置资源。未来先差异、验证、确认、备份、事务、部署及回滚。无假成功按钮、无虚假状态。
5. 禁止把 .gram、*.userdb、私人词库、真实安装标识、密钥、缓存提交到 Git。正式发版前审查授权。源码接入必须固定上游 commit，记录许可证和子模块。不要盲目把源码目录嵌套提交。
6. UI 保持浅色默认、深/系统主题、极简、可折叠、自适应、柔和阴影。动画和输入法本体解耦。实际功能与只读预设/规划状态明确区分。不要新增无效控件。保持键盘可访问性及减少动画偏好。
7. 组件/服务/平台职责拆分；避免大型单文件。预设派生数据由 `scripts/sync-data.mjs` 生成，勿手工维护重复值。浏览器离线预览必须复用 Vue 组件；Pinia 与原生适配需单独测试。
8. 每次更新先读 docs/HANDOFF.md、KNOWN_ISSUES.md、TESTING.md 和历史资料。记录真实测试结果、未测项及限制，勿把静态检查当编译，勿把浏览器测试当 Windows IME 测试。保留上版功能。更新 README、CHANGELOG、架构、路线、问题与交接。首次依赖/环境安装报错排查一步一步进行。
