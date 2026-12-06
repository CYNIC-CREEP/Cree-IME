# V0.21 Beta — 开发计划及首批候选修改

基线：V0.20 53a503f6d59f0fa04058849157890a2c8d4e1bb2。

## 本版完整目标（未全部实现）
1. 紧凑安装器：高分辨率原始品牌资源、真实缩短窗口及内容区、图标与标题顶部对齐、正文留白；全新安装、升级、完成页及高 DPI 验收。
2. 手动候选调频：独立可逆规则，按输入编码及候选文本置顶、提高、降低、隐藏、恢复；真实候选查询，不伪造；持久化、升级、部署测试。
3. 中文候选治理：默认抑制低价值拉丁候选，允许按编码和模式隐藏 mor/hub，保留真实英文与代码、邮箱、网址、原有权重；不直接删除或重写 Rime 用户数据库。
4. 拼音纠错：关闭/基础/增强，优先有限拼写代数容错；准确候选优先、误触控制、不污染纯英文；实测准确率与性能。
5. 首次自定义程序路径：标准目录页仅首装出现；升级读取注册表路径，验证两个视图、原程序及身份。仅安全本地固定磁盘的独立目录；禁止系统目录、共享目录、根目录、已有无关文件、链接及危险 ACL；卸载仅删除 Cree 所拥有的文件；升级同卷回滚；保留 APPDATA 数据。完全卸载后可重新选择。安装、升级、卸载、失败恢复、空格/中文目录、异常路径与共存回归必须通过。
6. 帮助图标：复杂设置补充简短注释，无常驻说明堆积；现有组件复用。
7. 设置精简：删除关于页旧设置和完整重新部署入口；保留标准应用部署、内部完整部署和故障恢复，必要的原生功能迁入现代设置。
8. 产品品牌独立：扫描用户可见字符串及快捷方式、托盘、原生对话框、文件属性、安装和卸载界面，清理旧产品名称；保留法律要求的许可证、版权、署名，以及必要的内部兼容标识/共存测试。勿修改真实上游安装或用户数据。
9. 数据保护与验收：延续所有 V0.20 验收门禁及 LTS、词频、个人词库完整性；全部可运行测试后审查最终 diff/blob，再启动 Windows 构建。最后一个 Beta 至正式版集中处理可信签名。

## 这份候选的实际范围
仅首批界面清理、帮助提示、已发现原生资源中的品牌字符串、托盘旧设置回退及安装快捷方式清理。尚未完成安装目录选择、安全路径重构、窗口尺寸/图标重做、调频、纠错、英文候选治理或全仓品牌扫描；版本号未提升。保持 V0.20 分支不动，不触发构建。

## 参考
- NSIS MUI2: https://nsis.sourceforge.io/Docs/Modern%20UI%202/Readme.html
- NSIS skip pages: https://nsis.sourceforge.io/Skipping_Pages
- GPLv3: https://www.gnu.org/licenses/gpl-3.0.html
- Weasel license: https://github.com/rime/weasel/blob/master/LICENSE.txt
- Rime spelling algebra: https://github.com/rime/home/wiki/SpellingAlgebra

## Cross-display atomic candidate rendering
The V0.20 resize -> reposition -> render path could publish geometry while the previous layered bitmap was still visible. V0.21 draft renders the destination size off-screen and publishes position, size and pixels together with UpdateLayeredWindow. Reentrant WM_DPICHANGED during refresh or painting is consumed; resource/bitmap failures do not publish a partial frame. Previous anchor monitor scaling remains in use, not a fixed size. Same-monitor position changes may cause additional redraws; performance and physical mixed-DPI frame capture remain mandatory. References: https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-updatelayeredwindow ; https://learn.microsoft.com/windows/win32/hidpi/wm-dpichanged .

During pre-push review, handle null DirectWrite resources after a failed render; guard reentrant paint/move, suppress hiding on render failure, and rebuild on a subsequent refresh. These are source changes only; no Windows runtime assertion yet.

## Candidate display preference first implementation
Independent compiled YAML list, exact full-code / text rules in Chinese full-pinyin only; no learning database writes. Default shared rule hides literal mor for code mor (including trailing ASCII space); user may remove that rule to restore underlying ranking. Other valid English such as hub stays unless explicitly hidden. Final filter follows upstream sequencing and precedes uniquifier. Hide streams through every page; top/up/down are stable buckets over the first 48 candidates only. UI currently accepts manual code/text and lists saved rules; it is NOT a live candidate query. Rule changes require standard Apply. Native first-page hide checks added; full deployed upgrade/persistence, actual query, and performance are not yet verified. References: https://github.com/hchunhui/librime-lua/wiki/objects .

## Pinyin correction first implementation
The pinned Wanxiang full-pinyin algebra already has transposition aliases. Preserve the base file and normal/tonal/abbreviation rules. Generate a separate three-profile algebra: off (normal prefix), basic (original plus 12 validated typo aliases), enhanced (basic plus 19 bounded adjacent-key aliases). New rules use fuzz rather than normal derivation, and validation rejects canonical/duplicate aliases. No global native corrector toggle: production uses official prebuilt librime SDK, source edits alone would not take effect; native corrector performance is not established. Profiles affect full pinyin only, not English; manual custom algebra or native correction overrides are not overwritten. Setting is saved via ordinary user patch and Apply. Actual compiled Rime profile behavior, candidates, latency, and upgrade remain unverified until Windows CI. No arbitrary edit-distance or all-typo guarantee.

## First-frame mixed-DPI follow-up
TSF candidate HWND is created in the host process. Scope PMv2 (PMv1 fallback) to Cree window creation and rendering, restoring host thread state. Resolve destination-monitor DPI with GetDpiForWindow on an invisible probe when current HWND is on another monitor, preserve fallback for older systems. Do not show a composing frame before a valid anchor and successful layered update; reset previous monitor state on destruction. Source changes only; physical bidirectional mixed-DPI capture still required. See Microsoft mixed-mode DPI and WM_DPICHANGED documentation.

## Installer artwork follow-up
Render installer-only glass tiles directly at 4x MUI logical bitmap resolution, instead of resizing the low-resolution ICO. Reduce icon size, align top of title with art, preserve readable body gap and widen body. Existing bitmap dimensions gate updated to the new exact dimensions. Outer wizard height is not yet reduced; a resource-level compact layout and screenshot verification remain required.

## General Chinese-mode Latin governance
Rare literal lowercase tokens (2–8 characters) are suppressed only when a genuine complete Han alternative exists in bounded lookahead; explicit custom phrases, common English and manually promoted/demoted candidates remain. This applies to hub as well as mor, without changing userdb or English schema. No Han alternative means the raw spelling is kept, unless explicitly hidden. The automatic filter uses a cached input-mode check and stops looking ahead on the first complete Han candidate in non-reordering cases. Real engine precision and latency remain unverified.

## Live candidate preview draft
Append a new IPC command without changing any existing wire command value. A bounded lowercase query uses an isolated Rime session, set_input and candidate iterator, never key simulation, commit or candidate selection. No AddSession or active UI changes, query notifications suppressed on the calling thread. The helper sends the result as bounded UTF-8 hex lines, creates a new output file only, and settings kills a timed-out helper process. Frontend selects a real candidate or accepts manual text (including a currently hidden word). This requires the actual official SDK API and server regression; not yet Windows tested. Preview is for the currently deployed schema, not un-applied edits.

## Custom install directory draft
First install uses MUI directory page; upgrade reads registered InstallLocation and checks existing product registry views, skipping directory selection. Staging and rollback sibling paths use the selected parent volume. A fail-closed PowerShell helper checks fixed NTFS, canonical dedicated path, protected existing ancestors, ownership, ACL, and reparse points. Custom locations deliberately require new directories beneath existing protected program folders. Cleanup removes manifest-owned unchanged shared data and known program files only, without recursively deleting the selected program directory. Actual custom-directory, ACL, NSIS, legacy upgrade and uninstall behavior still need Windows verification.

## Preflight review fixes
Version metadata, installer, artifacts and upgrade baseline now target V0.21 / verified V0.20 run 47592665811. The review branch runs only portable preflight; the native job is restricted to v0.21-beta. Existing v020 rank/sequence module identities remain deliberate for compatibility. Added a custom Unicode/space install-path smoke matrix and unrelated-file preservation assertion. Pending composing Show requests are retried after a valid caret frame; explicit Hide cancels them. The original earlier status paragraphs describe historical drafts, not current runtime validation. Windows build and all runtime gates remain required.

## Silent installer correction
Run 47605198023 passed native and both UI scenarios but three silent installation jobs returned 20 before extraction. The exact rejected condition was not recorded by the original installer. Explicit private working directory, checked script extraction, synchronous execution and private result report now apply to install and uninstall, with distinct execution failure 21. A real Windows NSIS probe executes the production guard before the costly native job and checks default/custom paths and rejection cases. No ACL rules or existing smoke gates have been relaxed.

## Run 47608217236: module compatibility root cause
The production silent NSIS probe reached its validator but failed to load Microsoft.PowerShell.Security/Get-Acl, while the direct Windows PowerShell call succeeded. PowerShell 7 module path inheritance through a non-PowerShell intermediate process is documented by Microsoft. The validator now requires native x64 Windows PowerShell 5.1 (Sysnative from x86 NSIS), restricts the module search path to its system PSHOME/Modules, imports the required built-in modules explicitly and reads ACLs using .NET Framework Directory/File.GetAccessControl with Owner and Access. It retains all prior owner, write permission, reparse-point and manifest checks. The Windows probe explicitly supplies PS7 module paths, verifies the host marker and exact rejection reasons. Windows runtime results are still required.

Run 47617893982 verified all five actual NSIS silent cases (default, Unicode/spaces, blocked user/system paths, existing-directory refusal). The runner then returned 1 because the last deliberately rejected direct validator set LASTEXITCODE. Explicit success after all assertions and cleanup now prevents the GitHub PowerShell wrapper from propagating that expected negative case. Any assertion or cleanup exception still terminates the script before the final success exit. Full native delivery remains gated.

## Run 47618009220: Unicode engine path and service identity
Path preflight, native, default install, coexistence and both interactive installer scenarios passed. Custom installation failed in deployer with 0xC0000409; its actual Rime INFO log stops at core registration. The shipped SDK is librime 1.13.1, whose deprecated path getters use filesystem::path::string(). UTF-8 process manifests are added only to standalone server/deployer executables (not host TSF DLLs); the expected improvement is supported by Windows 10 1903+ manifest semantics, not yet proven by the full installer. A real pinned SDK Unicode deployment probe runs before Boost and both architectures' embedded manifests are checked after compile. Upgrade did preserve user model and registrations but failed the combined PID/count test. Keep original live process handle, verify PID/start time/path after each ensure and ready, release exited helper handles, and log actual live identities; service ensure also checks existing instance mutex during startup. No model/learning gates removed. Runtime confirmation remains required.
