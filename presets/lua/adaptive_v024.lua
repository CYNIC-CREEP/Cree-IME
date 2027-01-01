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
-- Keep two alternatives per code. Score real choices only. A single
-- exceptional selection should not erase an established local preference.
local function strength(item,tick)
 if not item then return 0 end
 local age=tick-item.tick
 if age>64 then return 0 end
 return math.max(0,item.count-math.floor(age/24))
end
local function prefer(old,text,tick)
 local a,b=old and old.first,old and old.second
 if b and b.text==text then a,b=b,a end
 if not a or a.text~=text then
   if strength(b,tick)>strength(a,tick) then a=b end
   b=a
   a={text=text,count=1,tick=tick}
 else
   a={text=text,count=math.min(6,strength(a,tick)+1),tick=tick}
 end
 if strength(b,tick)>a.count then a,b=b,a end
 return {first=a,second=b,tick=tick}
end
local function full(c,n) return c.start==0 and c._end==n end
-- Match librime's short correction window without consuming the key. The
-- saved record is immutable: prefer() always returns a fresh ranking.
local function undo_key(env,c,key)
 local last=env.undo
 if not last or key:release() then return end
 env.undo=nil
 if key.keycode~=0xff08 or key.modifier~=0 or c:is_composing() or not allowed(env,c) then return end
 local elapsed=rime_api.get_time_ms()-last.time
 if elapsed<0 or elapsed>3000 or (c:get_property("cree_recent_focus") or "")~=last.focus
    or (c:get_property("cree_recent_reset") or "")~=last.reset then return end
 env.recent[last.code]=last.old
 if last.evicted then env.recent[last.evicted]=last.item end
 env.tick=last.tick;env.size=last.size
end
function M.init(env)
 env.is_pinyin=wx.get_input_method_type(env)=="pinyin"
 local ctx=env.engine.context
 env.recent={};env.tick=0;env.size=0
 local cfg=env.engine.schema.config
 env.learning=not cfg or cfg:get_bool("translator/enable_user_dict")~=false
 if not env.learning or not env.is_pinyin or env.engine.schema.schema_id~="wanxiang" then return end
 if ctx.unhandled_key_notifier and ctx.update_notifier and rime_api and rime_api.get_time_ms then
   env.undo_connection=ctx.unhandled_key_notifier:connect(function(c,key)undo_key(env,c,key)end)
   env.input_connection=ctx.update_notifier:connect(function(c)
     -- Commit clears the composition. A subsequent nonempty edit, even
     -- one later cancelled or erased, ends the previous correction window.
     if env.undo and c:is_composing() then env.undo=nil end
   end)
 end
 env.recent_connection=ctx.commit_notifier:connect(function(c)
   env.undo=nil
   local code=c.input or ""
   if not allowed(env,c) or code~=env.present_code or not env.present then return end
   local seg=c.composition:back()
   if not seg or seg.status~="kConfirmed" or not full(seg,#code) then return end
   local text=c:get_commit_text() or ""
   if not env.present[text] or not han(text) then return end
   local old=env.recent[code]
   if env.undo_connection then
     env.undo={code=code,old=old,tick=env.tick,size=env.size,time=rime_api.get_time_ms(),
               reset=env.reset_marker,focus=c:get_property("cree_recent_focus") or ""}
   end
   env.tick=env.tick+1
   if not old and env.size>=128 then
      local key,oldest=nil,math.huge
      for k,v in pairs(env.recent) do if v.tick<oldest then key,oldest=k,v.tick end end
      if key then
        if env.undo then env.undo.evicted=key;env.undo.item=env.recent[key] end
        env.recent[key]=nil;env.size=env.size-1
      end
   end
   if not old then env.size=env.size+1 end
   env.recent[code]=prefer(old,text,env.tick)
 end)
end
function M.fini(env)
 if env.recent_connection then env.recent_connection:disconnect() end
 if env.undo_connection then env.undo_connection:disconnect() end
 if env.input_connection then env.input_connection:disconnect() end
 env.recent_connection=nil;env.undo_connection=nil;env.input_connection=nil
 env.present=nil;env.recent=nil;env.undo=nil
end
function M.func(input,env)
 local ctx=env.engine.context
 local raw=ctx.input or ""
 local comp=ctx.composition
 env.present=nil;env.present_code=nil
 local reset=ctx:get_property("cree_recent_reset") or ""
 if reset~=env.reset_marker then env.undo=nil;env.recent={};env.tick=0;env.size=0;env.reset_marker=reset end
 if env.engine.schema.schema_id~="wanxiang" or not env.is_pinyin
    or ctx:get_option("ascii_mode") or #raw<2 or #raw>24 or not raw:match("^[a-z]+$")
    or ctx.caret_pos~=#raw or not comp or comp:empty() then
   for c in input:iter() do yield(c) end;return
 end
 local seg=comp:back()
 if seg.start~=0 or seg._end~=#raw then for c in input:iter() do yield(c) end;return end
 local desired=mixed[raw]
 local learn=allowed(env,ctx)
 local recent=learn and env.recent[raw] or nil
 if recent then
   local a,b=recent.first,recent.second
   recent=strength(b,env.tick)>strength(a,env.tick) and b or a
   if strength(recent,env.tick)<2 then recent=nil end
 end
 -- The tail of a prior translation can outlive the start of a new one.
 -- Keep observations local so an old iterator cannot populate another code.
 local present=learn and {} or nil
 if present then env.present_code=raw;env.present=present end
 local count,length=0,#raw
 local function remember(text)
   if #text>=6 and #text<=20 then present[text]=true;count=count+1 end
 end
 if not desired and not recent then
   for c in input:iter() do
     if present and count<48 and full(c,length) then remember(c.text) end
     yield(c)
   end
   return
 end
 local it,state,var=input:iter()
 local pool,seen={},{}
 local by=desired and {} or nil
 local learned,preferred
 local function emit(c) if c and not seen[c] then seen[c]=true;yield(c) end end
 -- Preserve the whole 48-entry promotion window: even a late custom phrase
 -- wins. Candidate fields cross librime's Lua bridge, so inspect them once.
 for i=1,48 do
   local c=it(state,var);if not c then break end
   var=c;pool[i]=c
   if full(c,length) then
      local text,kind=c.text,c.type
      if present then remember(text) end
      if by and not by[text] then by[text]=c end
      if recent and not preferred and text==recent.text then preferred=c end
      if kind=="custom_phrase" then emit(c)
      elseif i==1 and (kind=="user_phrase" or kind=="user_table") then learned=c end
   end
 end
 emit(learned)
 emit(preferred)
 if desired then
   local n=0
   for _,text in ipairs(desired) do
     local c=by[text]
     if c and not seen[c] then emit(c);n=n+1 end
     if n>=2 then break end
   end
 end
 for _,c in ipairs(pool) do emit(c) end
 for c in it,state,var do yield(c) end
end
return M
