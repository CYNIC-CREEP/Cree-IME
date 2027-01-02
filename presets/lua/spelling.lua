-- One-edit suggestions for the shipped full-pinyin profiles. All text
-- comes from indexed, verified readings. Never change ctx.input or commit.
local index=require("cree.spell_index")
local wx=require("wanxiang/wanxiang")
local english=require("cree.english_common")
local abbr=require("cree.chinese_abbreviations")
local extras=require("cree.pinyin_extras")
local mixed=require("cree.chinese_mixed_v024")
local words,syllables=index.words,index.syllables
local confirm=index.confirm or {}
local M={}
local neighbours={}
local rows={"qwertyuiop","asdfghjkl","zxcvbnm"}
for i,row in ipairs(rows) do
  for j=1,#row do
    local a=row:sub(j,j)
    neighbours[a]={}
    for k=math.max(1,i-1),math.min(3,i+1) do
      for l=math.max(1,j-1),math.min(#rows[k],j+1) do
        neighbours[a][rows[k]:sub(l,l)]=true
      end
    end
  end
end
local function decode(s)
  if s then
    local word,n=s:match("^(.+):(%d+)$")
    if word then return word,tonumber(n) end
  end
end
local function profile(config)
  -- Inspect the compiled profile once. Off, double pinyin, a custom
  -- algebra or a separate native corrector must not acquire new behaviour.
  if config:get_bool("translator/enable_correction") then return false end
  local list=config:get_list("speller/algebra")
  if not list then return false end
  for i=0,list.size-1 do
    local item=list:get_value_at(i)
    if item and item:get_string()=="fuzz/^tian$/tain/" then return true end
  end
  return false
end
function M.init(env)
  env.enabled=wx.get_input_method_type(env)=="pinyin" and profile(env.engine.schema.config)
end

-- Best exact segmentation from either end. A single frequent syllable
-- can provide context, but it cannot itself be the proposed correction.
local function segments(s,reverse)
  local n=#s
  local dp={[0]={cost=0,text=""}}
  for i=1,n do
    for j=math.max(0,i-20),i-1 do
      local base=dp[j]
      if base then
        local key=reverse and s:sub(n-i+1,n-j) or s:sub(j+1,i)
        local word,freq=decode(words[key])
        local cost=word and 4-math.min(math.log(freq/1500),6)*0.35 or 5
        word=word or syllables[key]
        if word and word~="" and (not dp[i] or base.cost+cost<dp[i].cost) then
          dp[i]={cost=base.cost+cost,text=reverse and word..base.text or base.text..word}
        end
      end
    end
  end
  return dp
end
local function spellable(s)
  local ok={[0]=true}
  for i=1,#s do
    for k=math.max(0,i-6),i-1 do
      if ok[k] and syllables[s:sub(k+1,i)] then ok[i]=true;break end
    end
  end
  return ok[#s]
end
local letters="abcdefghijklmnopqrstuvwxyz"
local function one_edit(raw)
  local best,score=nil,-100
  local n=#raw
  local function test(key,bonus)
    local entry=words[key]
    if not entry then return end
    local word,weight=decode(entry)
    local rank=math.log(weight)+bonus
    if rank>score then score=rank;best=word end
  end
  for i=1,n+1 do
    local a,b=raw:sub(1,i-1),raw:sub(i+1)
    local c=raw:sub(i,i)
    if i<=n then
      test(a..b,(a:sub(-1)==c or b:sub(1,1)==c) and 4.5 or 2.1)
      if i<n and c~=b:sub(1,1) then test(a..b:sub(1,1)..c..b:sub(2),4) end
    end
    -- The packed dictionary proves which letters could occur here.
    -- Keep the original traversal order and scores for every possible hit.
    local insert=n<20 and index.mask(raw,i,0) or 0
    local replace=i<=n and n<=20 and index.mask(raw,i,1) or 0
    for j=1,26 do
      local bit=1 << (j-1)
      if ((insert | replace) & bit)~=0 then
        local d=letters:sub(j,j)
        if (insert & bit)~=0 then test(a..d..c..b,d==c and 2.3 or 1.5) end
        if (replace & bit)~=0 and c~=d then test(a..d..b,neighbours[c][d] and 2.8 or -0.8) end
      end
    end
  end
  return best,score
end
-- "reng" is itself valid. Only correct this ambiguous final within a
-- verified 确认 reading, never by replacing it across the whole schema.
local function confirmation(s)
  local match=confirm[s]
  if match then return match[1],match[2] end
  local start,stop=s:find("quereng",1,true)
  if not start or not confirm.quereng then return end
  local word=confirm.quereng[1]
  local before,after=s:sub(1,start-1),s:sub(stop+1)
  -- Preserve both words when a user continues typing without a space.
  if before=="" and (after=="queren" or after=="quereng") then return word..word,true end
  if after=="" then
    local prefix=decode(words[before])
    if prefix then return prefix..word,prefix==word end
  end
end
local function suggest(s)
  if #s<4 or #s>40 or words[s] or syllables[s] or english[s] or abbr[s]
      or not s:match("^[a-z]+$") then return end
  local corrected,prefer=confirmation(s)
  if corrected then return corrected,prefer and not mixed[s],"que ren" end
  local valid=spellable(s)
  local word,score
  if #s<=21 then word,score=one_edit(s) end
  if word and (not valid or score>=11) then return word,not valid and not mixed[s] and score>=9 end
  if valid or #s<9 then return end
  local left,right=segments(s,false),segments(s,true)
  local spans={}
  for i=0,#s-4 do
    if left[i] then
      for j=math.max(0,#s-i-21),#s-i-4 do
        if right[j] and i+j>0 then
          local cost=left[i].cost+right[j].cost
          spans[#spans+1]={i=i,j=j,cost=cost,priority=cost+1.8*math.abs(#s-i-j-6)}
        end
      end
    end
  end
  table.sort(spans,function(a,b)
    if a.priority~=b.priority then return a.priority<b.priority end
    if a.i~=b.i then return a.i<b.i end
    return a.j<b.j
  end)
  -- Bound both substitutions and temporary strings for long compositions.
  local best,bestScore=nil,-math.huge
  for k=1,math.min(6,#spans) do
    local p=spans[k]
    local middle=s:sub(p.i+1,#s-p.j)
    if not words[middle] and not spellable(middle) then
      local fixed,rank=one_edit(middle)
      if fixed and rank-p.cost>bestScore then
        bestScore=rank-p.cost
        best=left[p.i].text..fixed..right[p.j].text
      end
    end
  end
  -- Context assembled from several readings is always an alternative.
  return best,false
end
M.suggest=suggest
local function only_han(s)
  if not utf8.len(s) then return false end
  for _,cp in utf8.codes(s) do
    if not ((cp>=0x3400 and cp<=0x9fff) or (cp>=0x20000 and cp<=0x323af)) then return false end
  end
  return true
end
local function protected(c)
  return c.type=="custom_phrase" or c.type=="user_phrase" or c.type=="user_table" or
    c.type=="table" or c.type=="completion" or c.type=="punct"
end
-- A learned final "a o" can outrank a common whole "ao" reading,
-- e.g. duo sha o over duo shao. Never rewrite a reading, invent a
-- candidate or erase learning. An explicit separator bypasses this filter.
local function split_ao(c,s,word,freq)
  if freq<30000 or s:sub(-2)~="ao" or c.start~=0 or c._end~=#s then return end
  if c.type~="user_phrase" and c.type~="sentence" and c.type~="phrase" then return end
  local text,pre=c.text,c.preedit or ""
  if #text~=#word+3 or text:sub(1,-7)~=word:sub(1,-4) or
     not (text:sub(-3)=="哦" or text:sub(-3)=="噢" or text:sub(-3)=="喔") or
     pre:sub(-3)~="a o" or pre:gsub(" ","")~=s then return end
  return pre:sub(1,-3).."o"
end
-- Skip creating a pass-through coroutine when the input cannot match.
function M.tags_match(seg,env)
  local s=env.engine.context.input or ""
  return env.enabled and #s>=4 and #s<=40 and not extras[s] and s:match("^[a-z]+$")~=nil
end
function M.func(input,env)
  local function pass() for c in input:iter() do yield(c) end end
  if not env.enabled or env.engine.schema.schema_id~="wanxiang" then pass();return end
  local ctx=env.engine.context
  local s=ctx.input or ""
  if extras[s] or #s<4 or #s>40 or ctx.caret_pos~=#s or ctx:get_option("ascii_mode") or not s:match("^[a-z]+$")
     or not ctx.composition or ctx.composition:empty() then pass();return end
  local seg=ctx.composition:back()
  if seg.start~=0 or seg._end~=#s or (seg.has_tag and not seg:has_tag("abc")) then pass();return end
  local word,freq=decode(words[s])
  local fix,strong
  if not word then
    if env.last~=s then
      env.last=s
      env.fix,env.strong,env.hint=suggest(s)
    end
    fix,strong=env.fix,env.strong
  end
  if not fix and (not word or freq<10000) then pass();return end
  local it,state,var=input:iter()
  local pool={}
  local real,alias_at,joined
  for i=1,(fix and 6 or 8) do
    local c=it(state,var)
    if not c then break end
    var=c;pool[i]=c
    if fix and c.start==0 and c._end==#s then
      if c.text==fix then real=c end
      if c.type=="cree_latin_name" then alias_at=i end
    end
    if i==1 and word and c.text~=word then
      joined=split_ao(c,s,word,freq)
      if not joined then break end
    elseif joined then
      -- Only re-rank a genuine, already available full-span candidate.
      if c.type=="custom_phrase" or c.type=="user_table" then break end
      if c.text==word and c.start==0 and c._end==#s and c.preedit==joined and
         (c.type=="phrase" or c.type=="user_phrase") then
        pool[i]=nil
        yield(c)
        break
      end
      if i==6 then break end
    end
  end
  local first=pool[1]
  if fix then
    -- Exact technology aliases and the native entries ahead of them
    -- outrank typo guesses. Only use the existing six-entry lookahead.
    local keep=alias_at or (first and (not strong or protected(first) or first.text==fix) and 1 or 0)
    local shown=false
    for i=1,keep do
      local c=pool[i]
      if c==real or (i==1 and c.text==fix) then shown=true end
      yield(c)
    end
    if not shown then
      if not real then
        real=Candidate("cree_correction",0,#s,fix,env.hint or "")
        real.preedit=s
      end
      yield(real)
    end
    for i=keep+1,#pool do
      if pool[i]~=real then yield(pool[i]) end
    end
  else
    -- Only demote over-segmented alternatives under a strong exact winner.
    -- Keep genuine same-length homophones, personal phrases and the winner.
    local late={}
    for i,c in ipairs(pool) do
      if i>1 and c.start==0 and c._end==#s and not protected(c) and
          c.type~="cree_symbol" and only_han(c.text) and utf8.len(c.text)>utf8.len(word) then
        late[#late+1]=c
      else yield(c) end
    end
    for _,c in ipairs(late) do yield(c) end
  end
  for c in it,state,var do yield(c) end
end
return M
