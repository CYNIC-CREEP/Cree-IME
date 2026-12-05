"""Restore exact compiled V0.16 payload for the one packaging-only followup."""
import hashlib
from pathlib import Path, PureWindowsPath
import re
import shutil
import sys

MANIFEST_SHA = "b3d5cc373192b36cfac5561bb706fd84749c4d9540c670427a874ef6b65000d0"
def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def restore(src, dst):
    manifest = src / "SHA256.txt"
    assert digest(manifest) == MANIFEST_SHA, "prior manifest mismatch"
    seen = set()
    for line in manifest.read_text(encoding="utf-8-sig").splitlines():
        m = re.fullmatch(r"SHA256\s+([0-9A-F]{64})\s+.*?cree-compile-only\\(.+?)\s*", line)
        if not m:
            if line.startswith("SHA256 "):
                raise ValueError("malformed checksum")
            continue
        h, raw = m.groups()
        rel = PureWindowsPath(raw)
        assert not rel.is_absolute() and not rel.drive and all(x not in ("..", ".") for x in rel.parts)
        path = src.joinpath(*rel.parts)
        assert path.is_file() and not path.is_symlink() and digest(path) == h.lower(), raw
        assert rel.as_posix() not in seen
        seen.add(rel.as_posix())
    actual = {p.relative_to(src).as_posix() for p in src.rglob("*") if p.is_file()} - {"SHA256.txt"}
    assert seen == actual and len(seen) == 153, "incomplete artifact"
    required = {"CreeIMESettings.exe","WeaselSetup.exe","WeaselServer.exe","WeaselDeployer.exe","weasel.dll","weaselx64.dll","weasel.ime","weaselx64.ime","rime.dll","WinSparkle.dll"}
    assert required <= seen
    for name in required:
        shutil.copy2(src/name,dst/name)
    for folder in ("Win32", "cree-data"):
        target=dst/folder
        if folder=="cree-data" and target.exists():
            assert (target/"cree-manifest.json").is_file()
            shutil.rmtree(target)
        shutil.copytree(src/folder,target,dirs_exist_ok=True)
    print("Verified 153 exact compiled artifact files; restored previous build.")
if __name__=="__main__":
    restore(Path(sys.argv[1]),Path(sys.argv[2]))
