-- Explicit per-code display preferences. No dictionary or learning writes.
local wx=require("wanxiang/wanxiang")
local M={}
local function trim(s) return (s or ""):match("^%s*(.-)%s*$") end
function M.init(env)
  env.rules={}
  local list=env.engine.schema.config:get_list("cree_candidate_rules")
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
function M.func(input,env)
  local ctx=env.engine.context
  local code=ctx.input or ""
  local rules=env.rules[code]
  if not rules or ctx:get_option("ascii_mode") or
     env.engine.schema.schema_id~="wanxiang" or
     wx.get_input_method_type(env)~="pinyin" or
     ctx.caret_pos~=#code then passthrough(input);return end
  local comp=ctx.composition
  if not comp or comp:empty() then passthrough(input);return end
  local seg=comp:back()
  if seg.start~=0 or seg._end~=#code then passthrough(input);return end
  local function action(c)
    if c.start~=0 or c._end~=#code then return nil end
    return rules[trim(c.text)]
  end
  local reorder=false
  for _,v in pairs(rules) do if v~="hide" then reorder=true;break end end
  -- Hiding is applied to the entire stream. A hide-only rule is streaming.
  if not reorder then
    for c in input:iter() do if action(c)~="hide" then yield(c) end end
    return
  end
  -- Bounded lookahead for ranking; never materialize the entire Rime menu.
  local top,up,normal,down={},{},{},{}
  local it,state,var=input:iter()
  for i=1,48 do
    local c=it(state,var)
    if not c then break end
    var=c
    local a=action(c)
    local bucket=a=="top" and top or a=="up" and up or a=="down" and down or normal
    if a~="hide" then bucket[#bucket+1]=c end
  end
  for _,bucket in ipairs({top,up,normal,down}) do
    for _,c in ipairs(bucket) do yield(c) end
  end
  for c in it,state,var do if action(c)~="hide" then yield(c) end end
end
return M
