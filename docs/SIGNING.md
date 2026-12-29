## V0.44.0

版本阶段与签名状态独立。检查实际产物的发布者、时间戳与签名报告。未签名产物不可宣称已通过可信发布者或 SmartScreen 信誉验证。以下为历史记录。

# Cree IME Windows 正式代码签名方案（V0.16 研究）

当前为未签名 Beta。Windows SmartScreen 未知应用警告来自系统信誉机制，不是 NSIS 窗口；本项目不得改变防护设置、移除下载标记或自动添加私有证书至信任存储。校验 SHA256 可核验下载完整性，不能代替可信签名。

推荐评估 Microsoft Azure Artifact Signing（原 Trusted Signing），需符合发布者身份验证/地区资格、签名配置及服务费用要求；不符合资格时考虑受信任 CA 的 OV/EV 代码签名证书。即使签名有效，首次分发也不能保证立即免除 SmartScreen，需要稳定的发布者身份与信誉。Microsoft Store 分发需要另行评估系统级 TSF/Win32 安装适用性，不假定 MSIX 可直接承载当前安装方式。

正式接入顺序：选择并验证发布者 → 使用隔离的签名工作流（优先短期 OIDC 权限，无私钥进仓库）→ 原生二进制及设置程序签名/时间戳 → 生成 NSIS 安装器 → 签名安装器 → Get-AuthenticodeSignature/SignTool 验证 → 安装和共存测试 → 计算最终已签名安装器 SHA256。任何签名步骤失败不得发布为已签名版。当前未配置账号、证书、付费服务或密钥，不会自动签名。

官方资料：
- https://learn.microsoft.com/windows/apps/package-and-deploy/code-signing-options
- https://learn.microsoft.com/windows/apps/package-and-deploy/smartscreen-reputation

## V0.17 调研
Microsoft Artifact Signing Basic 公开价格 US$9.99/月；个人身份验证存在地区限制，当前公开资料为美国/加拿大，不能假定中国大陆个人可申请。传统 OV/EV 证书费用和个人申请资格取决于 CA；SignPath Foundation 免费签名要求符合公开开源项目条件，当前私有仓库不可直接假定符合。Microsoft Store MSIX 签名不等同于当前 EXE/TSF 安装方案。未来自动化应采用独立受保护 release 工作流、OIDC 最小权限、可信时间戳、签名 DLL/EXE 和最终 installer，验证 Authenticode 与哈希后再验收。当前无证书/服务授权，不购买或伪造签名。参考 https://learn.microsoft.com/en-us/azure/artifact-signing/overview 、https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options 、https://signpath.org/ 。


## V0.18 复核与接入
- 当前私有仓库不能直接获得 SignPath Foundation 免费证书。公开开源、OSI 许可、无私有组件、已发布、可验证信誉、MFA、审批及明确上游 fork 签名范围均须核查；未经用户授权不得公开仓库。政策 https://signpath.org/terms 。
- Microsoft Artifact Signing 个人资格有地区限制，免费商店 MSIX 签名不是本项目 EXE/TSF 的直接替代；https://learn.microsoft.com/windows/apps/package-and-deploy/code-signing-options 。商业 IV/OV/EV 可评估，不自动购买。
- 手动 workflow_dispatch 输入 sign=true 时使用受保护 release-signing 环境与 Azure OIDC。管理员须预先配置审批人、允许分支、联邦凭据、证书配置和最小 Certificate Profile Signer 权限；环境 secrets AZURE_CLIENT_ID/AZURE_TENANT_ID/AZURE_SUBSCRIPTION_ID；vars AZURE_SIGNING_ENDPOINT/AZURE_SIGNING_ACCOUNT/AZURE_SIGNING_PROFILE。普通 push 默认未签名。官方 https://github.com/Azure/artifact-signing-action 。
- 项目自建 PE 文件先签名并验证，再生成并签名安装器；要求 Valid 及时间戳，重新运行安装/升级/共存/界面验收，交付记录 SHA256 和 SIGNATURE.json。第三方 DLL 不代签；NSIS 运行时生成的卸载器未覆盖此签名流程，不声称所有文件已签名。未配置真实身份/账号，签名分支尚未实测。
