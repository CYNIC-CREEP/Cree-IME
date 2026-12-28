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

# Only syllables, never global substitution on raw input. Use Rime's fuzzy
# penalty to keep actual lu/nu and personal ordering ahead of compatible hits.
UV_RULES = (
    'fuzz/^([nl])u$/$1v/',
    'fuzz/^([nl])v$/$1u/',
    'fuzz/^([jqxy])u(e|an|n)$/$1v$2/',
    'fuzz/^([bpmfdtgkhzcsrw]|[zcs]h)u$/$1v/',
    'fuzz/^([bpmfdtgnlkhzcsr]|[zcs]h)u(a|ai|an|ang|i|n|o)$/$1v$2/',
    'fuzz/^([a-z]*[io])u$/$1v/',
)

def install_aliases(schema):
    # The built-in slash recognizer already accepts alphabetic names. Keep
    # super_symbols loaded for /emoji?x, /emoji.x and original /fh entries.
    translators = schema['engine']['translators']
    translators.insert(translators.index('punct_translator'), 'lua_translator@*cree.quick_expression')
    filters = schema['engine']['filters']
    filters.insert(filters.index('lua_filter@*wanxiang.custom_phrase'), 'lua_filter@*cree.uv_priority')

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
    strict_basic = original + rules(BASIC)
    enhanced_rules = rules(ENHANCED)
    basic = strict_basic + list(UV_RULES)
    enhanced = basic + enhanced_rules
    output = {'off': {'__append': original[:boundary]},
              'basic': {'__append': basic},
              'enhanced': {'__append': enhanced},
              'basic_strict': {'__append': strict_basic},
              'enhanced_strict': {'__append': strict_basic + enhanced_rules}}
    write(data/'cree_pinyin_algebra.yaml',output)
    return output
