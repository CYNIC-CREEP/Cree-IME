# Cree IME V0.04 Beta

Windows 10/11 x64，未签名测试版。只使用最终 artifact Cree IME V0.04；不要使用 staging 或 compile-only。

1. 备份 %APPDATA%\CreeIME 与原小狼毫 %APPDATA%\Rime。关闭 Cree 设置界面及正在使用输入法的应用，正常卸载 Cree IME V0.03（不卸载小狼毫）；若有残留系统 DLL，重启后再安装，不强行删除。
2. 解压并双击 Cree-IME-V0.04-Setup.exe。原有 Cree 用户配置默认保留；暂不支持覆盖升级。
3. Win+Space 选择 Cree IME。右键托盘“输入法设定”或开始菜单 Cree IME / Settings 打开设置中心。关闭设置窗口不会停止输入法。
4. 如果 Windows 缺少 WebView2 Runtime，使用 Microsoft 官方 Evergreen Runtime 安装程序，或暂用 Classic Settings。输入本体不依赖 WebView2。原生设置及 GUI 文件同包安装。
5. 外观中的候选设置先保存并备份原 YAML，再点击应用。备份文件在用户目录。当前只支持默认 Cree 用户目录；使用自定义目录时保留原生设置。应用规则只读；短语是内置目录，不代表可编辑词库。
6. 卸载前关闭设置窗口。原有用户数据仍保留。Beta 尚未实际验证所有桌面输入及 Typora 场景。
