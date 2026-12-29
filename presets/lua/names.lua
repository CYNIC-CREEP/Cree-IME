-- Only private full names, their initials and a reviewed list affect ordinary
-- spelling. Pairing a surname with a given name requires an explicit /rm
-- query or a complete name-bearing phrase in this same composition.
local T,F={},{}
local wx=require("wanxiang/wanxiang")
local examples=require("cree.name_examples")
local families,given,public,short,short_public
-- A shared spelling record is used for full pinyin and initials. The level
-- database contains at most 128 numeric identifiers and counters, never the
-- raw keystrokes, application name, surrounding text or a list of contacts.
local function identifier(full,word)
  local n=0
  for i=1,#full do n=(n*131+full:byte(i))&math.maxinteger end
  for i=1,#word do n=(n*131+word:byte(i))&math.maxinteger end
  return tostring(n)
end
local marks={}
for base,letters in pairs({a="āáǎà",e="ēéěè",i="īíǐì",o="ōóǒò",u="ūúǔù",
                            v="üǖǘǚǜ",n="ńňǹ",m="ḿ"}) do
  for letter in letters:gmatch(utf8.charpattern) do marks[letter]=base end
end
local function initial_code(spelling)
  local out={}
  for part in spelling:gmatch("%S+") do
    local first=part:match("^"..utf8.charpattern)
    out[#out+1]=marks[first] or first
  end
  local code=table.concat(out)
  if #code>=2 and #code<=8 and code:match("^[a-z]+$") then return code end
end
local function append(index,code,item)
  local group=index[code]
  if not group then group={};index[code]=group end
  group[#group+1]=item
end
local function db(env)
  if not env.learning then return end
  if not env.opened then
    env.opened=true
    local ok,store=pcall(function()
      local target=require("wanxiang/userdb").LevelDb("cree_name_frequency")
      if target and (target:loaded() or target:open()) then return target end
    end)
    if ok then env.db=store end
  end
  return env.db
end
local limit=128
local function history(env)
  local store=db(env)
  if not store then return end
  local ok,data=pcall(store.meta_fetch,store,"rank")
  if not ok then return end
  if type(data)~="string" or #data>4096 then data="" end
  if env.snapshot~=data then
    local order,scores={},{}
    for id,count in data:gmatch("(%d+),(%d+)") do
      if #id<=19 and #count<=3 and not scores[id] then
        order[#order+1]=id
        scores[id]=math.min(63,tonumber(count))*limit+(limit-#order)
        if #order==limit then break end
      end
    end
    env.snapshot=data;env.order=order;env.scores=scores
  end
  return env.scores
end
local function sorted(items,env)
  if not items or #items<2 then return items end
  local scores=history(env)
  if not scores or #env.order==0 then return items end
  -- Sort only learned entries, in a bounded list. Ties without any history
  -- retain the order saved by the user. Never reorder a shared bucket.
  local used={}
  for _,record in ipairs(items) do
    if scores[record.id] then used[#used+1]=record end
  end
  if #used==0 then return items end
  table.sort(used,function(a,b) return scores[a.id]>scores[b.id] end)
  for _,record in ipairs(items) do
    if not scores[record.id] then used[#used+1]=record end
  end
  return used
end
local function select_name(env,c)
  if c:get_option("ascii_mode") then return end
  local code=c.input or ""
  if code:byte(1)==47 then
    code=code:match("^/rm([a-z]+)$") or code:match("^/renming([a-z]+)$")
  end
  if not code then return end
  local exact,shortened=env.personal[code],env.initials[code]
  if not exact and not shortened then return end
  local comp=c.composition
  if not comp or comp:empty() then return end
  local seg=comp:back()
  if seg.status~="kConfirmed" or seg.start~=0 or seg._end~=#c.input then return end
  local chosen=c:get_selected_candidate()
  if not chosen or chosen.type~="cree_name" or chosen.text~=c:get_commit_text() then return end
  local function find(entries)
    if not entries then return end
    for _,entry in ipairs(entries) do
      if entry.word==chosen.text then return entry.id end
    end
  end
  local id=find(exact) or find(shortened)
  if not id then return end
  local scores=history(env)
  if not scores then return end
  local new={id..","..math.min(63,(scores[id] or 0)//limit+1)}
  for _,old in ipairs(env.order) do
    if old~=id then new[#new+1]=old..","..(scores[old]//limit) end
    if #new>=limit then break end
  end
  pcall(env.db.meta_update,env.db,"rank",table.concat(new,";"))
end

local function init(env)
  local cfg=env.engine.schema.config
  env.learning=not cfg.get_bool or cfg:get_bool("translator/enable_user_dict")~=false
  env.enabled=env.engine.schema.schema_id=="wanxiang" and wx.get_input_method_type(env)=="pinyin"
end
local function build(env)
  env.personal={};env.initials={}
  if not env.enabled then return end
  local list=env.engine.schema.config:get_list("cree_name_directory")
  if not list then return end
  for i=0,math.min(list.size,8192)-1 do
    local v=list:get_value_at(i)
    local raw=v and v:get_string()
    if raw then
      local key,word,spelling=raw:match("^([a-z]+)\t([^\t\r\n]+)\t([^\t\r\n]+)$")
      if key and #key<=64 and #word<=32 then
        local entry={word=word,id=identifier(key,word)}
        append(env.personal,key,entry)
        local abbr=initial_code(spelling)
        if abbr and abbr~=key then append(env.initials,abbr,entry) end
      end
    end
  end
end
T.init=init
function F.init(env)
  init(env)
  build(env)
  local ctx=env.engine.context
  if env.learning and next(env.personal) and ctx.commit_notifier then
    -- Register only once per session, not once per translator and filter.
    env.conn=ctx.commit_notifier:connect(function(c) select_name(env,c) end)
  end
end
local function fini(env)
  if env.conn then env.conn:disconnect() end
  env.conn=nil;env.db=nil;env.personal=nil;env.initials=nil
  env.opened=nil;env.order=nil;env.scores=nil;env.snapshot=nil
end
T.fini=fini
F.fini=fini
local function components(key,send,allowFamily,families,given)
  if allowFamily then
    for _,word in ipairs(families[key] or {}) do send(word) end
  end
  for len=math.min(12,#key-1),1,-1 do
    local f=families[key:sub(1,len)]
    if f then
      local g=given[key:sub(len+1)]
      if g then
        for _,first in ipairs(f) do
          for _,last in ipairs(g) do send(first..last) end
        end
      end
    end
  end
end
local function lookup(key,env,send,explicit,allowFamily)
  for _,entry in ipairs(sorted(env.personal[key],env) or {}) do send(entry.word) end
  if explicit then
    for _,entry in ipairs(sorted(env.initials[key],env) or {}) do send(entry.word) end
  end
  for _,word in ipairs(examples[key] or {}) do send(word) end
  if explicit then
    if not public then public=require("cree.name_public") end
    for _,word in ipairs(public[key] or {}) do send(word) end
  end
  if not families then
    families=require("cree.name_families")
    given=require("cree.name_given")
  end
  components(key,send,allowFamily,families,given)
end
function T.func(input,seg,env)
  if not env.enabled or input:byte(1)~=47 or #input>72 or seg.start~=0 or
     env.engine.context.input~=input or env.engine.context:get_option("ascii_mode") then return end
  local key=input:match("^/rm([a-z]*)$") or input:match("^/renming([a-z]*)$")
  if not key then return end
  if not env.personal then build(env) end
  local emitted={}
  local function add(word)
    if not emitted[word] then
      emitted[word]=true
      local v=Candidate("cree_name",seg.start,seg._end,word,"")
      v.preedit=input;v.quality=100
      yield(v)
    end
  end
  if key=="" then
    for _,w in ipairs({"张伟","王芳","李明","刘洋","陈思源","欧阳雪"}) do add(w) end
  else
    lookup(key,env,add,true,true)
    if families[key] then
      for _,last in ipairs({"伟","明","宇","雪","洋","磊","雨桐","思源"}) do
        add(families[key][1]..last)
      end
    end
    if #key>=2 and #key<=12 then
      if not short then
        short=require("cree.name_initials")
        short_public=require("cree.name_public_initials")
      end
      for _,word in ipairs(short.examples[key] or {}) do add(word) end
      for _,word in ipairs(short_public[key] or {}) do add(word) end
      components(key,add,true,short.families,short.given)
    end
  end
end
local heads={
  {"wojiaozuo","我叫做"},{"wojiao","我叫"},{"qinglianxi","请联系"},
  {"lianxi","联系"},{"xingming","姓名"}
}
local tails={{"laoshi","老师"},{"tongxue","同学"},{"xiansheng","先生"},{"nvshi","女士"}}
local function parts(key,env)
  if #key<6 then return end
  -- Match two known names without generating arbitrary pairs. A normal
  -- sentence can share this spelling, so keep the native first choice.
  if #key>=12 then
    local a,b=key:find("haishi",4,true)
    if a and b<#key then
      local left,right=key:sub(1,a-1),key:sub(b+1)
      local first=env.personal[left] or examples[left]
      local last=env.personal[right] or examples[right]
      if first and last then return right,(env.personal[left] and sorted(first,env)[1].word or first[1]).."还是","",true end
    end
  end
  for _,v in ipairs(heads) do
    if #key>#v[1] and key:find(v[1],1,true)==1 then
      return key:sub(#v[1]+1),v[2],""
    end
  end
  for _,v in ipairs(tails) do
    if #key>#v[1] and key:find(v[1],-#v[1],true)~=nil then
      return key:sub(1,-#v[1]-1),"",v[2]
    end
  end
end
function F.tags_match(seg,env)
  if not env.enabled or seg.start~=0 then return false end
  local ctx=env.engine.context
  local key=ctx.input or ""
  if #key>64 or seg._end~=#key or ctx.caret_pos~=#key or ctx:get_option("ascii_mode") then return false end
  if env.personal[key] or env.initials[key] or examples[key] then return true end
  return #key>=6 and key:match("^[a-z]+$")~=nil and parts(key,env)~=nil
end
function F.func(input,env)
  local ctx=env.engine.context
  local key=ctx.input or ""
  local personal,normal=env.personal[key],examples[key]
  local head,tail
  local keepFirst=normal and not personal
  local names={}
  local shortNames=env.initials[key]
  if personal or shortNames then
    -- One spelling may be the full reading of one name and another
    -- name's initials. Never drop the latter simply because the key exists.
    for _,entry in ipairs(sorted(personal,env) or {}) do names[#names+1]=entry.word end
    for _,entry in ipairs(sorted(shortNames,env) or {}) do names[#names+1]=entry.word end
  elseif normal then
    names=normal
  else
    local code,pair
    code,head,tail,pair=parts(key,env)
    if code then
      -- A transliterable string can also be an ordinary phrase. Give
      -- synthetic combinations a place after the actual first choice.
      keepFirst=pair or (not env.personal[code] and not examples[code])
      lookup(code,env,function(w)
        if #names<3 then names[#names+1]=head..w..tail end
      end,false,tail~="")
    end
  end
  if not names[1] then for c in input:iter() do yield(c) end;return end
  -- Leave the original first candidate in front of built-in examples.
  -- Explicit user phrases always win. Manual pin/hide filters run later.
  local seen={}
  local function emit()
    for _,word in ipairs(names) do
      if not seen[word] then
        seen[word]=true
        local c=Candidate("cree_name",0,#key,word,"")
        c.preedit=key;yield(c)
      end
    end
  end
  local sent=false
  local ordinary=0
  local named={}
  if shortNames and not personal then for _,w in ipairs(names) do named[w]=true end end
  for c in input:iter() do
    if c.type~="custom_phrase" and not sent then
      if shortNames and not personal and ordinary<2 then
        if not named[c.text] or c._end~=#key then
          ordinary=ordinary+1
          if c._end==#key then seen[c.text]=true end
          yield(c)
        end
        goto continue
      end
      if keepFirst then
        yield(c);seen[c.text]=true
        emit();sent=true
        goto continue
      end
      emit();sent=true
    end
    if not seen[c.text] or c._end~=#key then
      if c._end==#key then seen[c.text]=true end
      yield(c)
    end
    ::continue::
  end
  if not sent then emit() end
end
return {T=T,F=F}
