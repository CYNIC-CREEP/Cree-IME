# Cree 默认预设（重建版）

三个 `.custom.yaml` 依据此前聊天中的最终目标配置重建，已进行 YAML 语法解析。两个 ICO 是原交付文件。`custom_phrase.append.txt` 是 107 条 Tab 分隔的数据追加片段；`phrases.json` 是同批词条结构化数据，用于桌面端查询/编辑/生成配置。两者不要一起重复导入。

**不是完整 Rime 安装目录。** 需要对应 Weasel + 万象 Base + 匹配语法模型。已有用户请先备份再合并，不要直接替换全部文件。`custom_phrase.dict.yaml` 应保留上游文件头，只合并新增词条；不要直接把追加片段改名为完整 dict.yaml。全部短语未实机逐条测试，尤其 `ltblockb` 转义及 Typora 兼容性需要回归。预设保留 6 候选及原 UI，不内置失败的 Typora 诊断补丁。

图标位于 icons/；`wanxiang.custom.yaml` 相对路径与其匹配。语法模型、词库和个人数据库不在本包内。
