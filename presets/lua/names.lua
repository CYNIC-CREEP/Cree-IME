-- Only exact private entries and a short, reviewed list affect ordinary
-- spelling. Pairing a surname with a given name requires an explicit /rm
-- query or a complete name-bearing phrase in this same composition.
local T,F={},{}
local wx=require("wanxiang/wanxiang")
local examples=require("cree.name_examples")
local families,given,public
local function init(env)
  env.enabled=env.engine.schema.schema_id=="wanxiang" and wx.get_input_method_type(env)=="pinyin"
end
local function build(env)
  env.personal={}
  if not env.enabled then return end
  local list=env.engine.schema.config:get_list("cree_name_directory")
  if not list then return end
  for i=0,math.min(list.size,8192)-1 do
    local v=list:get_value_at(i)
    local raw=v and v:get_string()
    if raw then
      local key,word=raw:match("^([a-z]+)\t([^\t\r\n]+)\t")
      if key and #key<=64 and #word<=32 then
        local bucket=env.personal[key] or {}
        bucket[#bucket+1]=word
        env.personal[key]=bucket
      end
    end
  end
end
T.init=init
function F.init(env)
  init(env)
  build(env)
end
local function components(key,send,allowFamily)
  if not families then
    families=require("cree.name_families")
    given=require("cree.name_given")
  end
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
  for _,word in ipairs(env.personal[key] or {}) do send(word) end
  for _,word in ipairs(examples[key] or {}) do send(word) end
  if explicit then
    if not public then public=require("cree.name_public") end
    for _,word in ipairs(public[key] or {}) do send(word) end
  end
  components(key,send,allowFamily)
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
      if first and last then return right,first[1].."还是","",true end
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
  if env.personal[key] or examples[key] then return true end
  return #key>=6 and key:match("^[a-z]+$")~=nil and parts(key,env)~=nil
end
function F.func(input,env)
  local ctx=env.engine.context
  local key=ctx.input or ""
  local personal,normal=env.personal[key],examples[key]
  local head,tail
  local keepFirst=normal and not personal
  local names={}
  if personal then
    names=personal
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
  for c in input:iter() do
    if c.type~="custom_phrase" and not sent then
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
