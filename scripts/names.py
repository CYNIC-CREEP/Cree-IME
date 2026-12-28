"""Offline surname/given-name indices. No materialized random dictionary."""
from collections import defaultdict
from pathlib import Path
import re
from ranking import rows, plain, lua_table, compact_table


def install(data: Path, source: Path, schema: dict):
    zi = defaultdict(set)
    for row in rows(data / 'dicts/zi.dict.yaml'):
        zi[row[0]].add(row[1])
    families, given, examples = (defaultdict(list) for _ in range(3))
    groups = {'姓': families, '名': given, '姓名': examples}
    unique = set()
    for row in rows(source / 'seed.tsv'):
        category, word, code = row
        syllables = code.split(' ')
        if (category not in groups or (category, word) in unique
                or len(word) != len(syllables) or not re.fullmatch('[一-鿿]{1,8}', word)
                or any(s not in zi[ch] for ch, s in zip(word, syllables))):
            raise ValueError(f'Invalid name component {word} {code}')
        unique.add((category, word))
        groups[category][plain(code).replace(' ', '')].append(word)
    public = defaultdict(dict)
    for name in ('mingren', 'yiren'):
        for row in rows(data / ('dicts/' + name + '.dict.yaml')):
            if len(row) < 3:
                continue
            word, code, weight = row[:3]
            keys = code.split()
            if (not re.fullmatch('[一-鿿]{2,12}', word) or len(keys) != len(word)
                    or any(s not in zi[ch] for ch, s in zip(word, keys))):
                continue
            key = plain(code).replace(' ', '')
            if not re.fullmatch('[a-z]+', key):
                continue
            public[key][word] = max(public[key].get(word, 0), int(weight) if weight.isdigit() else 0)
    # Loaded only on an explicit /rm query. Never rank this whole index in
    # normal Chinese composition, or insert surname products into the trie.
    index = {key: sorted(words, key=lambda w: (-words[w], w)) for key, words in public.items()}
    out = data / 'lua/cree'
    for name, table in [('families', families), ('given', given), ('examples', examples)]:
        (out / f'name_{name}.lua').write_text(lua_table(table), encoding='utf8', newline='\n')
    (out / 'name_public.lua').write_text(compact_table(index), encoding='utf8', newline='\n')
    (data / 'cree_names.yaml').write_text('version: 1\nentries: []\n', encoding='utf8', newline='\n')
    schema['cree_name_directory'] = {'__include': 'cree_names:/entries'}
    schema['engine']['translators'].append('lua_translator@*cree.names*T')
    filters = schema['engine']['filters']
    filters.insert(filters.index('lua_filter@*wanxiang.super_sequence*F'), 'lua_filter@*cree.names*F')
    size = lambda group: sum(map(len, group.values()))
    return dict(families=size(families), given=size(given), examples=size(examples),
                combinations=size(families)*size(given), public_readings=size(index))
