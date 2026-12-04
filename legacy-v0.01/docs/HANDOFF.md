# Handoff — V0.01

本版完成独立管理器工程基础与离线 Vue 预览，不含原生输入法 fork。全部历史文档保留在 `docs/history/`，所有 presets 按字节保留。以用户本轮 V0.01 要求为准，旧文档中关于 V0.1 一次性部署等建议不生效。

当前基线 Weasel 0.17.4、万象 Base v18.2.1（历史记录，不是本次实机检测）。原 `phrases.json` 107 条，9 组；17 进程初始模式 11 英文/6 中文；3 YAML；2 ICO 原件（各 8 分辨率）；4 公式环境。原始数据既有预期输出也有 Rime 序列化，禁止混淆。没有实际本机完整用户目录、上游完整字典/Lua、模型、用户库或真实运行日志。

先让用户直接打开离线 HTML 并验收页面。用户同意后，分步核对 `node -v`、`npm -v`、`git --version`，再安装依赖和运行 Vue dev；成功后再核对 Rust/Visual Studio C++ Build Tools/WebView2，实际运行 Tauri，生成 package-lock.json、Cargo.lock，提交版本控制。不要同时引导多项环境安装。

下一版建议 V0.02 完成 Windows 构建闭环及实际只读检测。若用户先反馈视觉问题，以反馈为准。真实目录读取先确认路径和隐私范围；绝对不覆盖 Rime。建立独立测试环境再接入 Weasel/万象源码。所有问题及实测见 KNOWN_ISSUES.md 和 TESTING.md。继续在 ChatGPT/Work/Codex 时提供整个 ZIP 或仓库，阅读 AGENTS.md 后从现有工程迭代。
