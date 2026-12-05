local l=dofile("presets/lua/english_learning.lua")
local cb,closed,updates=nil,0,0
local entries={{text="hello",commit_count=3},{text="helmet",commit_count=2},{text="help",commit_count=1}}
local ctx={input="hel",app="notepad.exe",commit="hello",commit_notifier={connect=function(_,fn) cb=fn;return {disconnect=function() closed=closed+1 end} end}}
function ctx:get_property(k) return k=="client_type" and "tsf" or self.app end
function ctx:get_option() return false end
function ctx:get_commit_text() return self.commit end
function Memory() return {update_userdict=function(_,e,n) assert(e.custom_code=="hello " and n==1);updates=updates+1 end,user_lookup=function()return true end,iter_user=function()local i=0;return function()i=i+1;return entries[i] end end,disconnect=function()closed=closed+1 end} end
function DictEntry()return {}end
local env={engine={context=ctx,schema={}}}
l.init(env);assert(cb);cb(ctx);assert(updates==1)
ctx.commit="hello world";cb(ctx);assert(updates==1)
ctx.commit="hello";ctx.app="chrome.exe";cb(ctx);assert(updates==1);assert(#l.lookup(env,"hel")==0)
ctx.app="notepad.exe";local x=l.lookup(env,"hel");assert(x[1]=="hello" and x[2]=="helmet" and #x==2)
assert(#l.lookup(env,"he")==0)
l.fini(env);assert(closed==2)
print("PASS: English learning commit, scope, bounded lookup and cleanup (mock Rime)")
