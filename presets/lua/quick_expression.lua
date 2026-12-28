-- Slash shortcuts share the current candidate panel, selector and paging.
-- No input rewriting, commitment or database access on ordinary typing.
local M={}
local routes={{"/biaoqing","emoji"},{"/emoji","emoji"},{"/bq","emoji"},
              {"/yanwenzi","face"},{"/ywz","face"},
              {"/fuhao","symbol"},{"/fh","symbol"}}
local indexes={}
local function parse(input)
 if #input>40 or input:sub(1,1)~="/" then return end
 for _,route in ipairs(routes) do
  local prefix=route[1]
  if input:sub(1,#prefix)==prefix then
   local key=input:sub(#prefix+1)
   if key:match("^[a-z]*$") then return route[2],key end
   return -- Leave /emoji?cat, /emoji.cat etc. to Wanxiang.
  end
 end
end

local function index_for(kind)
 if indexes[kind] then return indexes[kind] end
 local index={all={},by_id={},keys={}}
 local by_text={}
 local function insert(text,keys)
  local item=by_text[text]
  if not item then
   -- Stable numeric identity for a fixed symbol, independent of list order.
   local id=0
   for i=1,#text do id=(id*131+text:byte(i))%2147483647 end
   item={text=text,id=id}
   by_text[text]=item
   index.by_id[id]=item
   index.all[#index.all+1]=item
  end
  for k in keys:gmatch("[a-z]+") do
   local group=index.keys[k] or {}
   index.keys[k]=group
   group[#group+1]=item
  end
 end
 for _,row in ipairs(require("cree.quick_catalog")[kind]) do
  for i=2,#row do insert(row[i],row[1]) end
 end
 if kind~="symbol" then
  -- Extend the shortcut vocabulary with existing regular pinyin extras.
  local data=require("cree.pinyin_extras")
  local ordered={}
  for key in pairs(data) do ordered[#ordered+1]=key end
  table.sort(ordered)
  for _,key in ipairs(ordered) do
   local text=data[key][kind=="emoji" and 1 or 2]
   if text and ((kind=="emoji" and utf8.codepoint(text)>=0x2600) or (kind=="face" and #text>=4)) then
    insert(text,key)
   end
  end
 end
 index.sorted={}
 for key in pairs(index.keys) do index.sorted[#index.sorted+1]=key end
 table.sort(index.sorted)
 indexes[kind]=index
 return index
end

local limit=12
local function recent(env,kind,index)
 if not env.db then return {} end
 local ok,data=pcall(env.db.meta_fetch,env.db,"quick_"..kind)
 if not ok or type(data)~="string" or #data>256 then return {} end
 local list,seen={},{}
 for id,n in data:gmatch("(%d+),(%d+)") do
  local item=index.by_id[tonumber(id)]
  if item and not seen[item] then
   list[#list+1]={item=item,n=math.min(255,tonumber(n))}
   seen[item]=true
   if #list==limit then break end
  end
 end
 return list
end
local function remember(env,ctx)
 local kind,key=parse(ctx.input or "")
 if not kind or ctx:get_option("ascii_mode") or not env.db then return end
 local index=indexes[kind]
 if not index then return end
 -- Only a confirmed symbol from the exact menu may update the local list.
 local item=env.offered and env.offered[ctx:get_commit_text()]
 if not item or key~=env.query or kind~=env.kind then return end
 local scores=recent(env,kind,index)
 local next_list,n={},1
 for _,old in ipairs(scores) do
  if old.item==item then n=math.min(255,old.n+1)
  elseif #next_list<limit-1 then next_list[#next_list+1]=old.item.id..","..old.n end
 end
 table.insert(next_list,1,item.id..","..n)
 pcall(env.db.meta_update,env.db,"quick_"..kind,table.concat(next_list,";"))
end
local function learn(env,ctx)
 if env.checked then return end
 env.checked=true
 if env.engine.schema.config:get_bool("translator/enable_user_dict")==false then return end
 local ok,db=pcall(function()
  local store=require("wanxiang/userdb").LevelDb("cree_expression")
  if store and (store:loaded() or store:open()) then return store end
 end)
 if ok and db then
  env.db=db
  env.conn=ctx.commit_notifier:connect(function(c) remember(env,c) end)
 end
end

function M.init(env)
 local config=env.engine.schema.config
 env.emoji=config:get_bool("cree_extras/emoji")~=false
 env.face=config:get_bool("cree_extras/kaomoji")~=false
 env.symbol=true
end
function M.fini(env)
 if env.conn then env.conn:disconnect() end
 env.conn=nil;env.db=nil;env.offered=nil
end
function M.func(input,seg,env)
 if input:sub(1,1)~="/" then return end
 local kind,key=parse(input)
 if not kind or not env[kind] then return end
 local ctx=env.engine.context
 if seg.start~=0 or seg._end~=#input or input~=ctx.input or ctx:get_option("ascii_mode") then return end
 local index=index_for(kind)
 learn(env,ctx)
 local offered={}
 env.offered=offered;env.kind=kind;env.query=key
 local function emit(item)
  if offered[item.text] then return end
  offered[item.text]=item
  local c=Candidate("cree_symbol",seg.start,seg._end,item.text,"")
  c.preedit=input
  c.quality=100
  yield(c)
 end
 if key=="" then
  local list=recent(env,kind,index)
  for i,r in ipairs(list) do r.order=i end
  table.sort(list,function(a,b)
   if a.n==b.n then return a.order<b.order end
   return a.n>b.n
  end)
  for _,r in ipairs(list) do emit(r.item) end
  for _,item in ipairs(index.all) do emit(item) end
 else
  for _,item in ipairs(index.keys[key] or {}) do emit(item) end
  for _,word in ipairs(index.sorted) do
   if word~=key and word:sub(1,#key)==key then
    for _,item in ipairs(index.keys[word]) do emit(item) end
   end
  end
 end
end
return M
