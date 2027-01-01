"""Conservative, original domain terms. Never alter existing upstream entries."""
from collections import defaultdict
import re, json, unicodedata
from ranking import plain
TONES = re.compile(r"^[a-zāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜüńňǹḿê]+$")

def legal_reading(part, readings):
    # Neutral tones can lose the accent in a compound (知识: zhī shi).
    # Preserve them only when this character has the same base syllable.
    return part in readings or (
        re.fullmatch('[a-züê]+',part) is not None and
        any(plain(part)==plain(code) for code in readings)
    )

def build(data, source):
    existing=set()
    syllables=set()
    readings=defaultdict(set)
    for p in (data/'dicts').glob('*.dict.yaml'):
        with p.open(encoding='utf-8-sig') as stream:
            for line in stream:
                if line.startswith('#') or '\t' not in line: continue
                a=line.rstrip('\r\n').split('\t')
                if len(a)>=2:
                    existing.add(a[0])  # do not change existing readings or weights
                    if p.name=='zi.dict.yaml' and len(a[0])==1:
                        readings[a[0]].add(a[1])
                        syllables.add(a[1])
    out=[]; skipped=[]; seen=set()
    for line in source.read_text(encoding='utf-8').splitlines():
        if not line or line.startswith('#'): continue
        fields=line.split('\t')
        if len(fields) not in (2,3):
            raise ValueError('Expected word, reading and optional initial weight')
        word,code=fields[:2]
        weight=fields[2] if len(fields)==3 else '100'
        if not re.fullmatch(r'[1-9][0-9]?|100',weight):
            raise ValueError(f'Invalid initial weight for {word}')
        code=unicodedata.normalize('NFC',code.strip())
        if not word or word in seen:
            raise ValueError(f'Empty or duplicate professional term: {word}')
        seen.add(word)
        parts=code.split()
        if len(word)!=len(parts) or not all(TONES.fullmatch(x) for x in parts):
            raise ValueError(f'Malformed professional reading for {word}: {code}')
        for char,part in zip(word,parts):
            if part not in syllables or not legal_reading(part,readings[char]):
                raise ValueError(f'Invalid reading for {word}: {char} = {part}')
        if word in existing: skipped.append(word); continue
        out.append(f'{word}\t{code}\t{weight}')
    header='---\nname: cree_professional\nversion: "0.0.14"\nsort: by_weight\n...\n'
    (data/'cree_professional.dict.yaml').write_text(header+'\n'.join(out)+'\n',encoding='utf-8')
    (data/'cree-professional.json').write_text(json.dumps({'curated':len(seen),'added':len(out),'skipped':len(skipped),'terms':out},ensure_ascii=False),encoding='utf-8')
    assert out, 'No new professional terms; check the corpus'
    return len(out)
