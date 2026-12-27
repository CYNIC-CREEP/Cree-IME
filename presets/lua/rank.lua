-- Cree scoped candidate ranking. Keep genuine candidates when available.
local cn=require("cree.chinese_priority")
local en
local common=require("cree.english_common")
local extras=require("cree.extra_options")
local learning=require("cree.english_learning")
local wx=require("wanxiang/wanxiang")
local M={}
function M.init(env)
  env.is_pinyin=wx.get_input_method_type(env)=="pinyin"
  env.english=env.engine.schema.schema_id=="wanxiang_english"
  if env.english and not en then en=require("cree.english_prefix") end
  -- Product defaults, independent of retired legacy preference keys.
  env.high_frequency=true
  env.common_only=false
  env.chinese_rank=true
  env.rank_diag_count=0
  extras.init(env)
  if env.english then learning.init(env) end
end
function M.fini(env) if env.english then learning.fini(env) end end
local function passthrough(input) for c in input:iter() do yield(c) end end
local function full(c,n) return c.start==0 and c._end==n end
local function raw_latin(c,raw)
  return (c.text or ""):match("^%s*(.-)%s*$")==raw
end
local function has_han(text)
  for _,u in utf8.codes(text) do
    if (u>=0x3400 and u<=0x9fff) or (u>=0x20000 and u<=0x323af) then return true end
  end
  return false
end
local function key(c,english)
  if english then return (c.text or ""):match("^%s*(.-)%s*$"):lower() end
  return c.text
end
function M.func(input,env)
  local ctx=env.engine.context
  local raw=ctx.input or ""
  local code=raw:lower()
  local comp=ctx.composition
  if not comp or comp:empty() or ctx:get_option("ascii_mode") or not code:match("^[a-z]+$") then passthrough(input);return end
  local seg=comp:back()
  if seg.start~=0 or seg._end~=#raw or ctx.caret_pos~=#raw then passthrough(input);return end
  local english=env.english
  if not english and (raw~=code or not env.is_pinyin) then passthrough(input);return end
  local order
  if english then order=en[code] elseif env.chinese_rank then order=cn[code] end
  local special=not english and extras.values(code,env) or nil
  if english and not env.high_frequency and not env.common_only then passthrough(input);return end
  -- Only inspect ordinary short lowercase pinyin when an exact rare Latin
  -- candidate might mask a genuine Chinese candidate. Never touch mixed/long input.
  local raw_guard=not english and #code>=2 and #code<=8 and not common[code]
  if not order and not special and not english and not raw_guard then passthrough(input);return end
  local it,state,var=input:iter()
  local pool,by,pool_keys={},{},{}
  -- Bounded lookahead; not a full candidate materialization.
  -- Unknown English prefixes need only preserve the exact raw spelling;
  -- avoid materializing 96 candidates for every additional letter.
  local lookahead=english and (order and 24 or 8) or ((order or special) and 96 or 16)
  for i=1,lookahead do
    local c=it(state,var);if not c then break end;var=c
    pool[#pool+1]=c
    if i==1 then
      local diag=not english and code=="mor" and env.rank_diag_count<8 and env.engine.schema.config and env.engine.schema.config:get_bool("cree_rank/diagnostic")
      if diag and log and log.info then
        env.rank_diag_count=env.rank_diag_count+1
        local first=c
        log.info("Cree rank v020 fixed probe: first_type="..(first and tostring(first.type):gsub("[^%w_]","") or "none").." raw="..tostring(first~=nil and raw_latin(first,raw)).." han="..tostring(first~=nil and has_han(first.text)))
      end
    end
    if full(c,#raw) then local k=key(c,english);pool_keys[#pool]=k;if not by[k] then by[k]=c end end

    -- The upstream custom-phrase filter emits its entire reserved group
    -- first. Once the promoted entries actually exist, stream the tail
    -- from this same iterator instead of materializing up to 96 results.
    if not english and not special and order and i>=12 and c.type~="custom_phrase"
       and by[order[1]] and (not order[2] or by[order[2]])
       and (#code~=1 or not order[3] or by[order[3]]) then break end
    if raw_guard and not order and not special and i==1 and (not full(c,#raw) or not raw_latin(c,raw) or c.type=="custom_phrase") then
      yield(c);for rest in it,state,var do yield(rest) end;return
    end
  end
  local seen={}
  local function emit(c,cached_key)
    if not cached_key and not full(c,#raw) then yield(c);return end
    local k=cached_key or key(c,english)
    if not seen[k] then seen[k]=true;yield(c) end
  end
  local function make(text,kind)
    local c=Candidate(kind,0,#raw,text,"")
    c.preedit=raw;return c
  end
  if english then
    local learned=learning.lookup(env,code)
    -- Keep complete common words exact, preserve case via native candidate.
    if common[code] or not order then emit(by[code] or make(raw,"completion")) end
    -- User choices outrank fixed suggestions, except an exact common word.
    for _,v in ipairs(learned) do emit(by[v:lower()] or make(v,"completion")) end
    local n=0
    for _,w in ipairs(order or {}) do
      if w~=code or n==0 then
        if n>=math.max(1,4-#learned) then break end
        emit(by[w] or make(w,"completion"));n=n+1
      end
    end
    -- Preserve the exact typed word before any remaining completion entries.
    emit(by[code] or make(raw,"completion"))
    for _,w in ipairs(order or {}) do emit(by[w] or make(w,"completion")) end
    if env.common_only then return end
  else
    -- Explicit custom phrases retain priority. Rank only a few validated entries;
    -- other original candidates and manual sort filter remain available.
    for _,c in ipairs(pool) do if full(c,#raw) and c.type=="custom_phrase" then emit(c) end end
    -- Preserve leading learned Chinese and common English. Rare exact Latin learned
    -- automatically is display-demoted only when a complete Han alternative exists.
    -- Explicit custom phrases and downstream manual sequence ordering still win.
    local first=pool[1]
    if first and full(first,#raw) and (first.type=="user_phrase" or first.type=="user_table") and not (raw_guard and raw_latin(first,raw)) then emit(first) end
    if raw_guard and first and full(first,#raw) and raw_latin(first,raw) and first.type~="custom_phrase" then
      for _,c in ipairs(pool) do
        if full(c,#raw) and c.type~="cree_symbol" and has_han(c.text) then emit(c);break end
      end
    end
    -- Preserve the leading complete native Chinese candidate for multi-letter inputs.
    -- Keep learned/model ranking ahead of static suggestions.
    if #code>1 and (order or special) then
      for _,c in ipairs(pool) do
        if full(c,#raw) and c.type~="cree_symbol" and has_han(c.text) then emit(c);break end
      end
    end
    for i,w in ipairs(order or {}) do
      if i>(#code==1 and 3 or 2) then break end
      if by[w] then emit(by[w])
      elseif #code==1 then emit(make(w,"cree_priority")) end
    end
    if special then
      local shown=0
      for _,c in ipairs(pool) do
        if full(c,#raw) and c.type~="cree_symbol" and has_han(c.text) and not seen[c.text] then
          emit(c);shown=shown+1
          if shown>=1 then break end
        end
      end
      for _,w in ipairs(special) do emit(by[w] or make(w,"cree_symbol")) end
    end
  end
  for i,c in ipairs(pool) do emit(c,pool_keys[i]) end
  for c in it,state,var do emit(c) end
end
return M
