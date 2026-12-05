"""Conservative, original domain terms. Never alter existing upstream entries."""
from pathlib import Path
import re, json, unicodedata
TONES = re.compile(r"^[a-zāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜüńňǹḿê]+$")
def build(data, source):
    existing=set()
    syllables=set()
    for p in (data/'dicts').glob('*.dict.yaml'):
        for line in p.open(encoding='utf-8-sig'):
            if line.startswith('#') or '\t' not in line: continue
            a=line.rstrip('\r\n').split('\t')
            if len(a)>=2:
                existing.add(a[0])  # do not change existing readings or weights
                if p.name=='zi.dict.yaml': syllables.update(a[1].split())
    out=[]; skipped=[]; seen=set()
    for line in source.read_text(encoding='utf-8').splitlines():
        if not line or line.startswith('#'): continue
        word,code=line.split('\t')
        code=unicodedata.normalize('NFC',code.strip())
        assert word not in seen, word
        seen.add(word)
        assert len(word)==len(code.split()) and all(TONES.fullmatch(x) for x in code.split()), (word,code)
        if word in existing: skipped.append(word); continue
        if not all(s in syllables for s in code.split()):
            skipped.append(word); continue
        out.append(f'{word}\t{code}\t100')
    header='---\nname: cree_professional\nversion: "0.0.14"\nsort: by_weight\n...\n'
    (data/'cree_professional.dict.yaml').write_text(header+'\n'.join(out)+'\n',encoding='utf-8')
    (data/'cree-professional.json').write_text(json.dumps({'curated':len(seen),'added':len(out),'skipped':len(skipped),'terms':out},ensure_ascii=False),encoding='utf-8')
    assert out, 'No new professional terms; check the corpus'
    return len(out)
