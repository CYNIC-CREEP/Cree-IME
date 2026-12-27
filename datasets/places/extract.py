"""Refresh the facts-only place snapshot from local public data exports (Windows)."""
import ctypes
from collections import defaultdict
from pathlib import Path
import json
import re
import sys
from xml.etree.ElementTree import fromstring
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
root = Path(sys.argv[1])
groups = defaultdict(set)


def load(key):
    return json.loads((root / key).read_text(encoding='utf8'))


def labels(key):
    for row in load(key)['results']['bindings']:
        text = row['name']['value']
        out = ctypes.create_unicode_buffer(len(text) * 2 + 2)
        if not ctypes.windll.kernel32.LCMapStringW(0x804, 0x02000000, text, -1, out, len(out)):
            raise OSError('Chinese label conversion failed')
        yield out.value


def add(category, name):
    if re.fullmatch(r'[\u3400-\u9fff]{2,16}', name):
        groups[category].add(name)


# Reconcile Simplified Chinese labels with the passenger timetable.
# No telecodes, official romanizations, ticketing data or ordering are kept.
stations = {re.sub(r'站_?\s*[(（][^()（）]+[)）]$', '站', raw)
            for raw in labels('wdrail')}
passenger = {row.split('|')[1] for row in
             (root / 'rail').read_text(encoding='utf8').split('@')[1:]}
confirmed = {name[:-1] for name in stations if name.endswith('站') and name[:-1] in passenger}
print('Passenger names also present on Wikidata:', len(confirmed))
for name in confirmed | (passenger - confirmed):
    add('铁路', name)
for raw in labels('wdmetro2'):
    name = re.sub(r'\s*[(（][^()（）]+[)）]', '', raw).replace('·', '')
    if name.endswith('站'):
        if not re.search(r'(?:火车|动车|高铁|汽车|客运|东客|汽车南|汽车北|汽车东|汽车西|客运总)站$', name):
            name = name[:-1]
    if '车辆段' not in name and not name.endswith('站站'):
        add('地铁', name)
for key, category in [('wdaero','机场'), ('wdaero2','机场'), ('wdsquares','广场'), ('wdmall','商场')]:
    for name in labels(key):
        if category != '机场' or name.endswith('机场'):
            add(category, name)
with ZipFile(root / 'airports') as src:
    table = [''.join(x.itertext()) for x in fromstring(src.read('xl/sharedStrings.xml'))]
assert table[9] == '上海/浦东' and table[-5] == '黔东南/黎平'
for cell in table[9:-4]:
    city, _, site = cell.partition('/')
    add('机场', city + site + '机场')
    add('机场', city + '机场')
    if site:
        add('机场', site + '机场')
# Preserve the long upstream names in place instead of storing them twice.
known = {row.partition('\t')[0] for row in
         (HERE.parents[1] / 'wanxiang/dicts/diming.dict.yaml').read_text(encoding='utf8').splitlines()}
for region in load('admin'):
    def visit(row):
        name = row['name']
        if (name not in known and not name.endswith(('委员会', '办事处', '有限公司', '行政区划', '市辖区'))
                and name.endswith(('省', '市', '县', '区', '州', '旗', '街道', '乡', '镇', '盟', '苏木', '群岛'))):
            add('行政区', name)
        for child in row.get('children', []):
            visit(child)
    visit(region)

with (HERE / 'names.txt').open('w', encoding='utf8', newline='\n') as out:
    for category, words in sorted(groups.items()):
        print(category, len(words))
        for name in sorted(words):
            print(category, name, sep='\t', file=out)
