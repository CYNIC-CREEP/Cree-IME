-- Synthetic coverage of the lookup layer only, not final engine rank.
package.path="weasel/output/cree-data/lua/?.lua;"..package.path
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function()return "pinyin" end}
local f=require("cree.spelling")
local index=require("cree.spell_index")
local list={}
for code,entry in pairs(index.words) do
  if #code>=5 and #code<=14 then
    local text,n=entry:match("^(.+):(%d+)$")
    list[#list+1]={code=code,text=text,n=tonumber(n)}
  end
end
table.sort(list,function(a,b) if a.n~=b.n then return a.n>b.n end;return a.code<b.code end)
local neighbour={}
for _,r in ipairs({"qwertyuiop","asdfghjkl","zxcvbnm"}) do
  for i=1,#r do local j=i==#r and i-1 or i+1;neighbour[r:sub(i,i)]=r:sub(j,j) end
end
local groups={}
local started=os.clock()
for i=1,500 do
  local r=list[i]
  local s=r.code
  local k=2+(i-1)%(#s-2)
  local a,b,c=s:sub(1,k-1),s:sub(k,k),s:sub(k+1)
  local cases={extra=a..neighbour[b]..b..c,missing=a..c,repeated=a..b..b..c,adjacent=a..neighbour[b]..c,
               transposed=a..c:sub(1,1)..b..c:sub(2)}
  for kind,raw in pairs(cases) do
    local stats=groups[kind] or {n=0,conflict=0,hit=0,first=0}
    groups[kind]=stats
    if raw~=s then
      stats.n=stats.n+1
      if index.words[raw] or index.syllables[raw] then stats.conflict=stats.conflict+1 end
      local text,promote=f.suggest(raw)
      if text==r.text then
        stats.hit=stats.hit+1
        if promote then stats.first=stats.first+1 end
      end
    end
  end
end
for _,name in ipairs({"extra","missing","repeated","adjacent","transposed"}) do
 local a=groups[name]
 print(string.format("%s,%d,%d,%d,%d",name,a.n,a.conflict,a.hit,a.first))
end
print(string.format("CPU seconds %.4f",os.clock()-started))
