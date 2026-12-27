"""Merge reviewed place names into the main Rime table, offline at build time."""
from collections import Counter, defaultdict
from pathlib import Path
import re
import unicodedata


def records(path):
    with path.open(encoding='utf-8-sig') as stream:
        for number, line in enumerate(stream, 1):
            if not line.strip() or line.startswith('#') or '\t' not in line:
                continue
            yield number, line.rstrip('\r\n').split('\t')


def build(data: Path, datasets: Path, imports):
    readings = defaultdict(set)
    for _, row in records(data / 'dicts/zi.dict.yaml'):
        readings[row[0]].add(row[1])

    added = {}
    skipped = 0
    for pack in ('brands', 'places', 'destinations'):
        path = datasets / pack / (pack + '.tsv')
        for index, line in enumerate(path.read_text(encoding='utf-8-sig').splitlines(), 1):
            if not line or line.startswith('#'):
                continue
            row = line.split('\t')
            if len(row) != 3:
                raise ValueError(f'{path}:{index}: expected name, reading and category')
            word, pinyin, category = row
            parts = pinyin.split(' ')
            if (not re.fullmatch(r'[一-鿿㐀-䶿]{2,32}', word) or not category
                    or len(parts) != len(word) or unicodedata.normalize('NFC', pinyin) != pinyin
                    or any(code not in readings[ch] for ch, code in zip(word, parts))):
                raise ValueError(f'{path}:{index}: unverified spelling {word} {pinyin}')
            if word in added:
                skipped += 1
                continue
            # Low weights for ambiguous names keep ordinary short words first.
            weight = 45 if len(word) == 2 else 180
            if pack == 'brands':
                weight = 120 if len(word) == 2 else 520
            if word == '吾悦':
                weight = 950
            added[word] = (pinyin, weight, category)

    # Only retain the candidate set, not a second copy of the whole dictionary.
    for name in [*imports, 'cree_professional']:
        for _, row in records(data / (name + '.dict.yaml')):
            if added.pop(row[0], None) is not None:
                skipped += 1
    if not added:
        raise ValueError("Empty destinations dictionary")
    counts = Counter()
    with (data / 'cree_places.dict.yaml').open('w', encoding='utf8', newline='\n') as out:
        out.write('---\nname: cree_places\nversion: "0.0.41"\nsort: by_weight\n...\n')
        for word, (pinyin, weight, category) in sorted(added.items()):
            out.write(f'{word}\t{pinyin}\t{weight}\n')
            counts[category] += 1
    return {'added': len(added), 'duplicates': skipped, 'categories': dict(sorted(counts.items()))}
