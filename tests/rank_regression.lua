-- Filter-only regression fixtures: not real librime accuracy/latency.
local learned={}
package.loaded["cree.chinese_priority"]={t={"他","她","它"}}
package.loaded["cree.english_common"]={hello=true,more=true}
package.loaded["cree.english_prefix"]={hel={"hello","help","helmet"},hello={"hello","hellos"}}
package.loaded["cree.extra_options"]={init=function() end,values=function() return nil end}
package.loaded["cree.english_learning"]={init=function() end,fini=function() end,lookup=function() return learned end}
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function() return "pinyin" end}
function Candidate(kind,start,finish,text,comment)
  return {type=kind,start=start,_end=finish,text=text,comment=comment}
end
local rank=dofile("presets/lua/rank.lua")
local function run(code,english,candidates,ascii,caret)
  local out={}
  yield=function(c) out[#out+1]=c end
  local ctx={input=code,caret_pos=caret or #code,composition={empty=function() return false end,back=function() return {start=0,_end=#code} end},get_option=function() return ascii or false end}
  local env={engine={context=ctx,schema={schema_id=english and "wanxiang_english" or "wanxiang"}}}
  rank.init(env)
  local input={iter=function()
    local i=0
    return function() i=i+1;return candidates[i] end
  end}
  rank.func(input,env)
  rank.fini(env)
  return out
end
local function c(word,kind,code) return Candidate(kind,0,#code,word,"") end
local mor=c("mor","english","mor")
local mr=c("默认","phrase","mor")
local second=c("末日","phrase","mor")
local out=run("mor",false,{mor,mr,second})
assert(out[1]==mr and out[2]==mor and out[3]==second,"Chinese raw fallback order")
local spaced=c("mor ","english","mor")
assert(run("mor",false,{spaced,mr})[1]==mr,"formatted English candidate cannot mask Chinese")
local user=c("mor","user_phrase","mor")
assert(run("mor",false,{user,mr})[1]==mr,"auto-learned rare Latin does not mask Han")
assert(run("mor",false,{user})[1]==user,"learned Latin retained without Han")
local explicit=c("mor","custom_phrase","mor")
assert(run("mor",false,{explicit,mr})[1]==explicit,"explicit custom priority")
local learnedtable=c("mor","user_table","mor")
assert(run("mor",false,{learnedtable,mr})[1]==mr,"learned table Latin display demotion")
local learnedhan=c("末日","user_phrase","mor")
assert(run("mor",false,{learnedhan,mr})[1]==learnedhan,"learned Han order preserved")
assert(run("mor",false,{mor})[1]==mor,"no Chinese fallback")
local more=c("more","english","more")
assert(run("more",false,{more,c("默认","phrase","more")})[1]==more,"common mixed word preserved")
assert(run("mor",false,{mor,mr},true)[1]==mor,"ASCII unchanged")
assert(run("mor",false,{mor,mr},false,1)[1]==mor,"mid-string editing unchanged")
local learnedcn=c("她","user_phrase","t")
assert(run("t",false,{learnedcn,c("他","phrase","t"),c("它","phrase","t")})[1]==learnedcn)
local raw=c("hel","completion","hel")
assert(run("hel",true,{raw})[1].text=="hello","prefix suggestion")
learned={"help"}
assert(run("hel",true,{raw})[1].text=="help","learned English first")
learned={}
local exact=c("hello","completion","hello")
assert(run("hello",true,{exact})[1]==exact,"exact English first")
local path=c("C:/x","completion","C:/x")
assert(run("C:/x",true,{path})[1]==path,"nonalphabetic untouched")
print("PASS: ranking fixture regression (16 cases)")
