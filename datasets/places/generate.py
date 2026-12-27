"""Build the offline reviewed place list. Requires pypinyin 0.56.0 only for maintainers."""
from collections import Counter, defaultdict
from pathlib import Path
from pypinyin import Style, lazy_pinyin

HERE = Path(__file__).resolve().parent
DICT = HERE.parents[1] / 'wanxiang' / 'dicts'


def records(name):
    with (DICT / (name + '.dict.yaml')).open(encoding='utf-8-sig') as src:
        for line in src:
            if '\t' in line and not line.startswith('#'):
                row = line.rstrip().split('\t')
                if len(row) >= 2:
                    yield row[0], row[1].split()


character = defaultdict(list)
for ch, codes in records('zi'):
    if len(ch) == 1 and len(codes) == 1:
        character[ch].append(codes[0])

geo = {w: p for w, p in records('diming') if len(w) == len(p)}
existing = set(geo)
for filename in ('jichu', 'duoyin', 'cuoyin', 'mingren', 'yiren'):
    existing.update(w for w, _ in records(filename))

pronunciation = {
    '什刹海':'shí chà hǎi', '长山岛':'cháng shān dǎo',
    '长':'cháng', '都':'dū', '什':'shí', '涌':'chōng', '川藏':'chuān zàng',
    '舍人':'shè rén', '莫舍':'mò shè', '太行':'tài háng', '刘行':'liú háng',
    '查干':'chá gān', '莫干山':'mò gān shān', '塔什库尔干':'tǎ shí kù ěr gān',
    '重庆':'chóng qìng', '长春':'cháng chūn', '长沙':'cháng shā', '长安':'cháng ān',
    '长乐':'cháng lè', '朝阳':'cháo yáng', '长宁':'cháng níng', '长治':'cháng zhì',
    '长江':'cháng jiāng', '长风':'cháng fēng', '长寿':'cháng shòu', '长阳':'cháng yáng',
    '银行':'yín háng', '厦门':'xià mén', '闵行':'mǐn háng', '乐山':'lè shān',
    '大兴':'dà xīng', '首都':'shǒu dū', '成都':'chéng dū', '武宿':'wǔ sù',
    '吴圩':'wú xū', '蚌埠':'bèng bù', '广州':'guǎng zhōu', '栎社':'lì shè',
    '虹桥':'hóng qiáo', '浦东':'pǔ dōng', '咸阳':'xián yáng', '白云':'bái yún',
    '龙华':'lóng huá', '阿勒泰':'ā lè tài', '大连':'dà lián', '六安':'lù ān',
    '乐清':'yuè qīng', '乐亭':'lào tíng', '厦滘':'xià jiào', '滘口':'jiào kǒu',
    '西安':'xī ān', '大石':'dà shí', '行知':'xíng zhī', '天河':'tiān hé',
    '车陂':'chē bēi', '黄陂':'huáng pí', '大涌':'dà chōng', '石厦':'shí xià',
    '中山':'zhōng shān', '黄埔':'huáng pǔ', '佛山':'fó shān', '番禺':'pān yú',
    '三元里':'sān yuán lǐ', '朝天门':'cháo tiān mén', '角门':'jiǎo mén', '音乐':'yīn yuè',
    '欢乐':'huān lè', '大厦':'dà shà', '重阳':'chóng yáng', '大悦城':'dà yuè chéng',
    '洪洞':'hóng tóng', '涡阳':'guō yáng', '漯河':'luò hé', '珲春':'hún chūn',
    '都江堰':'dū jiāng yàn', '双流':'shuāng liú', '禄口':'lù kǒu', '南宁':'nán níng',
    '深圳':'shēn zhèn', '石家庄':'shí jiā zhuāng', '宁波':'níng bō', '乌鲁木齐':'wū lǔ mù qí',
}


def reading(name):
    base = list(geo.get(name, lazy_pinyin(name, style=Style.TONE, errors=lambda s:list(s))))
    for tag, value in pronunciation.items():
        idx = name.find(tag)
        if idx != -1:
            base[idx:idx+len(tag)] = value.split()
    if len(base) != len(name) or not all(character[ch] for ch in name):
        return None
    preferred = [p if p in character[ch] else character[ch][0] for ch, p in zip(name, base)]
    return preferred


# Keep local pronunciations of dialectal homographs in station names.
station_sounds = {
    '九佛':'jiǔ fó', '以勒':'yǐ lè', '佛坪':'fó píng', '佛塱':'fó lǎng',
    '兰棱':'lán líng', '兴泉堡':'xīng quán bǔ', '冠豸山':'guān zhài shān',
    '冠豸山南':'guān zhài shān nán', '南乐':'nán lè', '南仇':'nán qiú',
    '南堡北':'nán pù běi', '双城堡':'shuāng chéng pù', '咋子':'zhā zǐ',
    '大埔':'dà pǔ', '太姥山':'tài mǔ shān', '尼勒克':'ní lè kè',
    '平原堡':'píng yuán pù', '惠安堡':'huì ān pù', '曾口':'zēng kǒu',
    '林盛堡':'lín shèng pù', '民乐':'mín lè', '水茜':'shuǐ xī',
    '泊头':'bó tóu', '滑浚':'huá xùn', '牙屯堡':'yá tún pù', '甜水堡':'tián shuǐ bǔ',
    '白奎堡':'bái kuí pù', '祁家堡':'qí jiā pù', '策勒':'cè lè', '繁峙':'fán shì',
    '红寺堡北':'hóng sì bǔ běi', '绥棱':'suí líng', '褚家湾':'zhǔ jiā wān',
    '通远堡':'tōng yuǎn pù', '通远堡西':'tōng yuǎn pù xī', '铁刹山':'tiě chà shān',
}


def generate():
    rows = {}
    skipped = []
    def add(category, name, code):
        if name not in existing and name not in rows and len(name) >= 2:
            rows[name] = '\t'.join((name, ' '.join(code), category))

    entries = [line.split('\t') for line in (HERE / 'names.txt').read_text(encoding='utf8').splitlines()]
    rail = {name for category, name in entries if category == '铁路'}
    for category, name in entries:
        if name in existing and category not in ('地铁','铁路'):
            continue
        code = station_sounds[name].split() if name in station_sounds else reading(name)
        if not code:
            skipped.append(name)
            continue
        add(category, name, code)
        if category == '铁路':
            add(category, name + '站', code + ['zhàn'])
        if category == '地铁':
            if name not in rail and not name.endswith('站'):
                add(category, name + '站', code + ['zhàn'])
            add(category, name + '地铁站', code + ['dì', 'tiě', 'zhàn'])
    print('Rows', len(rows), Counter(row.split('\t')[-1] for row in rows.values()))
    print('Outside upstream alphabet', len(skipped), skipped[:20])
    with (HERE / 'places.tsv').open('w', encoding='utf8', newline='\n') as out:
        for word in sorted(rows):
            print(rows[word], file=out)


if __name__ == '__main__':
    generate()
