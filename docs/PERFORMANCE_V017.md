## V0.17 Beta
基线：V0.16 b26589b / CI 47526878176 六项成功。保持 librime、万象、TSF 标识和 IPC 数据布局。
- 移除每条消息同步 FlushFileBuffers，锁内快照回复、锁外写入；正常断开释放管道句柄，校验读写大小。TSF 测试按键匹配键、上下文和扫描标志；Deactivate 断开连接；未知按键避免 IPC；候选 UI 注册结束成对、修复 BSTR 所有权；Lua 缓存已收集候选键，跳过完全相同的光标提示位置更新。
- CREE_IME_PERF=1 为默认关闭的进程级诊断（新进程启动前设置），只输出阶段与微秒耗时到本地调试器，不记录输入内容或上传。正常关闭时不计时。
- 新增 10000 次合成按键、1000 次内部 Shift 切换、长句及模型开关对照、P50/P95/P99/最大耗时及超过50ms次数、资源快照。增加双客户端未读回包隔离测试。合成 IPC 不等同真实系统输入法切换，不能证明长期无泄漏；连接后的同步 ReadFile/WriteFile 仍可能阻塞。未认定桌面卡顿唯一根因。
- 侧栏版本自动同步，颜色框圆润无黑线、词库按钮底部留白、托盘首项改名。英文补全此前已默认关闭，新增真实初装验证及升级显式开启保留检查；不重置已有设置。
- NSIS 保留实际原生进度，简化图标背景、字体和自定义完成页；保留 V0.16 安全暂存升级、旧目录恢复与配置备份。仍非全自定义安装器；未签名 Beta 仍可能触发 SmartScreen。
- 本地 GCC 与 Clang 各执行 9 项按键身份和 8 项回复快照断言，4 个源文件 Git blob 哈希一致；Windows 原生、Vue/Rust/Lua、NSIS 与运行验收待 CI。六项全部成功才交付。

上游： https://github.com/rime/weasel/issues/1878 ; https://github.com/rime/weasel/issues/1417 ; https://github.com/rime/weasel/issues/1039 ; https://github.com/rime/weasel/issues/1790 ; https://github.com/rime/weasel/issues/1940 。
实机矩阵：微软拼音与 Cree 分别测试任务栏、Ctrl+Shift（若系统配置）、Win+Space；冷启动、升级后、焦点交替、长时间运行；记事本、Typora、Edge、VS Code、终端。记录首次成功率与可见延迟，不采集文字。进程启动前设置 CREE_IME_PERF=1，以本地调试器采集 CreePerf phase/duration_us；已运行进程不生效，不带变量启动即关闭。资源快照不能证明长期无泄漏。
