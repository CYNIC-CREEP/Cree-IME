# Cree IME V0.08 Beta

仅下载通过全部 CI 的最终 artifact Cree IME V0.08。Windows 10/11 x64，未签名 Beta；设置需要 WebView2。

安装前切换到其他输入法、关闭 Cree 设置及相关应用，建议备份 %APPDATA%\CreeIME。双击 Cree-IME-V0.08-Setup.exe，支持已知 V0.03–V0.07 默认路径升级；自动备份在 %LOCALAPPDATA%\CreeIME-backups。尚无完整自动回滚。

词库页可选择输入学习、导入个人词汇、下载或导入官方 LTS 模型。模型约 382 MB，独立于安装器；下载后按应用部署，需要时开启上下文调频，再部署。若官方滚动资产与固定 SHA 不同，不安装。个人词库示例：你好[TAB]nǐ hǎo[TAB]100；修改后应用部署。保留原来的词库和短语，不覆盖已有用户数据。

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
