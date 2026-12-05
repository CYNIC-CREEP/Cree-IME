"""Early, bounded public LTS metadata check; never downloads or publishes a model."""
import json
import re
import time
import urllib.request
from urllib.error import URLError

API = "https://api.github.com/repos/amzxyz/rime-wanxiang-data/releases/tags/LTS"
NAME = "wanxiang-lts-zh-hans.gram"
URL = "https://github.com/amzxyz/rime-wanxiang-data/releases/download/LTS/" + NAME
MAX = 1024 * 1024 * 1024

def validate(release):
    if release.get("tag_name") != "LTS" or release.get("draft") is not False:
        raise ValueError("unexpected official release")
    matches = [a for a in release.get("assets", []) if a.get("name") == NAME]
    if len(matches) != 1:
        raise ValueError("expected exactly one official simplified Chinese asset")
    asset = matches[0]
    if (asset.get("browser_download_url") != URL or asset.get("state") != "uploaded"
            or type(asset.get("id")) is not int or asset["id"] <= 0
            or type(asset.get("size")) is not int or not 1024*1024 <= asset["size"] <= MAX
            or not re.fullmatch(r"sha256:[0-9a-f]{64}", asset.get("digest") or "")):
        raise ValueError("official asset size, digest or identity invalid")
    return asset["id"], asset["size"], asset["digest"]

def live():
    request = urllib.request.Request(API, headers={
        "Accept": "application/vnd.github+json", "User-Agent": "Cree-IME-CI",
        "Cache-Control": "no-cache",
    })
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=25) as response:
                if response.geturl() != API:
                    raise ValueError("unexpected metadata redirect")
                data = response.read(1024*1024+1)
            if len(data) > 1024*1024:
                raise ValueError("official metadata too large")
            print("Official LTS manifest:", validate(json.loads(data)))
            return
        except (URLError, TimeoutError):
            if attempt == 2:
                raise
            time.sleep(2)
if __name__ == "__main__":
    live()
