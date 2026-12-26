-- Same sequence as the installed repeated-toggle regression, including
-- the adjacent case where the underlying formatter is explicitly customized.
local run="1"
local ctx={get_property=function() return run end}
local env={engine={context=ctx}}
package.loaded["cree.english_format"]={F={
  init=function(e)e.prev_commit_is_eng=false;e.memory={}end,
  func=function(word,e)return (e.prev_commit_is_eng and " " or "")..word end,
  fini=function(e)e.done=true end
}}
local f=dofile("presets/lua/english_boundary.lua")
f.init(env)
assert(f.func("hello",env)=="hello")
env.prev_commit_is_eng=true;env.last_commit_time=27;env.memory.hell="hello"
assert(f.func("world",env)==" world")
run="2"
assert(f.func("hello",env)=="hello")
assert(not env.memory.hell and env.last_commit_time==0)
env.prev_commit_is_eng=true
assert(f.func("world",env)==" world")
f.fini(env)
assert(env.done)
print("PASS: preserve explicit formatter behavior, clear cached prefixes on Shift")
