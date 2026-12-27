-- Bounded, exact initials; only reorder genuine candidates.
local map=require("cree.chinese_abbreviations")
local wx=require("wanxiang/wanxiang")
local M={}
local function passthrough(input) for c in input:iter() do yield(c) end end
local function full(c,n) return c.start==0 and c._end==n end
-- Skip creating a pass-through coroutine when the input cannot match.
function M.tags_match(seg,env)
  return map[env.engine.context.input or ""]~=nil
end
function M.func(input,env)
 local ctx=env.engine.context
 local raw=ctx.input or ""
 local desired=map[raw]
 local comp=ctx.composition
 if not desired or env.engine.schema.schema_id~="wanxiang" or wx.get_input_method_type(env)~="pinyin"
   or ctx:get_option("ascii_mode") or ctx.caret_pos~=#raw or not comp or comp:empty() then passthrough(input);return end
 local seg=comp:back()
 if seg.start~=0 or seg._end~=#raw then passthrough(input);return end
 local it,state,var=input:iter()
 local pool,by={},{}
 for i=1,48 do
   local c=it(state,var);if not c then break end;var=c
   pool[#pool+1]=c
   if full(c,#raw) and not by[c.text] then by[c.text]=c end
 end
 local emitted={}
 local function emit(c)
   if c and not emitted[c] then emitted[c]=true;yield(c) end
 end
 for _,c in ipairs(pool) do if full(c,#raw) and c.type=="custom_phrase" then emit(c) end end
 local first=pool[1]
 if first and full(first,#raw) and (first.type=="user_phrase" or first.type=="user_table") then emit(first) end
 local promoted=0
 for _,word in ipairs(desired) do
   if by[word] and not emitted[by[word]] then emit(by[word]);promoted=promoted+1 end
   if promoted>=3 then break end
 end
 for _,c in ipairs(pool) do emit(c) end
 for c in it,state,var do yield(c) end
end
return M
