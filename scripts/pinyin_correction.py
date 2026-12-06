"""Build bounded, reversible pinyin profiles without altering upstream assets."""
import re
from ranking import rows, plain

MARKER = r'derive/(.+)(\d)/$1/'
BASIC = (
    ('tian','tain'), ('nian','nain'), ('dian','dain'), ('lian','lain'),
    ('jian','jain'), ('qian','qain'), ('xian','xain'), ('bian','bain'),
    ('pian','pain'), ('mian','main'), ('hao','haoo'), ('guo','guoo'),
)
ENHANCED = (
    ('hao','hap'), ('hao','hso'), ('chang','chsng'), ('shi','shj'),
    ('xue','xur'), ('xian','xiam'), ('xiang','xisng'), ('shang','shsng'),
    ('zhong','zhomg'), ('guo','gup'), ('zai','zsi'), ('ming','mimg'),
    ('qing','qimg'), ('shuo','shup'), ('wen','wem'), ('gong','gomg'),
    ('cheng','chemg'), ('zhen','zhem'), ('xie','xir'),
)

def build_profiles(data, read, write):
    original = list(read(data/'wanxiang_algebra.yaml')['base']['全拼']['__append'])
    if original.count(MARKER) != 1:
        raise ValueError('Upstream pinyin algebra boundary changed')
    boundary = original.index(MARKER) + 1
    # Preserve the entire spelling/tonal/abbreviation prefix in every mode.
    canonical = {plain(r[1]) for r in rows(data/'dicts/zi.dict.yaml')
                 if len(r)>=3 and r[2].isdigit() and len(r[0])==1}
    aliases = set()
    def rules(pairs):
        result = []
        for correct, typo in pairs:
            if (not re.fullmatch('[a-z]{3,7}',correct)
                or not re.fullmatch('[a-z]{3,7}',typo)
                or correct not in canonical or typo in canonical or typo in aliases):
                raise ValueError(f'Invalid or ambiguous correction: {correct} -> {typo}')
            aliases.add(typo)
            # Fuzzy penalty: valid ordinary readings should rank ahead of new aliases.
            result.append(f'fuzz/^{correct}$/{typo}/')
        return result
    basic = original + rules(BASIC)
    enhanced = basic + rules(ENHANCED)
    output = {'off': {'__append': original[:boundary]},
              'basic': {'__append': basic},
              'enhanced': {'__append': enhanced}}
    write(data/'cree_pinyin_algebra.yaml',output)
    return output
