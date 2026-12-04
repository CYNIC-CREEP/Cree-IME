# Cree IME V0.03 Beta

Windows 10/11 x64 用户测试版（未签名，非稳定版）。仅在 GitHub Actions 的最终产物 `Cree IME V0.03` 下载本包；不要使用 staging、compile-only 或旧 VM-test 包。

1. 备份现有小狼毫用户配置（通常是 %APPDATA%\Rime）。保留小狼毫作为备用输入法。
2. 解压，双击 Cree-IME-V0.03-Setup.exe，以当前 Windows 用户正常同账户 UAC 授权。无需命令行或额外开发工具。其他管理员账户代为提权的情形未测试。
3. 安装完成后使用 Win+Space 选择 Cree IME。若服务未启动，从开始菜单 Cree IME 启动，必要时重新登录。
4. 测试记事本中文输入、数学与编程快捷词条、候选栏、左右 Shift 以及 Typora。报告异常，不要强制修改系统注册表。
5. 若需卸载，从 Windows 已安装应用选择 Cree IME V0.03 Beta。默认保留 %APPDATA%\CreeIME 用户数据。重复安装被拦截；不支持原地升级。

安装包和程序未签名；若 Windows 拦截，先核验文件来源及 SHA256，不关闭安全防护。GitHub Windows runner 验证不等同实际交互式输入测试。模型文件未内置；原 Typora 上屏异常未修复，图标切换仍待验证。实际运行结果以对应 CI 日志为准。
