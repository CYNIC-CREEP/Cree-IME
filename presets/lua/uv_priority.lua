-- Keep the first genuine exact pronunciation ahead of a fuzzy u/v hit.
-- This runs before super_comment_preedit consumes the native tonal reading.
local M={}
local strip={}
for ch,group in pairs({a="āáǎà",e="ēéěè",i="īíǐì",o="ōóǒò",u="ūúǔù",v="üǖǘǚǜ"}) do
 for vowel in group:gmatch(utf8.charpattern) do strip[vowel]=ch end
end
local function plain(text)
 -- lüe/nüe already use both ue and ve in the upstream profile.
 return (text:gsub(utf8.charpattern,strip):gsub("([nl])ve$","%1ue"):gsub(" ",""))
end
local function reading(candidate,n)
 if not candidate or candidate.type~="phrase" or candidate.start~=0 or candidate._end~=n then return end
 local code=plain(candidate.comment or "")
 if #code==n then return code end
end
function M.init(env)
 local list=env.engine.schema.config:get_list("speller/algebra")
 if not list then return end
 for i=0,list.size-1 do
  local item=list:get_value_at(i)
  if item and item:get_string()=="fuzz/^([nl])u$/$1v/" then env.active=true;return end
 end
end
function M.tags_match(seg,env)
 if not env.active or seg.start~=0 then return false end
 local s=env.engine.context.input
 return #s<=40 and seg._end==#s and s:find("[nl][uv]")~=nil and s:match("^[a-z]+$")~=nil
end
function M.func(input,env)
 local ctx=env.engine.context
 local raw=ctx.input:gsub('([nl])ve$','%1ue')
 local it,state,var=input:iter()
 local first=it(state,var)
 if not first then return end
 var=first
 local code=reading(first,#raw)
 if not code or code==raw or code:gsub("v","u")~=raw:gsub("v","u") or
    ctx.caret_pos~=#raw or ctx:get_option("ascii_mode") then
  yield(first)
 else
  local held={first}
  for i=2,6 do
   local c=it(state,var)
   if not c then break end
   var=c
   if reading(c,#raw)==raw then yield(c);break end
   held[#held+1]=c
  end
  for _,c in ipairs(held) do yield(c) end
 end
 for c in it,state,var do yield(c) end
end
return M
