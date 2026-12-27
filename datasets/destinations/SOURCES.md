# 高校和景区词条

高校名称参考[教育部全国普通高等学校名单](https://www.moe.gov.cn/jyb_xxgk/s5743/s5744/202606/t20260618_1441074.html)（2026 年 6 月 17 日，附件一），景区名称参考[文化和旅游部数据服务](https://sjfw.mct.gov.cn/site/dataservice/rural?type=10)，另整理常见地标和简称。只使用名称事实并生成拼音，不附带网页、原始表格、地址或其他元数据。收录不代表当前营业、办学或评级状态。

普通构建直接使用 destinations.tsv。复核名单时，将[教育部附件](https://www.moe.gov.cn/jyb_xxgk/s5743/s5744/202606/W020260618416094865984.xls)保存为 edu.xls，文旅部公开页面保存为 scenic.html，放在同一临时目录。使用 Python 3.11、xlrd 2.0.2 和 pypinyin 0.56.0 执行 `python -B datasets/destinations/generate.py 临时目录`。生成器核对源文件摘要，页面变化时需重新审核。多音地名和简称仍可能有遗漏。
