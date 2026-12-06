package.loaded["cree.chinese_abbreviations"]={nh={"你好","您好"},wm={"我们"},srf={"输入法"}}
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function()return "pinyin" end}
local f=dofile("presets/lua/abbreviation_v023.lua")
local function run(code,words,ascii,caret)
 local ctx={input=code,caret_pos=caret or #code,get_option=function()return ascii or false end,
 composition={empty=function()return false end,back=function()return {start=0,_end=#code}end}}
 local env={engine={context=ctx,schema={schema_id="wanxiang"}}}
 local out={}
 yield=function(c)out[#out+1]=c.text end
 f.func({iter=function()local i=0;return function()i=i+1;local w=words[i];if w then return {text=w[1],type=w[2] or "phrase",start=0,_end=#code}end end end},env)
 return table.concat(out,"|")
end
assert(run("nh",{{"年华"},{"你好"},{"您好"}})=="你好|您好|年华")
assert(run("nh",{{"年华","user_phrase"},{"你好"}})=="年华|你好")
assert(run("nh",{{"年华"},{"你好"},{"女孩","custom_phrase"}})=="女孩|你好|年华")
assert(run("nh",{{"年华"}})=="年华")
assert(run("nihao",{{"你好"},{"年华"}})=="你好|年华")
assert(run("nh",{{"年华"},{"你好"}},true)=="年华|你好")
assert(run("nh",{{"年华"},{"你好"}},false,1)=="年华|你好")
print("PASS: exact initials, genuine candidates, learning/custom and partial-input guards")
