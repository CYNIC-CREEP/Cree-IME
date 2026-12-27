# 常用地名与交通词条

这份离线词表供 Cree IME 生成内置词库。places.tsv 每行依次为名称、空格分隔的带调拼音、类别。共 19,531 条，已排除万象主词典的同名条目，还要在整合时与其他新增词库去重。地铁 14,418 条、铁路 3,762 条、机场 821 条、行政区 314 条、商场 153 条、广场 63 条。数量包含简称和「站」「地铁站」等输入形式，同名只存一份。类别用于审核，有些广场本身也是站名。

## 来源与范围

- [Wikidata 结构化数据](https://www.wikidata.org/wiki/Wikidata:Licensing)采用 CC0。取中国条目的中文标签，在 Windows 上转为简体，删除消歧括号。地铁依据 6,894 条标签，铁路用 6,921 条标签交叉核对客运站名。还查询了机场、国际机场、广场和购物中心。
- [铁路 12306 客运站名](https://kyfw.12306.cn/otn/resources/js/framework/station_name.js)仅用于核对客运站名和补缺。3,422 个两字及以上名称中，3,180 个也在 Wikidata 对照表中。含高铁和普通客运站。不打包网页、脚本、车站编号、源拼音、原始顺序或地理坐标。
- [中国民航局《2025 年全国民用运输机场生产统计公报》](https://www.caac.gov.cn/xxgk/fdzdgknr/tjsj/ndjcscgb/art/2026/art_912805555.html)附件《2025 年全国民用运输机场吞吐量排名》用于核对城市和机场名称，生成常见简称。不收录公报内容、排名、业务数据或原表。铁路、民航网页本身均未声明开放许可。
- [modood/Administrative-divisions-of-China](https://github.com/modood/Administrative-divisions-of-China)的 [pcas-code.json](https://github.com/modood/Administrative-divisions-of-China/blob/master/dist/pcas-code.json)覆盖大陆 31 个省级行政区至乡镇层级，原项目 [WTFPL v2](https://github.com/modood/Administrative-divisions-of-China/blob/master/LICENSE)。万象已经收录大部分名称，按常用地名后缀选取缺项。
- 全部字音由本地万象字表、地名表、[pypinyin](https://github.com/mozillazg/python-pinyin) 和人工多音字校正生成。拼音生成器不随安装包分发。历史名称、别名、同名地点和新开通线路可能有偏差。只收录适于拼音输入的汉字名称，不含字母数字混排的站名。此数据不能用作运营状态或导航依据。

## 离线复现

使用 Python 3.11 和 pypinyin 0.56.0 执行 `python datasets/places/generate.py`，只读取同目录的 names.txt 和仓库万象词典。names.txt 仅含分类与规范化名称，按名称排序，保留复核时使用的固定快照。普通构建直接读取 places.tsv，无需联网或安装拼音生成器。

## 可选更新

Windows 上将上述行政区划 JSON、铁路站名索引、机场排名 XLSX 分别以 admin、rail、airports 文件名存入独立临时目录，另用 [Wikidata 查询服务](https://query.wikidata.org/) 将以下查询保存为 JSON。替换 TYPE 为表中的编号。执行 `python datasets/places/extract.py 临时目录` 更新名称快照，再离线生成并检查差异。外部来源会变动，生成器不直接执行任何外部脚本。

```sparql
SELECT ?item ?name WHERE {
  ?item wdt:P31 wd:TYPE; wdt:P17 wd:Q148; rdfs:label ?name.
  FILTER(lang(?name)="zh")
}
```

| 本地文件名 | 编号 | 类别 |
|---|---|---|
| wdrail | Q55488 | 铁路站 |
| wdmetro2 | Q928830 | 地铁站 |
| wdaero | Q1248784 | 机场 |
| wdaero2 | Q644371 | 国际机场 |
| wdsquares | Q174782 | 广场 |
| wdmall | Q11315 | 购物中心 |
