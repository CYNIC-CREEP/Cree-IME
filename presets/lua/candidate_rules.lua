-- Explicit per-code display preferences and bounded Chinese-mode Latin suppression.
-- Never write dictionaries or automatic learning records.
local wx=require("wanxiang/wanxiang")
local common=require("cree.english_common")
local M={}
local function trim(s) return (s or ""):match("^%s*(.-)%s*$") end
local function han(s)
  for _,u in utf8.codes(s or "") do
    if (u>=0x3400 and u<=0x9fff) or (u>=0x20000 and u<=0x323af) then return true end
  end
  return false
end
function M.init(env)
  env.rules={}
  env.pinyin=wx.get_input_method_type(env)=="pinyin"
  local config=env.engine.schema.config
  env.suppress=config:get_bool("cree_candidate_suppress_rare")~=false
  local list=config:get_list("cree_candidate_rules")
  if not list then return end
  for i=0,math.min(list.size,256)-1 do
    local item=list:get_value_at(i)
    local row=item and item:get_string()
    if row then
      local code,word,action=row:match("^([a-z]+)\t([^\t\r\n]+)\t([a-z]+)$")
      if code and #code<=64 and #word<=512 and
         (action=="top" or action=="up" or action=="down" or action=="hide") then
        env.rules[code]=env.rules[code] or {}
        env.rules[code][word]=action
      end
    end
  end
end
local function passthrough(input)
  for c in input:iter() do yield(c) end
end
-- Skip creating a pass-through coroutine when the input cannot match.
function M.tags_match(seg,env)
  local ctx=env.engine.context
  local s=ctx.input or ""
  if #s==0 or #s>64 or not s:match("^[a-z]+$") then return false end
  -- A changed overlay must run even when the previous one had no rule.
  return env.rules[s]~=nil or (ctx:get_property("cree_rules_version") or "")~=env.version or
         (env.overlay and env.overlay[s]~=nil) or
         (env.suppress and #s>=2 and #s<=8 and not common[s]) or false
end
function M.func(input,env)
  local ctx=env.engine.context
  local code=ctx.input or ""
  -- The service sets the property on explicit edits, activation or recovery.
  -- Only the short revision token is checked in the ordinary key path.
  if ctx.get_property then
    local version=ctx:get_property("cree_rules_version") or ""
    if version~=env.version then
      env.version=version
      env.overlay={}
      for key,text,op in (ctx:get_property("cree_rules_data") or ""):gmatch("([a-z]+)\t([^\t\r\n]+)\t([a-z]+)\n") do
        env.overlay[key]=env.overlay[key] or {}
        env.overlay[key][text]=op
      end
    end
  end
  local rules=env.rules[code]
  local overlay=env.overlay and env.overlay[code]
  if overlay then
    local merged={}
    for k,v in pairs(rules or {}) do merged[k]=v end
    for k,v in pairs(overlay) do
      if v=="reset" then merged[k]=nil else merged[k]=v end
    end
    rules=merged
  end
  local auto=env.suppress and #code>=2 and #code<=8 and not common[code] and code:match("^[a-z]+$")
  if (not rules and not auto) or ctx:get_option("ascii_mode") or
     env.engine.schema.schema_id~="wanxiang" or not env.pinyin or
     ctx.caret_pos~=#code then passthrough(input);return end
  local comp=ctx.composition
  if not comp or comp:empty() then passthrough(input);return end
  local seg=comp:back()
  if seg.start~=0 or seg._end~=#code then passthrough(input);return end
  local function full(c) return c.start==0 and c._end==#code end
  local function action(c)
    if not rules or c.start~=0 then return nil end
    return rules[trim(c.text)]
  end
  local function raw(c)
    return auto and full(c) and c.type~="custom_phrase" and not action(c) and trim(c.text)==code
  end
  local reorder=false
  for _,v in pairs(rules or {}) do if v~="hide" then reorder=true;break end end
  local it,state,var=input:iter()
  -- Examine only the first few candidates in the ordinary path. If there is
  -- already a full Han candidate, subsequent rare literal candidates can be
  -- suppressed without materializing the remainder.
  local pool={}
  local hasHan=false
  local limit=reorder and 48 or (auto and 16 or 0)
  for i=1,limit do
    local c=it(state,var)
    if not c then break end
    var=c
    pool[#pool+1]=c
    if full(c) and action(c)~="hide" and han(c.text) then hasHan=true end
    if not reorder and hasHan then break end
  end
  local function hidden(c)
    return action(c)=="hide" or (hasHan and raw(c))
  end
  if reorder then
    local top,up,normal,down={},{},{},{}
    for _,c in ipairs(pool) do
      if not hidden(c) then
        local a=action(c)
        local bucket=a=="top" and top or a=="up" and up or a=="down" and down or normal
        bucket[#bucket+1]=c
      end
    end
    for _,bucket in ipairs({top,up,normal,down}) do
      for _,c in ipairs(bucket) do yield(c) end
    end
  else
    for _,c in ipairs(pool) do if not hidden(c) then yield(c) end end
  end
  for c in it,state,var do if not hidden(c) then yield(c) end end
end
return M
