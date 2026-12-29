"""Sync release metadata from settings/package.json. Default to check-only."""
import argparse
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def release_labels(version):
    match = re.fullmatch(r'((?:0|[1-9]\d*)(?:\.(?:0|[1-9]\d*)){2})(?:-(alpha|beta|rc)\.([1-9]\d*))?', version)
    if not match:
        raise ValueError('Expected x.y.z or x.y.z-<alpha|beta|rc>.n')
    base, channel, serial = match.groups()
    if any(int(part) > 65535 for part in [*base.split('.'), serial or '0']):
        raise ValueError('Each PE version component must fit in 16 bits')
    stage = {'alpha': 'Alpha', 'beta': 'Beta', 'rc': 'RC'}.get(channel)
    display = 'V' + base + (f' {stage} {serial}' if stage else '')
    file_label = 'V' + base + (f'-{stage}.{serial}' if stage else '')
    return display, file_label, base + '.' + (serial or '0')


def mirrors(version):
    label, file_label, pe = release_labels(version)
    name = 'Cree IME ' + label
    # tauri-build takes the fourth numeric PE component from build metadata.
    tauri_version = version + ('+' + pe.split('.')[-1] if '-' in version else '')
    return {
        'settings/src-tauri/Cargo.toml': [(r'^version = "[^"]+"', f'version = "{version}"', 1)],
        'settings/src-tauri/tauri.conf.json': [
            (r'"version": "[^"]+"', f'"version": "{tauri_version}"', 1),
            (r'"title": "[^"]+"', f'"title": "{name}"', 1)],
        'cree/build.bat': [
            (fr'^(if not defined VERSION_{key} set VERSION_{key}=)\d+', fr'\g<1>{part}', 1)
            for key, part in zip(('MAJOR', 'MINOR', 'PATCH'), pe.split('.'))] + [
                (r'^(if not defined CREE_BUILD set CREE_BUILD=)\d+', r'\g<1>' + pe.split('.')[-1], 1)],
        'cree/wizard/CreeWizard.cpp': [(r'Version\[\]=L"[^"]+"', f'Version[]=L"{label}"', 1)],
        'cree/output/install-cree.nsi': [
            (r'^Name "Cree IME [^"]+"', f'Name "{name}"', 1),
            (r'Cree-IME-V[^"]+-Setup\.exe', f'Cree-IME-{file_label}-Setup.exe', 1),
            (r'^VIProductVersion "[^"]+"', f'VIProductVersion "{pe}"', 1),
            (r'^(VIAddVersionKey "(?:Product|File)Version") "[^"]+"', fr'\1 "{pe}"', 2),
            (r'^VIAddVersionKey "FileDescription" "[^"]+"', f'VIAddVersionKey "FileDescription" "{name} installer"', 1),
            (r'"DisplayName" "Cree IME [^"]+"', f'"DisplayName" "{name}"', 2),
            (r'"DisplayVersion" "V[^"]+"', f'"DisplayVersion" "{label}"', 2)],
        'cree/CREE-README.txt': [
            (r'Cree IME V[^\r\n]+', name, 1),
            (r'/tree/v[^\r\n]+', '/tree/v' + version, 1)]
    }


def sync(write=False):
    version = json.loads((ROOT / 'settings/package.json').read_text(encoding='utf-8'))['version']
    pending = {}
    for filename, patterns in mirrors(version).items():
        path = ROOT / filename
        old = text = path.read_bytes().decode('utf-8')
        for pattern, replacement, expected in patterns:
            text, count = re.subn(pattern, replacement, text, flags=re.MULTILINE)
            if count != expected:
                raise ValueError(f'{filename}: expected {expected} matches for {pattern}, got {count}')
        if text != old:
            pending[path] = text
    if pending and not write:
        raise ValueError('Release metadata mismatch: ' + ', '.join(p.name for p in pending))
    for path, text in pending.items():
        path.write_bytes(text.encode('utf-8'))
    return version


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true', help='Update current labels only, never historical upgrade baselines')
    print('Cree IME ' + release_labels(sync(parser.parse_args().write))[0])
