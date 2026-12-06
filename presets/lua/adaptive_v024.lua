-- Bounded session-local recency and verified mixed spelling.
local mixed=require("cree.chinese_mixed_v024")
local wx=require("wanxiang/wanxiang")
local M={}
local function han(s)
 if type(s)~="string" then return false end
 local count=0
 for _,cp in utf8.codes(s) do
   if not ((cp>=0x3400 and cp<=0x9fff) or (cp>=0x20000 and cp<=0x323af)) then return false end
   count=count+1
 end
 return count>=2 and count<=5
end
local function allowed(env,ctx)
 return env.learning and ctx:get_property("client_type")=="tsf" and not ctx:get_option("ascii_mode")
end
local function full(c,n) return c.start==0 and c._end==n end
function M.init(env)
 local ctx=env.engine.context
 env.recent={};env.tick=0;env.size=0
 local cfg=env.engine.schema.config
 env.learning=not cfg or cfg:get_bool("translator/enable_user_dict")~=false
 env.recent_connection=ctx.commit_notifier:connect(function(c)
   local code=c.input or ""
   local text=c:get_commit_text() or ""
   if not allowed(env,c) or code~=env.present_code or not env.present or not env.present[text] or not han(text) then return end
   env.tick=env.tick+1
   local old=env.recent[code]
   if old and old.text==text then old.count=math.min(8,old.count+1);old.tick=env.tick;return end
   if not old and env.size>=128 then
      local key,oldest=nil,math.huge
      for k,v in pairs(env.recent) do if v.tick<oldest then key,oldest=k,v.tick end end
      if key then env.recent[key]=nil;env.size=env.size-1 end
   end
   if not old then env.size=env.size+1 end
   env.recent[code]={text=text,count=1,tick=env.tick}
 end)
end
function M.fini(env)
 if env.recent_connection then env.recent_connection:disconnect() end
 env.present=nil;env.recent=nil
end
function M.func(input,env)
 local ctx=env.engine.context
 local raw=ctx.input or ""
 local comp=ctx.composition
 env.present=nil;env.present_code=nil
 local reset=ctx:get_property("cree_recent_reset") or ""
 if reset~=env.reset_marker then env.recent={};env.tick=0;env.size=0;env.reset_marker=reset end
 if env.engine.schema.schema_id~="wanxiang" or wx.get_input_method_type(env)~="pinyin"
    or ctx:get_option("ascii_mode") or #raw<2 or #raw>24 or not raw:match("^[a-z]+$")
    or ctx.caret_pos~=#raw or not comp or comp:empty() then
   for c in input:iter() do yield(c) end;return
 end
 local seg=comp:back()
 if seg.start~=0 or seg._end~=#raw then for c in input:iter() do yield(c) end;return end
 local desired=mixed[raw]
 local learn=allowed(env,ctx)
 local recent=learn and env.recent[raw] or nil
 if recent and (recent.count<2 or env.tick-recent.tick>64) then recent=nil end
 if learn then env.present_code=raw;env.present={} end
 local count=0
 local function remember(c)
   if env.present and count<48 and full(c,#raw) and han(c.text) then env.present[c.text]=true;count=count+1 end
 end
 if not desired and not recent then for c in input:iter() do remember(c);yield(c) end;return end
 local it,state,var=input:iter()
 local pool,by={},{}
 for _=1,48 do
   local c=it(state,var);if not c then break end;var=c;pool[#pool+1]=c;remember(c)
   if full(c,#raw) and not by[c.text] then by[c.text]=c end
 end
 local seen={}
 local function emit(c) if c and not seen[c] then seen[c]=true;yield(c) end end
 for _,c in ipairs(pool) do if full(c,#raw) and c.type=="custom_phrase" then emit(c) end end
 local first=pool[1]
 if first and full(first,#raw) and (first.type=="user_phrase" or first.type=="user_table") then emit(first) end
 if recent then emit(by[recent.text]) end
 local n=0
 for _,text in ipairs(desired or {}) do
   if by[text] and not seen[by[text]] then emit(by[text]);n=n+1 end
   if n>=2 then break end
 end
 for _,c in ipairs(pool) do emit(c) end
 for c in it,state,var do yield(c) end
end
return M
