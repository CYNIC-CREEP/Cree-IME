"""Offline model preflight tests. No network or real tokens."""
import importlib.util
import io
import json
from pathlib import Path
import unittest
from urllib.error import HTTPError, URLError

spec = importlib.util.spec_from_file_location("check_model_source", Path(__file__).resolve().parents[1] / "scripts/check_model_source.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

def release():
    return {"tag_name":"LTS","draft":False,"assets":[{"name":m.NAME,"browser_download_url":m.URL,"state":"uploaded","id":12,"size":2*1024*1024,"digest":"sha256:"+"a"*64}]}

def err(code, reason, headers=None):
    return HTTPError(m.API, code, reason, headers or {}, None)

class Response(io.BytesIO):
    def __init__(self, value, url=m.API):
        super().__init__(json.dumps(value).encode())
        self.url=url
    def geturl(self):
        return self.url

class Opener:
    def __init__(self,*items):
        self.items=list(items)
        self.requests=[]
    def open(self, req, timeout):
        self.requests.append(req)
        item=self.items.pop(0)
        if isinstance(item, Exception): raise item
        return item

class Tests(unittest.TestCase):
    def test_auth_and_validation(self):
        op=Opener(Response(release()))
        self.assertEqual(m.live("test-only",op),(12,2*1024*1024,"sha256:"+"a"*64))
        self.assertEqual(op.requests[0].get_header("Authorization"),"Bearer test-only")
        self.assertEqual(op.requests[0].full_url,m.API)
    def test_unauthenticated(self):
        op=Opener(Response(release()))
        m.live("",op)
        self.assertIsNone(op.requests[0].get_header("Authorization"))
    def test_rate_limit_retry_after(self):
        op=Opener(err(429,"rate limit",{"Retry-After":"75"}),Response(release()))
        delays=[]
        m.live("",op,delays.append,lambda:100)
        self.assertEqual(delays,[75])
    def test_rate_limit_reset(self):
        op=Opener(err(403,"rate limit",{"X-RateLimit-Remaining":"0","X-RateLimit-Reset":"220"}),Response(release()))
        delays=[]
        m.live("",op,delays.append,lambda:100)
        self.assertEqual(delays,[121])
    def test_long_limit_fails_closed(self):
        op=Opener(err(403,"rate limit",{"X-RateLimit-Remaining":"0","X-RateLimit-Reset":"1000"}))
        delays=[]
        with self.assertRaises(RuntimeError): m.live("",op,delays.append,lambda:100)
        self.assertEqual(delays,[])
        self.assertEqual(len(op.requests),1)
    def test_permission_denied_no_retry(self):
        op=Opener(err(403,"Forbidden"))
        with self.assertRaises(RuntimeError): m.live("",op,lambda _:self.fail("unexpected retry"))
    def test_transient(self):
        op=Opener(URLError("temporary"),err(503,"unavailable"),Response(release()))
        delays=[]
        m.live("",op,delays.append)
        self.assertEqual(delays,[2,4])
    def test_redirect_rejected(self):
        op=Opener(Response(release(),"https://example.org/"))
        with self.assertRaises(ValueError): m.live("test-only",op)
        self.assertIsNone(m.NoRedirect().redirect_request(m.make_request("test-only"),None,302,"",{},"https://example.org/"))
    def test_digest_rejected(self):
        r=release();r["assets"][0]["digest"]="bad"
        with self.assertRaises(ValueError): m.live("",Opener(Response(r)))
    def test_wrong_asset_rejected(self):
        r=release();r["assets"][0]["browser_download_url"]="https://example.org/model"
        with self.assertRaises(ValueError): m.live("",Opener(Response(r)))
if __name__=="__main__":
    unittest.main(verbosity=2)
