"""Bounded official LTS metadata check. Never download or publish a model."""
import json
import math
import os
import re
import time
import urllib.request
from urllib.error import HTTPError, URLError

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

MAX_WAIT = 180
ATTEMPTS = 4

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        # Do not forward the CI token, even on an unexpected redirect.
        return None

def make_request(token):
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "Cree-IME-CI",
    }
    if token:
        headers["Authorization"] = "Bearer " + token
    return urllib.request.Request(API, headers=headers)

def retry_delay(error, attempt, now):
    if isinstance(error, HTTPError):
        headers = error.headers or {}
        remaining = headers.get("X-RateLimit-Remaining", headers.get("x-ratelimit-remaining"))
        retry_after = headers.get("Retry-After", headers.get("retry-after"))
        limited = error.code == 429 or (error.code == 403 and (
            remaining == "0" or retry_after is not None or "rate limit" in str(error.reason).lower()))
        if not limited and error.code not in (500, 502, 503, 504):
            return None
        delay = 60 * (2 ** attempt) if limited else 2 * (2 ** attempt)
        if retry_after is not None:
            try:
                value = float(retry_after)
                if not math.isfinite(value) or value < 0:
                    return None
                delay = max(delay, value) if limited else max(2, value)
            except (ValueError, TypeError):
                return None
        if remaining == "0":
            try:
                reset = float(headers.get("X-RateLimit-Reset", headers.get("x-ratelimit-reset", "")))
                if not math.isfinite(reset):
                    return None
                delay = max(delay, reset - now + 1)
            except (ValueError, TypeError):
                return None
        return delay
    if isinstance(error, (URLError, TimeoutError)):
        return 2 * (2 ** attempt)
    return None

def live(token=None, opener=None, sleep=time.sleep, clock=time.time):
    if token is None:
        token = os.environ.get("CREE_MODEL_API_TOKEN", "")
    opener = opener or urllib.request.build_opener(NoRedirect())
    waited = 0
    for attempt in range(ATTEMPTS):
        try:
            with opener.open(make_request(token), timeout=25) as response:
                if response.geturl() != API:
                    raise ValueError("unexpected metadata redirect")
                data = response.read(1024*1024+1)
            if len(data) > 1024*1024:
                raise ValueError("official metadata too large")
            manifest = validate(json.loads(data))
            print("Official LTS manifest:", manifest)
            return manifest
        except (HTTPError, URLError, TimeoutError) as error:
            delay = retry_delay(error, attempt, clock())
            if delay is None or attempt == ATTEMPTS - 1 or waited + delay > MAX_WAIT:
                raise RuntimeError("Official metadata unavailable; refusing to bypass validation") from error
            print(f"Official metadata temporarily unavailable; retry in {delay:.0f}s")
            sleep(delay)
            waited += delay
if __name__ == "__main__":
    live()
