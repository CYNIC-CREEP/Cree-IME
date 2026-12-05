# Cree IME Windows 正式代码签名方案（V0.16 研究）

当前为未签名 Beta。Windows SmartScreen 未知应用警告来自系统信誉机制，不是 NSIS 窗口；本项目不得改变防护设置、移除下载标记或自动添加私有证书至信任存储。校验 SHA256 可核验下载完整性，不能代替可信签名。

推荐评估 Microsoft Azure Artifact Signing（原 Trusted Signing），需符合发布者身份验证/地区资格、签名配置及服务费用要求；不符合资格时考虑受信任 CA 的 OV/EV 代码签名证书。即使签名有效，首次分发也不能保证立即免除 SmartScreen，需要稳定的发布者身份与信誉。Microsoft Store 分发需要另行评估系统级 TSF/Win32 安装适用性，不假定 MSIX 可直接承载当前安装方式。

正式接入顺序：选择并验证发布者 → 使用隔离的签名工作流（优先短期 OIDC 权限，无私钥进仓库）→ 原生二进制及设置程序签名/时间戳 → 生成 NSIS 安装器 → 签名安装器 → Get-AuthenticodeSignature/SignTool 验证 → 安装和共存测试 → 计算最终已签名安装器 SHA256。任何签名步骤失败不得发布为已签名版。当前未配置账号、证书、付费服务或密钥，不会自动签名。

官方资料：
- https://learn.microsoft.com/windows/apps/package-and-deploy/code-signing-options
- https://learn.microsoft.com/windows/apps/package-and-deploy/smartscreen-reputation
