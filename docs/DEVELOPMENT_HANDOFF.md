# Cree IME 开发交接 V0.44.4

## 下一次从哪里开始

本补丁基于 `v0.44.3` 的 acddd294（构建 53174677514）。接手时先读同级交付交接，核对 `v0.44.4` 的最终验收提交、构建及是否有更新的已验收基线。不要从更早的默认分支直接开发。仓库 [CYNIC-CREEP/Cree-IME](https://github.com/CYNIC-CREEP/Cree-IME) 是公开仓库。本地修改和自检，独立分支触发 GitHub Actions 的 Windows 构建。未经本人明确同意，不发布 Release，不创建公开标签，不覆盖已发包。

普通补丁仅递增末位，不加预发布后缀。先看 `AGENTS.md`、本文和 [本次变更](V0444.md)，核实最新需求、当前版本、工作区和远端。历史版本的命名保留原样，编译失败或重试不单独占号。功能大版本或架构调整需要另行确认范围。

## 不可丢失的行为

- 真正的键盘链路在 `cree/CreeTSF`、`cree/CreeIPC`、`cree/CreeIPCServer` 和 `cree/RimeWithCree`。设置端使用 Tauri、Vue、Rust，不应在按键时拉起。不要吞键、重放可能已经提交的字符、自动定时重启或删词库来掩盖卡顿。
- 保留微信和记事本的独立预编辑、跨屏 DPI 取点、Shift 英文符号、英文直通、已有手动排序、用户词库及学习记录。普通修改不动姓名库。测试只用隔离数据，禁止上传本机用户目录、输入、个人词条、报告、模型或密钥。
- 「应用配置」和右上角「应用」在确认部署后正常重启并验证服务。自动部署仍可跳过无变化配置。首页版本图标只复查组件。更新时不强杀、不中断正在写入的任务，未确认编辑只暂存，恢复后由用户决定是否保存。

## 原样字母和拼写纠错

- 在 V0.44.3，MA 首项是 MAC，Mabc 在没有匹配词时仍在组合中，但行内模式隐藏了空候选窗口。现在 `presets/lua/literal_case.lua` 在最后去重前为含大写的完整纯字母串补原文。用户选词时才上屏。独立英文方案、已选段落、数字及符号指令保持原行为。纯字母形式如 Uabc 仍可在后面选择 Unicode 结果。
- 「确认」的正确读音是 que ren。quereng 也可以表示「却仍」，旧纠错会降低改拼建议的优先级，且「待确认」低于通用纠错索引的收录阈值。`scripts/ranking.py` 在生成 spell_index.lua 时附上经基础词库读音验证的词组。`presets/lua/spelling.lua` 只在启用纠错的全拼配置中使用。完整纠错词占用整个原始输入范围，不吞字或截断重复输入。明确分音、用户词及后续手动规则保持有效。
- 本地使用 `tests/literal_case_regression.lua`、`tests/spelling_regression.lua` 和隔离引擎 `tests/learning_probe.h`。只能在可丢弃 Windows 运行器里执行真实 TSF 和记事本测试。用 `tests/tsf_host.cpp` 检查候选窗持续可见，再用独立分支检查默认配置、验证过的官方 LTS 和安装后的界面。
- V0.44.3 已加入两套升级矩阵及路径校验。默认九个升级基线，暂存包与最终包必须核对字节。以下保留历史回归入口。

## V0.44.3 短语分类回归

在 `settings/src/pages/Phrases.vue` 中，原先先筛选个人条目再提取分类，个人条目较少时连「更多」也会消失。现在分类和编辑建议取自完整列表，切换范围只重置当前分类，保持展开状态。结果仍按范围、分类及搜索取交集。无需迁移数据。

默认 840 × 620 窗口，合成两个个人分类，切到「我的短语」应保留七个按钮。还要覆盖无个人短语、最小宽度、展开后切换、收起时保留当前分类和搜索无匹配。独立 Windows 分支从产品提交建立，按上一轮 desktop.yml 的方式绑定本轮暂存包、提交及 SHA-256。在安装后打开短语页，等数据加载完成，再调用 `tests/phrase_filters.cjs`。

V0.44.2 已加入两套升级矩阵和安装路径白名单。新增下一条基线时要保留前面的版本，包含同客户端身份断言与旧映像对照。V0.20 到 V0.33 的原构建当前没有可下载制品，使用可选全历史矩阵前须恢复可信来源。

## V0.44.2 输入行为与边界

1. `presets/professional.tsv` 追加普通表达。新增条目的默认权重为 100，可用第三列设为 1 到 100。补词前先对照现有词库，再用同一输入查旧版与新版。不要批量覆盖原词频。`scripts/professional.py` 校验每字读音，`scripts/ranking.py` 要求多字优先项匹配上游读音。
2. `presets/lua/learning_v442.lua` 包装万象的自动造词和反查模块。之前额外的 Memory 订阅会提前提交主词库事务，导致刚选错就退格仍加权。现在在反查写入时才申请辅助写入器，并在结束时释放查询资源。不要恢复重复的常驻订阅。
3. `presets/lua/adaptive_v024.lua` 保留单次短期排序快照，通过未消费的普通退格恢复。快速撤回仍由应用执行实际删除，服务不读取编辑器正文。`RimeWithCree.cpp` 在失焦时发送不含正文的标记。引擎原生事务以秒计，短期学习以毫秒计。它是立即纠错的近似信号，无法倒推旧输入历史。不要将统计采用率当成准确率。
4. `presets/lua/latin_names_v025.lua` 与 `spelling.lua` 共同处理精确软件词，保留原生中文、自定义短语和手动置顶。完整拼音的高频词末尾 ao 被误拆为 a o 时，只在前六个候选已有对应完整词且分音匹配时优先整词。不要伪造组合或抹掉已有记录。姓名和表情有独立的偏好逻辑，不能把普通中文的撤回结果外推给所有模块。

## 测试与构建

在仓库根目录使用 PowerShell。执行前确认 Git 工作区并保留用户未提交修改。

```powershell
git status -sb
git rev-parse HEAD
git remote -v
python -B scripts/sync_version.py
python -m pip install -r requirements-build.txt
python -B scripts/make_brand_icon.py
python -B scripts/make_installer_art.py
python -B scripts/stage_data.py
python -B -X utf8 -m unittest discover -s tests -p "test*.py"
npm.cmd install --prefix settings --no-audit --no-fund --no-package-lock
npm.cmd run build --prefix settings
cargo test --manifest-path settings/src-tauri/Cargo.toml
git diff --check
```

每条命令都要检查退出码。另按 `.github/workflows/cree-windows.yml` 执行 Lua 5.4、TS 手册与独立 C++ 测试。Lua 使用最终 stage 副本，修改 Lua 后必须重新 stage。用 `tests/learning_probe.h` 和 `scripts/ci-rime-unicode.ps1` 在新建的私有目录验证真实持久词频，`tests/tsf_host.cpp --undo-learning` 只能在隔离 Windows runner 中运行。不要在日常 Windows 环境启动测试服务、注册或替换系统 DLL。

- 版本主源为 `settings/package.json`。修改版本后运行 `python -B scripts/sync_version.py --write` 并复查生成结果。它不会自动处理升级白名单、历史制品、工作流触发条件、回归预期和说明文档。
- 新建目标分支，并同步工作流的分支、主构建条件、暂存制品名、安装包名和交付说明。旧版本的 run ID 与文件哈希取自已验收构建。修改 `cree/output/install-cree.nsi`、`scripts/validate-install-path.ps1` 及对应的安装、运行中升级、回滚、卸载、首帧与换行测试。上个版本同时作为自动升级和人工界面测试的基线。
- `scripts/stage-text-services.ps1` 使用已验收的 V0.44.1 Beta 1 客户端，先核对源码树和文件哈希。当前原生客户端诊断序号 46。若改变 TSF、IPC 客户端或被固定的源码树，必须构建新客户端，更新版本校验，验证跨版重连。禁止只改哈希绕过检查。
- GitHub Actions 历史制品有保留期限。先确认所需制品存在。若即将过期，应在仍可获得时另存并校验同源基线。不可用时须恢复经验证的基线，禁止跳过升级门禁或伪造通过。
- 仅暂存明确修改的文件，读取最终 Git blob，检查无私密内容、构建缓存和安装包入库。推送独立分支后跟踪实际 HEAD 的构建。另以隔离测试分支运行安装后界面、真实记事本和模型测试。不要把临时未验收包交给用户。
- 最终包须核对 GitHub 归档摘要、安装器 SHA-256、签名状态、版本、数据清单和实测包一致性。正式交付后保留最新版安装包、本地源码和本轮交接材料。

## 下个补丁的验证重点

继续观察整晚输入后的响应和内存、Win11 新记事本换行及混合 DPI。专门测试焦点切换、同音词、连续撤回、正常修改尾字和不同编辑器对退格的处理。对已确认问题先复现、再修复并用相同条件复测。没有证据不要为了增加版本号而改动输入核心。
