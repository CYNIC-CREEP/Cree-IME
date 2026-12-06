"""Versioned Cree diagnostic overlay; never modify an upstream runtime asset."""
from pathlib import Path

SOURCE = Path('lua/wanxiang/super_sequence.lua')
TARGET = Path('lua/cree/sequence_v020.lua')
NEEDLE = b'    local records, has_active = load_input_records(state, adjust_code)'
PROBE = b'''    if adjust_code == "mor" and env.engine.schema.config:get_bool("cree_rank/diagnostic") and log and log.info and not env.cree_probe_logged then
        env.cree_probe_logged = true
        log.info("Cree rank v020 fixed probe: manual_sequence_active=" .. tostring(has_active))
    end'''


def install_sequence_overlay(data, schema):
    """Copy the upstream module with one bounded probe; P and F share one module."""
    source = (data / SOURCE).read_bytes()
    if source.count(NEEDLE) != 1:
        raise ValueError('Upstream sequence contract changed')
    newline = b'\r\n' if b'\r\n' in source else b'\n'
    patched = source.replace(NEEDLE, NEEDLE + newline + PROBE.replace(b'\n', newline), 1)
    hooks = []
    for section, kind, suffix in [('processors', 'processor', 'P'), ('filters', 'filter', 'F')]:
        entries = schema['engine'][section]
        old = f'lua_{kind}@*wanxiang.super_sequence*{suffix}'
        new = f'lua_{kind}@*cree.sequence_v020*{suffix}'
        if entries.count(old) != 1 or new in entries:
            raise ValueError(f'Unexpected sequence hook: {section}')
        hooks.append((entries, entries.index(old), new))
    target = data / TARGET
    if target.exists():
        raise ValueError('Refuse to overwrite sequence overlay')
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(patched)
    for entries, index, new in hooks:
        entries[index] = new
