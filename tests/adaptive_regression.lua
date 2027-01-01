package.loaded["cree.chinese_mixed_v024"]={nih={"你好"},wmen={"我们"}}
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function()return "pinyin" end}
local M=dofile("presets/lua/adaptive_v024.lua")
local commit,unhandled,updated
local reset_marker,focus,now,learning="","",1000,true
local status="kConfirmed"
rime_api={get_time_ms=function()return now end}
local ctx={input="",caret_pos=0,get_option=function()return false end,
 get_property=function(_,key)
   if key=="cree_recent_reset" then return reset_marker end
   if key=="cree_recent_focus" then return focus end
   return "tsf"
 end,
 composition={empty=function()return false end},
 commit_notifier={connect=function(_,f)commit=f;return {disconnect=function()commit=nil end}end},
 update_notifier={connect=function(_,f)updated=f;return {disconnect=function()updated=nil end}end},
 unhandled_key_notifier={connect=function(_,f)unhandled=f;return {disconnect=function()unhandled=nil end}end}}
ctx.composition.back=function()return {start=0,_end=#ctx.input,status=status}end
ctx.is_composing=function(c)return c.input~="" end
local env={engine={context=ctx,schema={schema_id="wanxiang",config={get_bool=function()return learning end}}}}
M.init(env)
local function run(code,words)
 ctx.input=code;ctx.caret_pos=#code
 if updated then updated(ctx) end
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

-- Confirm the full lookahead contract and measure access to the fields
-- provided by librime. A custom phrase may legally arrive at position 48.
do
 local reads,rows,access
 local function setup(n,kind)
   rows={};access=0
   for i=1,80 do
     local data={text=i==n and "拟好" or "示例"..i,type="phrase",start=0,_end=5}
     if i==1 and kind then data.type=kind end
     rows[i]=setmetatable({},{__index=function(_,k)
       access=access+1
       return data[k]
     end})
   end
 end
 local function stream()
   ctx.input="nihao";ctx.caret_pos=5
   reads=0
   local input={iter=function()return function()reads=reads+1;return rows[reads]end end}
   yield=coroutine.yield
   return coroutine.wrap(function()M.func(input,env)end)
 end
 local function verify(expected)
   local next=stream()
   for i=1,#rows do
     assert(next()==rows[expected[i] or i],"candidate or tail changed at "..i)
     if i==6 then assert(reads==48 and access<=48*4,"excessive read of candidate fields") end
   end
   assert(next()==nil)
 end

 reset_marker="fixture"
 choose("拟好");choose("拟好")
 setup(1);verify({})
 setup(3,"user_table");verify({1,3,2})
 setup(3,"user_phrase");verify({1,3,2})
 setup(3);verify({3,1,2})
 setup(49);verify({}) -- promotion never extends beyond the bounded window
 setup(0);verify({}) -- absent target must not be synthesized
 setup(3)
 rows[48]={text="保留",type="custom_phrase",start=0,_end=5}
 rows[2]={text="拟好",type="phrase",start=0,_end=4}
 local expected={48,3,1,2}
 for i=5,48 do expected[i]=i-1 end
 verify(expected)

 -- Resuming an earlier stream after a newer composition starts must not
 -- contaminate the set of candidates eligible for learning for the new code.
 local function deferred()
   local i=0
   yield=coroutine.yield
   ctx.input="abcde";ctx.caret_pos=5
   local next=coroutine.wrap(function()
     M.func({iter=function()return function()
       i=i+1
       if i<=2 then return {text=i==1 and "已选" or "旧项",type="phrase",start=0,_end=5} end
     end end},env)
   end)
   assert(next().text=="已选")
   return next
 end
 local previous=deferred()
 run("other",{{"新项"}})
 yield=coroutine.yield
 assert(previous().text=="旧项")
 assert(env.present["新项"] and not env.present["旧项"])
 reset_marker="capacity"
end
for i=1,256 do
 local code=string.char(97+i%26,97+math.floor(i/26))
 run(code,pair)
 commit(ctx)
end
assert(env.size==128 and env.recent.nihao==nil)

-- Confirmed selections only. The caller still receives the original key.
local function unhandled_key(key,modifier,release)
 assert(unhandled(ctx,{keycode=key or 0xff08,modifier=modifier or 0,
                        release=function()return release or false end})==nil)
end
local function idle()
 ctx.input="";ctx.caret_pos=0;updated(ctx)
end
-- At capacity, undo also restores the evicted preference and its exact age.
local existing={}
for k,v in pairs(env.recent) do existing[k]=v end
local tick=env.tick
choose("拟好");idle()
assert(env.tick==tick+1 and env.recent.nihao)
unhandled_key()
assert(env.size==128 and env.tick==tick and not env.recent.nihao)
for k,v in pairs(existing) do assert(env.recent[k]==v) end

reset_marker="undo"
choose("拟好");idle()
local once=env.recent.nihao
choose("拟好");idle()
assert(env.recent.nihao.first.count==2)
unhandled_key(32,1<<30,true)
now=now+3000
unhandled_key()
assert(env.recent.nihao==once and env.tick==1)
unhandled_key()
assert(env.recent.nihao==once)
assert(run("nihao",pair)=="你好|拟好")
choose("拟好");idle()
now=now+3001
unhandled_key()
assert(run("nihao",pair)=="拟好|你好")
-- Keep a stronger existing preference, including both scores and tie order.
choose("你好");idle()
local before=env.recent.nihao
choose("你好");idle();unhandled_key()
assert(env.recent.nihao==before)
assert(run("nihao",pair)=="拟好|你好")
for _,interrupt in ipairs({
 function()unhandled_key(0xff08,4)end,  -- Ctrl+BackSpace
 function()unhandled_key(0xff51)end,   -- move caret
 function()focus="another"end,
 function()ctx.input="x";updated(ctx);idle()end, -- edit and clear
 function()ctx.input="x";unhandled_key();idle()end,
 function()ctx.get_commit_text=function()return "。"end;commit(ctx)end,
 function()reset_marker="fresh"end
})do
 choose("拟好");idle()
 local accepted=env.recent.nihao
 interrupt();unhandled_key()
 assert(env.recent.nihao==accepted and not env.undo)
end
assert(run("nihao",pair)=="你好|拟好" and env.size==0)
status="kGuess";choose("拟好");idle()
assert(env.tick==0 and not env.undo)
status="kConfirmed"
env.learning=false
assert(run("nihao",{{"你好"},{"拟好"}})=="你好|拟好")
M.fini(env)
assert(not commit and not unhandled and not updated and not env.undo)
learning=false
M.init(env)
assert(not commit and not unhandled and not updated)
assert(run("nihao",pair)=="你好|拟好")
M.fini(env)
print("PASS: confirmed-only immediate undo, interruption, expiry, bounded cache and notifier cleanup")
print("PASS mixed genuine candidates, native learning precedence, scoped recency/decay")
