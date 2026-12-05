-- Personal English learning: only confirmed ASCII words in local editor sessions.
-- Reuse the existing Rime English user dictionary, not a separate keystroke log.
local M={}
local editors={["notepad.exe"]=true,["notepad++.exe"]=true,["typora.exe"]=true}
local function allowed(ctx)
 return ctx:get_property("client_type")=="tsf" and editors[(ctx:get_property("client_app") or ""):lower()]==true and not ctx:get_option("ascii_mode")
end
local function word(s) return type(s)=="string" and #s>=3 and #s<=48 and s:match("^[A-Za-z]+$")~=nil end
function M.init(env)
 local ctx=env.engine.context
 if not allowed(ctx) then return end
 local ok,mem=pcall(Memory,env.engine,env.engine.schema,"wanxiang_english")
 if not ok or not mem then return end
 env.cree_learning=mem
 env.cree_learning_conn=ctx.commit_notifier:connect(function(c)
   if not allowed(c) then return end
   local raw=c.input or ""
   local text=(c:get_commit_text() or ""):match("^%s*(.-)%s*$")
   if not word(raw) or not word(text) then return end
   local key=text:lower()
   if key:sub(1,#raw)~=raw:lower() then return end
   -- Only one completed word, never password-manager/browser/terminal sessions or full text.
   local entry=DictEntry()
   entry.text=text;entry.custom_code=key.." ";entry.weight=1
   pcall(function() mem:update_userdict(entry,1,"") end)
 end)
end
function M.lookup(env,code)
 local mem=env.cree_learning
 if not mem or #code<3 or #code>48 or not allowed(env.engine.context) then return {} end
 local ok,rows=pcall(function()
   local list={}
   if mem:user_lookup(code,true) then
     local n=0
     for e in mem:iter_user() do
       n=n+1
       local text=e.text
       local count=tonumber(e.commit_count) or 0
       if count>=2 and word(text) and text:lower():sub(1,#code)==code then list[#list+1]={text=text,count=count} end
       if n>=24 then break end
     end
   end
   table.sort(list,function(a,b) if a.count~=b.count then return a.count>b.count end return a.text<b.text end)
   local out={}
   for i=1,math.min(2,#list) do out[i]=list[i].text end
   return out
 end)
 return ok and rows or {}
end
function M.fini(env)
 if env.cree_learning_conn then env.cree_learning_conn:disconnect();env.cree_learning_conn=nil end
 if env.cree_learning then env.cree_learning:disconnect();env.cree_learning=nil end
end
return M
