"""Regenerate offline destination spellings from the two public directories.

Usage: python -B datasets/destinations/generate.py DIRECTORY
DIRECTORY contains the pinned edu.xls and scenic.html listed in SOURCES.md.
Only names, not listings, coordinates or descriptions, enter the product.
"""
import hashlib
import re
import sys
from pathlib import Path

import xlrd

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "places"))
from generate import existing, pronunciation, reading

pronunciation.update({
    "长白山": "cháng bái shān", "长江": "cháng jiāng", "长城": "cháng chéng",
    "长治": "cháng zhì", "长春": "cháng chūn", "长征": "cháng zhēng",
    "长三角": "cháng sān jiǎo", "长岛": "cháng dǎo", "长清": "cháng qīng",
    "长庆": "cháng qìng", "长白": "cháng bái", "长庚": "cháng gēng",
    "长安": "cháng ān", "长沟": "cháng gōu", "长兴": "cháng xīng",
    "长隆": "cháng lóng", "长影": "cháng yǐng", "长乐": "cháng lè",
    "乐器": "yuè qì", "音乐": "yīn yuè", "大佛": "dà fó", "西藏": "xī zàng",
    "藏医": "zàng yī", "西安": "xī ān", "重庆": "chóng qìng",
    "厦门": "xià mén", "曲阜": "qū fù", "朝鲜": "cháo xiǎn",
    "蚌埠": "bèng bù", "丽水": "lí shuǐ", "台州": "tāi zhōu",
    "南昌": "nán chāng", "宿迁": "sù qiān", "宿州": "sù zhōu",
    "燕山": "yān shān", "燕京": "yān jīng", "大理": "dà lǐ",
    "重工": "zhòng gōng", "南京": "nán jīng", "地质": "dì zhì",
    "会计": "kuài jì", "行业": "háng yè", "商贸": "shāng mào",
    "职业": "zhí yè", "银行": "yín háng", "航天": "háng tiān",
    "中医药": "zhōng yī yào", "医药": "yī yào", "财经": "cái jīng",
    "戏曲": "xì qǔ", "艺术": "yì shù", "科学": "kē xué", "旅游": "lǚ yóu",
    "中山": "zhōng shān", "闽南": "mǐn nán", "佛山": "fó shān",
    "番禺": "pān yú", "六安":"lù ān", "景区": "jǐng qū",
    "内蒙古":"nèi měng gǔ", "大兴安岭":"dà xīng ān lǐng", "单县":"shàn xiàn",
    "供销":"gōng xiāo", "工商":"gōng shāng", "武夷":"wǔ yí", "少林":"shào lín",
    "泰山":"tài shān", "少数民族":"shǎo shù mín zú", "昆曲":"kūn qǔ",
    "华侨":"huá qiáo", "华山":"huà shān", "阆中":"làng zhōng", "华东":"huá dōng",
    "三峡":"sān xiá", "行知":"xíng zhī", "九华山":"jiǔ huá shān",
    "成都":"chéng dū", "都市":"dū shì", "首都":"shǒu dū", "重庆市":"chóng qìng shì",
    "江都":"jiāng dū", "神农架":"shén nóng jià", "都江堰":"dū jiāng yàn",
    "技术":"jì shù", "测绘":"cè huì", "畜牧":"xù mù", "造船":"zào chuán",
})

def source(name, digest):
    data = (Path(sys.argv[1]) / name).read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"Review new source before updating {name}")
    return data


def generate_terms():
    schools = xlrd.open_workbook(file_contents=source("edu.xls",
        "29c40f083b639888e429cf40b68f9a75782d1ce81131c99aabca65b65b36eaea")).sheet_by_index(0)
    html = source("scenic.html",
        "b6fb30aeccb43563edaf5f2cf840b194fb55f553800cffe13be5874ab44c3214").decode("utf8")
    result = {}

    def add(word, group):
        if word in existing or word in result or not re.fullmatch("[一-鿿]{2,25}", word):
            return
        pinyin = reading(word)
        if pinyin:
            result[word] = "\t".join((word, " ".join(pinyin), group))

    for row in range(4, schools.nrows):
        if schools.cell_type(row, 0) == xlrd.XL_CELL_NUMBER:
            name = schools.cell_value(row, 1).strip()
            add(name.split("（")[0], "高校")
            if "（" in name:
                add(name.replace("（", "").replace("）", ""), "高校")

    for item in re.findall(r">([^<>]+?)20\d\d年</a>", html):
        name = re.sub(r"[（(].*?[）)]|[0-9]+/", "", item).strip()
        add(name, "景区")
        # Split only explicit multi-attraction lists. Keep compound place names.
        short = re.sub(r"^[一-鿿]{2,10}?(?:自治州|地区|市)", "", name, count=1)
        short = re.sub(r"^[一-鿿]{2,5}?县", "", short, count=1)
        for part in re.split(r"[·•—－、]", short):
            if (len(part) < 3 or part in {"中国共产党一大", "三五九旅文化旅游区"}
                    or part.startswith("区")):
                continue
            add(part, "景区")
            label = re.sub(r"(?:风景名胜区|旅游风景区|旅游景区|风景区|旅游区|景区)$", "", part)
            if (len(label) >= 3 and label.endswith((
                    "湖", "镇", "城", "山", "窟", "峡", "园", "院", "沟", "地", "谷",
                    "海", "岛", "滩", "街", "林", "寺", "宫", "馆", "石刻", "丹霞",
                    "长城", "瀑布", "大佛", "遗址", "故里", "梯田", "古村", "大坝"))):
                add(label, "景区")

    for landmark in ("布达拉宫 故宫博物院 北京故宫 颐和园 天坛公园 八达岭长城 慕田峪长城 "
                     "国家体育场 国家游泳中心 北海公园 北京环球度假区 上海迪士尼乐园 "
                     "拙政园 留园 西溪湿地 苏州园林 苏州博物馆 秦淮河 中山陵 夫子庙 "
                     "玄武湖 黄鹤楼 滕王阁 太湖鼋头渚 天山天池 稻城亚丁 峨眉山 "
                     "乐山大佛 大足石刻 龙门石窟 千岛湖 张家界国家森林公园 "
                     "三峡大坝 黄山风景区 普陀山 五台山 泰山风景区 武当山 "
                     "平遥古城 秦始皇兵马俑 大雁塔 鸣沙山 月牙泉 鸣沙山月牙泉 "
                     "洱海 玉龙雪山 大理古城 丽江古城 鼓浪屿 武夷山 梵净山 "
                     "中山纪念堂 广州塔 长隆欢乐世界 长隆野生动物世界 长隆海洋王国 "
                     "海上世界 世界之窗 锦绣中华 香港迪士尼乐园 香港海洋公园 "
                     "维多利亚港 维港 太平山顶 大三巴牌坊 日月潭 台北故宫博物院").split():
        add(landmark, "景区")

    (HERE / "destinations.tsv").write_text(
        "".join(result[w] + "\n" for w in sorted(result)), encoding="utf8", newline="\n")
    print(f"Generated {len(result)} destinations")


if __name__ == "__main__":
    generate_terms()
