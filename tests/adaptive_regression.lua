package.loaded["cree.chinese_mixed_v024"]={nih={"你好"},wmen={"我们"}}
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function()return "pinyin" end}
local M=dofile("presets/lua/adaptive_v024.lua")
local commit
local reset_marker=""
local ctx={input="",caret_pos=0,get_option=function()return false end,get_property=function(_,key)if key=="cree_recent_reset" then return reset_marker end;return "tsf" end,
 composition={empty=function()return false end},
 commit_notifier={connect=function(_,f)commit=f;return {disconnect=function()end}end}}
ctx.composition.back=function()return {start=0,_end=#ctx.input}end
local env={engine={context=ctx,schema={schema_id="wanxiang",config={get_bool=function()return true end}}}}
M.init(env)
local function run(code,words)
 ctx.input=code;ctx.caret_pos=#code
 local out={}
 yield=function(c)out[#out+1]=c.text end
 M.func({iter=function()local i=0;return function()i=i+1;local w=words[i];if w then return {text=w[1],type=w[2] or "phrase",start=0,_end=#code}end end end},env)
 return table.concat(out,"|")
end
assert(run("nih",{{"拟好"},{"你好"}})=="你好|拟好")
assert(run("nih",{{"拟好","user_phrase"},{"你好"}})=="拟好|你好")
assert(run("nih",{{"拟好"}})=="拟好")
for _=1,2 do
 assert(run("nihao",{{"你好"},{"拟好"}})=="你好|拟好")
 ctx.get_commit_text=function()return "拟好" end;commit(ctx)
end
assert(run("nihao",{{"你好"},{"拟好"}})=="拟好|你好")
env.tick=env.tick+65
assert(run("nihao",{{"你好"},{"拟好"}})=="你好|拟好")
for _=1,2 do
 run("nihao",{{"你好"},{"拟好"}});commit(ctx)
end
assert(run("nihao",{{"你好"},{"拟好"}})=="拟好|你好")
reset_marker="new"
assert(run("nihao",{{"你好"},{"拟好"}})=="你好|拟好")
local pair={{"你好"},{"拟好"}}
local function choose(text)
 run("nihao",pair)
 ctx.get_commit_text=function()return text end
 commit(ctx)
end
for _=1,3 do choose("拟好") end
choose("你好")
assert(run("nihao",pair)=="拟好|你好")
assert(run("nihao",{{"你好","custom_phrase"},{"拟好"}})=="你好|拟好")
assert(run("nihao",{{"你好","user_phrase"},{"拟好"}})=="你好|拟好")
assert(run("nihao",{{"你好"}})=="你好")
choose("你好");choose("你好")
assert(run("nihao",pair)=="你好|拟好")
for i=1,256 do
 local code=string.char(97+i%26,97+math.floor(i/26))
 run(code,pair)
 commit(ctx)
end
assert(env.size==128 and env.recent.nihao==nil)
env.learning=false
assert(run("nihao",{{"你好"},{"拟好"}})=="你好|拟好")
M.fini(env)
print("PASS mixed genuine candidates, native learning precedence, scoped recency/decay")
