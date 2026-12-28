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
for key,expected in pairs({vscode="VS Code",photoshop="Photoshop",deepseek="DeepSeek",
  codex="Codex",GitHub="GitHub",weixin="WeChat",woyongpython="我用Python",
  githubxiangmu="GitHub项目",dakaivscode="打开VS Code",excelbiaoge="Excel表格"}) do
  local original=key==expected and "" or "|"..key
  if key=="woyongpython" or key=="githubxiangmu" or key=="dakaivscode" or key=="excelbiaoge" then
    assert(run(key,{"原词","次选",key})==expected.."|原词|次选"..original,key)
  else
    assert(run(key,{"原词","次选",key})=="原词|次选|"..expected..original,key)
  end
end
assert(run("photoshop",{"photoshop","配合"})=="Photoshop|photoshop|配合")
assert(run("codexx",{"原词"})=="原词")
assert(run("dakaivscode",{"词"},true)=="词")
assert(run("woyongpython",{"词"},false,3)=="词")
assert(run("githubxiangmu",{"词"},false,nil,"wanxiang_english")=="词")
print("PASS: exact Latin name aliases, native order, no prefix or English-mode replacement")
