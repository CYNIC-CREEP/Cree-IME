-- Explicit, exact Latin technology-name aliases in Chinese pinyin only.
-- These are optional candidates, never automatic text replacement.
local wx=require("wanxiang/wanxiang")
local names={python="Python",github="GitHub",chatgpt="ChatGPT",
 javascript="JavaScript",typescript="TypeScript",pytorch="PyTorch",
 numpy="NumPy",openai="OpenAI",vscode="VS Code",fastapi="FastAPI",
 langchain="LangChain",langgraph="LangGraph",docker="Docker",
 windows="Windows",linux="Linux",matplotlib="Matplotlib",postgresql="PostgreSQL"}
local M={}
-- Skip creating a pass-through coroutine when the input cannot match.
function M.tags_match(seg,env)
  return names[(env.engine.context.input or ""):lower()]~=nil
end
function M.func(input,env)
 local ctx=env.engine.context
 local raw=ctx.input or ""
 local name=names[raw:lower()]
 local comp=ctx.composition
 if not name or env.engine.schema.schema_id~="wanxiang" or
    wx.get_input_method_type(env)~="pinyin" or ctx:get_option("ascii_mode") or
    ctx.caret_pos~=#raw or not comp or comp:empty() then
   for c in input:iter() do yield(c) end;return
 end
 local seg=comp:back()
 if seg.start~=0 or seg._end~=#raw then for c in input:iter() do yield(c) end;return end
 local count,emitted=0,false
 local function alias()
   if not emitted then
     local c=Candidate("cree_latin_name",0,#raw,name,"")
     c.preedit=raw;yield(c);emitted=true
   end
 end
 for c in input:iter() do
   if not emitted and count>=2 then alias() end
   if c.start==0 and c._end==#raw and c.text==name then
     if not emitted then yield(c);emitted=true;count=count+1 end
   else
     yield(c);count=count+1
   end
 end
 alias()
end
return M
