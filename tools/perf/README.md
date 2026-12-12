# Cree IME 输入延迟采集

解压到可写目录，双击 **Run-Cree-Perf-Audit.cmd**。无需管理员、Python 或 npm。脚本用 Windows PowerShell 5.1 和系统自带的 .NET。若系统策略阻止脚本，先核验来源和内容并遵循本机策略。

1. 保持采集窗口打开。在窗口里按 **1** 标记正常，回到平时打字的软件，按平常速度输入。尽量让目标软件在前台至少 30 秒。
2. 变卡时按 **2**，立即返回相同软件。至少保留 30 秒，留意停键后是否还在补字。若刚开始就卡，直接按 2。不要为了取样先重启。
3. 只有自己确实需要时，先完成或取消组合，保存工作，再从设置的关于页手动重启服务。按 **3** 后回到同一应用，用相同节奏复测。工具不会触发重启。
4. 回到采集窗口按 **Q** 结束。输出在脚本旁边的 Cree-Perf 时间戳目录。要分享时先查看内容，只需分享该目录。不会自动上传。

默认每 5 秒采样，25 小时自动结束，可以随时退出。若资源管理器、微信等仍持有旧 DLL，请先保存这组数据。另一次测试前自行保存并重新打开相关应用，或重新登录系统。核查更新后的进程是否加载了当前 DLL。

## 可选参数

在解压目录打开终端。用任务管理器的详细信息找到目标进程号。多进程浏览器可先使用默认的前台窗口检测，或指定实际加载输入法的进程。

```powershell
.\Run-Cree-Perf-Audit.cmd -HostPid 1234 -Interval 5 -Seconds 90000 -GPU
```

- 默认只标为 unmarked。可用 -Phase normal、-Phase lag 或 -Phase after 指定起始标记。-NoPrompt 禁用交互，适合限时采集。-OutputDirectory 可以指定已有的可写目录。
- 默认不启动 GPU 计数器查询。-GPU 每分钟尝试一次本机会话内目标进程的专用与共享 GPU 字节数。驱动或权限不支持时留空。
- 时间为 UTC，间隔为单调时钟。按进程号和启动时间区分实例。前台切到终端时会短暂采到终端，多窗口进程也可能没有加载输入法。进程号固定时请确认进程没有退出。

## 读数

- environment.json 包含初始安装版本、系统版本、采样周期、直方图区间和 x64/x86 两份 DLL 的磁盘 SHA256 对照结果。marks.csv 记录手工标记。资源表不包含进程名、用户名、路径、文档、标题、文字、按键值或候选内容。时间、进程号、输入活动频率仍可能涉及隐私。
- resources.csv 记录服务、设置端和当前或指定宿主。cpu_delta_ms 为采样期间各核合计的进程 CPU 毫秒，可除以 delta_ms 得到单核占用比例。private_bytes 是私有提交量，working_set 是驻留量。空值、unknown、unavailable 表示无法确认。GDI 或 USER 读数为零时同样留空以避免误判。总句柄、GDI、USER 和 GPU 字节数均不能证明 Section 数量。
- matching-header 表示已观察到的 Cree 模块的 PE 机器类型、时间戳、映像大小、校验和与系统目录副本一致。stale-header 表示有差异。not-observed 表示本次枚举未观察到模块。它们都不能替代内存全量哈希或证明已激活。每个宿主约每分钟或重新标记时刷新。
- V0.34 或未加载新版的进程通常显示 FileNotFoundException，表示没有统计映射。V0.35 的每个进程使用固定 5,632 字节的会话本地共享统计页，退出即释放。页内只有累计计数和直方图。没有逐事件文件写入，没有环形队列覆盖。native 为 ok 才能解释统计。权限、映射失败或进程退出时可能缺样。
- sessions、connections、workers 为当前数量，带 peak 的为进程生命周期峰值。eof_reclaimed 是异常断开后回收的会话数，engine_destroyed 表示引擎明确返回销毁成功。pending 为等待执行的响应编辑请求。abandoned 含被拒绝后释放的请求，不能与 rejected 相加。frames 是成功发布次数，commits 是成功写入的提交次数。计算速率时请取同进程相邻样本的差值并除以实际间隔。
- phases.csv 只在两次采集中有同一统计页且存在事件时生成。每一行是相邻样本间的分布。上界以微秒表示，process_max_us 是整个进程累计最大值。超过 500 毫秒的分位显示 >500000。bins 的顺序见 environment.json，最后一格包括高于最大边界的样本。跨阶段、长时间离开前台或换进程的区间应分开看。计数器按项原子更新，边界附近可能相差一次事件。
- queue_first 和 queue_latest 分别测首次排队和最近合并快照到执行的时间。server_read_including_idle 包含等待下一条命令的空闲时间。lock_wait 和 lock_hold 分离等待及持锁。engine_key 包含引擎内部脚本，respond 含候选取回与响应生成。key_to_commit 与 key_to_frame 只对具有同一编辑请求时间标记的操作计时，未覆盖独立异步重定位、宿主管理候选界面及物理显示。阶段有嵌套，不能相加。

## 需要进一步核查图形资源时

先用 [Process Explorer](https://learn.microsoft.com/sysinternals/downloads/process-explorer) 选中对应进程，在下方面板的 Handles 模式按 Type 排序。相同循环点比较 Section 数量，单独记录，不需要复制对象名称。Section 也可能来自普通文件映射。

仅在可控测试环境中，按需用 [Windows Performance Recorder](https://learn.microsoft.com/windows-hardware/test/wpt/) 进行短时采集。先关闭敏感文档，使用固定合成文本，选择 CPU Usage 和需要的 GPU Activity 或 Handle Usage。开始记录，复现 10 至 20 秒后立即停止，存到受控目录。若已有他人的记录会话，请勿中断。在 WPA 按进程、线程、调用栈查看 CPU 采样、等待和句柄类型。需要显卡调度细节时可另用 [GPUView](https://learn.microsoft.com/windows-hardware/drivers/display/using-gpuview)。ETL 可能含进程、路径、命令行、文件和其他敏感数据，不属于普通采集包，请勿直接上传。
