package.loaded["wanxiang/wanxiang"]={get_input_method_type=function() return "pinyin" end}
local f=dofile("presets/lua/punctuation_v022.lua")
Candidate=function(kind,start,finish,text,comment)return {type=kind,start=start,_end=finish,text=text,comment=comment}end
local function run(code,words,ascii,caret,schema)
 local ctx={input=code,caret_pos=caret or #code,get_option=function()return ascii or false end,
 composition={empty=function()return false end,back=function()return {start=0,_end=#code}end}}
 local env={engine={context=ctx,schema={schema_id=schema or "wanxiang"}}}
 f.init(env)
 local out={}
 yield=function(c)out[#out+1]=c.text end
 f.func({iter=function()local i=0;return function()i=i+1;if words[i]then return Candidate("phrase",0,#code,words[i],"")end end end},env)
 return table.concat(out,"|")
end
assert(run("douhao",{"逗号","，","都好"})=="逗号|，|,|都好")
assert(run("dunhao",{"顿号"})=="顿号|、")
assert(run("gantanhao",{"感叹号"})=="感叹号|！|!")
assert(run("jingtanhao",{"惊叹号"})=="惊叹号|！|!")
assert(run("wenhao",{"问号"})=="问号|？|?")
assert(run("douhao",{"逗号"},true)=="逗号")
assert(run("douhao",{"逗号"},false,2)=="逗号")
assert(run("douhao",{"douhao"},false,nil,"wanxiang_english")=="douhao")
assert(run("douha",{"都哈"})=="都哈")
for code,values in pairs(f.symbols) do assert(run(code,{"原候选"}):find(values[1],1,true))end
print("PASS: exact punctuation names, aliases, ASCII and partial input")
