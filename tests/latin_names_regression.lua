package.loaded["wanxiang/wanxiang"]={get_input_method_type=function()return "pinyin" end}
local f=dofile("presets/lua/latin_names_v025.lua")
local function run(code,words,ascii,caret,schema)
 local ctx={input=code,caret_pos=caret or #code,get_option=function()return ascii end,
 composition={empty=function()return false end,back=function()return {start=0,_end=#code}end}}
 local env={engine={context=ctx,schema={schema_id=schema or "wanxiang"}}}
 Candidate=function(kind,a,b,text,comment)return {type=kind,start=a,_end=b,text=text,comment=comment}end
 local out={}
 yield=function(c)out[#out+1]=c.text end
 f.func({iter=function()local i=0;return function()i=i+1;local w=words[i];if w then return {text=w,start=0,_end=#code}end end end},env)
 return table.concat(out,"|")
end
assert(run("github",{"原候选","其他","github"})=="原候选|其他|GitHub|github")
assert(run("chatgpt",{"ChatGPT","chatgpt"})=="ChatGPT|chatgpt")
assert(run("python",{"Python","其他","Python"})=="Python|其他")
assert(run("pytho",{"pytho"})=="pytho")
assert(run("python",{"python"},true)=="python")
assert(run("python",{"python"},false,3)=="python")
assert(run("python",{"python"},false,nil,"wanxiang_english")=="python")
print("PASS: exact Latin name aliases, native order, no prefix or English-mode replacement")
