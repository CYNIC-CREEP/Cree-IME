# V0.19 Beta 开发与验收记录

基线：V0.18 262b262c384708d4c87d63b36adfa040da1d4324。沿用原有 C++/Rime/TSF 与 Tauri 架构。

## 调研依据
- [Microsoft GetTextExt](https://learn.microsoft.com/windows/win32/api/msctf/nf-msctf-itfcontextview-gettextext)：布局未就绪、不可见文字、屏幕坐标；不得把零矩形作为可靠定位。
- [Weasel 上游](https://github.com/rime/weasel)：原生 UI、候选定位、DPI 路径。
- [librime ASCII composer](https://github.com/rime/librime/blob/master/src/rime/gear/ascii_composer.cc)：修饰键按下/释放、超时及 native commit 行为；不替换上游二进制。
- [Windows 默认输入法 API](https://learn.microsoft.com/powershell/module/international/set-windefaultinputmethodoverride)：当前用户默认覆盖，不锁死输入法。
- [万象拼音](https://github.com/amzxyz/rime_wanxiang)：上游词典作为权重来源，不伪造词频。
- [NSIS MUI2](https://nsis.sourceforge.io/Docs/Modern%20UI%202/Readme.html)：沿用原生安装向导。

## 变更与验证边界
- 候选定位：新增首帧位置门控、当前组合身份检查、已有编辑锁内查询、异步回退、跨显示器重新布局。不同真实应用、混合 DPI、边缘黑线和闪烁仍需实机验收。
- 英文：保留词典行与原权重，增加常见词表，缩小排序前瞻，保留原始拼写与学习候选；网址/邮箱/路径/连续英文标点的完整端到端体验尚未专门重构或验证。
- 中文：增加常用词配置，仅使用上游可验证的词与读音；对无意义拉丁首选且存在完整汉字候选的短编码进行有限重排。保留已有高频单字补丁与学习优先保护。mor 增设真实 IPC 首选断言。合成 Top1/Top5 语料只反映有限样本，并非用户真实输入准确率；前后对比由 upgrade 任务记录。
- Shift：左右独立六种模式；短按识别、组合键和长按排除、临时语言恢复；保留旧版合法配置。不重置用户设置。所有模式的真实编辑器交互仍待验证。
- 系统集成：用户主动启用当前账户默认输入法；读取实际 Windows override；登录启动偏好为独立配置。恢复由 Cree 保存的原覆盖，不删除其他输入法。跨账号提升权限卸载和真实重启后的行为需验证。
- UI：版本号、品牌文字、词库专业统计行与安装字体/排版微调；专业词库保留。签名接口保留，尚无可信签名证书。
- 数据：升级继续备份和保留用户目录，新增个人/导入词库、配置和启动偏好断言。真实长期学习数据库的加载与排序不退化尚未证明。
- 验收：沿用 Windows 原生构建、安装、共存、升级、真实截图和最终交付门禁。合成 IPC 延迟与真实输入到绘制延迟不同；未完成的实机测试不能标记通过。
