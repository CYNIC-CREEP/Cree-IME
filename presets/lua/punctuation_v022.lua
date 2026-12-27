-- Exact complete pinyin names; independent of emoji and kaomoji preferences.
local wx=require("wanxiang/wanxiang")
local symbols={
 douhao={"，",","},dunhao={"、"},juhao={"。","."},
 gantanhao={"！","!"},jingtanhao={"！","!"},wenhao={"？","?"},
 fenhao={"；",";"},maohao={"：",":"},yinhao={"“”","‘’"},
 shuangyinhao={"“”",'""'},danyinhao={"‘’","''"},
 shuminghao={"《》","〈〉"},kuohao={"（）","()"},yuankuohao={"（）","()"},
 fangkuohao={"【】","[]"},zhongkuohao={"【】","[]"},huakuohao={"{}"},
 jiankuohao={"〈〉","<>"},pozhehao={"——"},shengluehao={"……"},
 lianjiehao={"-","—"},xiahuaxian={"_"},xiegang={"/"},fanxiegang={"\\"},
 jiangehao={"·"},baifenhao={"%"},qianfenhao={"‰"},jinghao={"#"},xinghao={"*"},
 denghao={"="},dayuhao={">"},xiaoyuhao={"<"},budenghao={"≠"},
 dayudengyu={"≥"},xiaoyudengyu={"≤"},banquanfuhao={"©"},zhucefuhao={"®"}
}
local M={symbols=symbols}
function M.init(env) env.pinyin=wx.get_input_method_type(env)=="pinyin" end
-- Skip creating a pass-through coroutine when the input cannot match.
function M.tags_match(seg,env)
  return symbols[env.engine.context.input or ""]~=nil
end
function M.func(input,env)
 local ctx=env.engine.context
 local raw=ctx.input or ""
 local values=symbols[raw]
 local comp=ctx.composition
 if not values or not env.pinyin or env.engine.schema.schema_id~="wanxiang" or
    ctx:get_option("ascii_mode") or ctx.caret_pos~=#raw or not comp or comp:empty() then
   for c in input:iter() do yield(c) end;return
 end
 local seg=comp:back()
 if seg.start~=0 or seg._end~=#raw then for c in input:iter() do yield(c) end;return end
 local it,state,var=input:iter()
 local first=it(state,var)
 local seen={}
 if first then yield(first);var=first;if first.start==0 and first._end==#raw then seen[first.text]=true end end
 for _,v in ipairs(values) do
   if not seen[v] then
     local c=Candidate("cree_symbol",0,#raw,v,"")
     c.preedit=raw;yield(c);seen[v]=true
   end
 end
 for c in it,state,var do
   if c.start~=0 or c._end~=#raw or not seen[c.text] then yield(c) end
 end
end
return M
