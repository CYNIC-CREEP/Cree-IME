-- Run after stage_data.py, using the real, generated spelling index.
package.path="cree/output/cree-data/lua/?.lua;"..package.path
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function()return "pinyin" end}
local f=dofile("presets/lua/spelling.lua")
local dictionary=require("cree.spell_index").words
local count=0
for s,entry in pairs(dictionary) do
  assert(dictionary[s]==entry,"packed lookup mismatch "..s)
  for i=1,#s do
    local mask=require("cree.spell_index").mask
    local bit=1 << (s:byte(i)-97)
    assert(mask(s,i,1)&bit~=0,"replacement filter dropped "..s)
    assert(mask(s:sub(1,i-1)..s:sub(i+1),i,0)&bit~=0,"insertion filter dropped "..s)
  end
  count=count+1
  assert(not f.suggest(s),"an exact indexed word acquired a correction")
end
assert(count>35000)
local function eq(code,expected)
  local word=f.suggest(code)
  assert(word==expected,code..": "..tostring(word).." vs "..tostring(expected))
end
for _,code in ipairs({"tijaiao","tijao","tijaio","tijiaoo","tijiap","tijioa"}) do eq(code,"提交") end
for k,v in pairs({jintain="今天",gognzuo="工作",weixni="微信",xitnog="系统",womeb="我们",
    diannoa="电脑",kaiifa="开发",daiam="代码",pengyuo="朋友",wentii="问题",nihaoo="你好",
    shurufaa="输入法",csehi="测试",shijain="时间",zhongguoo="中国",ruanjina="软件",
    wojintianyaotijaiaoshenqing="我今天要提交申请"}) do eq(k,v) end
for _,key in ipairs({"nihao","tijiao","tijia","nh","mor","hello","help","ni'hao","GitHub","a1bc","/wx","shurufa","xiexie"}) do eq(key,nil) end

function Candidate(kind,start,finish,text,comment) return {type=kind,start=start,_end=finish,text=text,comment=comment} end
local function page(raw,kind,first,enabled)
  local arr={Candidate(kind,0,#raw,first)}
  local ctx={input=raw,caret_pos=#raw,get_option=function()return false end,
    composition={empty=function()return false end,back=function()return {start=0,_end=#raw}end}}
  local env={enabled=enabled,engine={context=ctx,schema={schema_id="wanxiang"}}}
  local result={}
  yield=function(c) result[#result+1]=c.text end
  f.func({iter=function() local i=0;return function() i=i+1;return arr[i] end end},env)
  assert(ctx.input==raw)
  return result[1]
end
assert(page("tijaiao","sentence","提价奥",true)=="提交")
assert(page("tijaiao","sentence","提价奥",false)=="提价奥")
assert(page("tijaiao","custom_phrase","个人短语",true)=="个人短语")
assert(page("tijaiao","user_phrase","个人学习",true)=="个人学习")
local function order(raw,first,longer)
 local arr={Candidate("phrase",0,#raw,first),Candidate("sentence",0,#raw,longer),Candidate("phrase",0,#raw,"体教")}
 local ctx={input=raw,caret_pos=#raw,get_option=function()return false end,
   composition={empty=function()return false end,back=function()return {start=0,_end=#raw}end}}
 local out={}
 yield=function(c) out[#out+1]=c.text end
 f.func({iter=function()local i=0;return function()i=i+1;return arr[i]end end},
        {enabled=true,engine={context=ctx,schema={schema_id="wanxiang"}}})
 return out[2]
end
assert(order("weiqu","委屈","(╥﹏╥)")=="(╥﹏╥)")
for _,s in ipairs({"(╥﹏╥)","❤️❤️","《》《》","A/B","提交✅"}) do
 assert(order("tijiao","提交",s)==s)
end
assert(order("tijiao","提交","提价哦")=="体教")
print("PASS: exact readings protected",count,"typo and context cases passed")

-- Run the real adjacent software and correction filters. Their shared
-- six-entry scan must keep exact aliases ahead of speculative typo fixes.
local latin=dofile("presets/lua/latin_names_v025.lua")
local display=dofile("presets/lua/candidate_rules.lua")
local function chain(key,rows,rule)
 local ctx={input=key,caret_pos=#key,get_option=function()return false end,
    composition={empty=function()return false end,back=function()return {start=0,_end=#key}end}}
 local env={enabled=true,pinyin=true,suppress=true,rules={[key]=rule},
            engine={context=ctx,schema={schema_id="wanxiang"}}}
 local function apply(filter,input)
   local n,firstRead,out=0,nil,{}
   yield=function(c)firstRead=firstRead or n;out[#out+1]=c end
   filter.func({iter=function()return function()n=n+1;return input[n] end end},env)
   if filter==f then assert(firstRead<=6,"correction read beyond its window") end
   return out
 end
 local out=apply(display,apply(f,apply(latin,rows)))
 local text={}
 for i,c in ipairs(out) do text[i]=c.text end
 return table.concat(text,"|"),out
end
local function row(key,text,kind)
 return Candidate(kind or "table",0,#key,text)
end
local go={row("golang","golang"),row("golang","工具","phrase")}
assert(chain("golang",go)=="Go|波浪|工具")
local vite={row("vite","Vite+"),row("vite","vite"),row("vite","Vitest","completion")}
assert(chain("vite",vite)=="Vite|比特|Vite+|Vitest")
assert(chain("vite",vite,{Vite="hide"})=="比特|Vite+|Vitest")
assert(chain("vite",vite,{Vitest="top"})=="Vitest|Vite|比特|Vite+")
for _,kind in ipairs({"custom_phrase","user_table","user_phrase","phrase"}) do
 local items={row("vite","Vite+",kind),row("vite","vite")}
 local text,out=chain("vite",items)
 assert(out[1]==items[1],"must not displace a protected or non-table hit")
end
local edge={row("edge","额滴个","phrase"),row("edge","edge")}
assert(chain("edge",edge)=="额滴个|Edge|的歌")
-- Keep a genuine correction already present ahead of the alias exactly once.
local actual={row("edge","前项","phrase"),row("edge","的歌","phrase")}
local text,out=chain("edge",actual)
assert(text=="前项|的歌|Edge" and out[2]==actual[2])
for i=1,70 do vite[#vite+1]=row("vite","Vite"..i,"completion") end
local _,tail=chain("vite",vite)
assert(tail[1].text=="Vite" and tail[#tail]==vite[#vite] and #tail==#vite+1)
print("PASS: exact technology aliases, full candidate tail, native preferences and manual rules")

-- A stored split must not suppress a common intact reading. Preserve
-- candidate identity, manual preferences, deliberate splits and tails.
local function segment(code,kind,bad,split,good,whole)
 local a,b=row(code,bad,kind),row(code,good,"phrase")
 a.preedit,b.preedit=split,whole
 local items={a,b}
 local _,out=chain(code,items)
 return items,out
end
for _,kind in ipairs({"user_phrase","sentence","phrase"}) do
 local items,out=segment("duoshao",kind,"多杀哦","duo sha o","多少","duo shao")
 assert(out[1]==items[2] and out[2]==items[1] and #out==2)
 assert(chain("duoshao",items,{["多杀哦"]="top"})=="多杀哦|多少")
 assert(chain("duoshao",items,{["多少"]="hide"})=="多杀哦")
end
for _,kind in ipairs({"custom_phrase","user_table","table","completion","cree_name"}) do
 local items,out=segment("duoshao",kind,"多杀哦","duo sha o","多少","duo shao")
 assert(out[1]==items[1])
end
for _,case in ipairs({
 {"duosha'o","user_phrase","多杀哦","duo sha'o","多少","duo shao"},
 {"duoshao","user_phrase","多烧","duo shao","多少","duo shao"},
 {"duoshao","user_phrase","多沙哦","duo sha o","多少","duo sha o"},
 {"duoshao","user_phrase","多杀哦","duo sha o","多烧","duo shao"},
 {"duoshao","user_phrase","多杀哦","duo sha o","多少","duo shao x"},
 {"duoshao","user_phrase","多少个","duo sha o","多少","duo shao"},
 {"duoshao","user_phrase","躲沙哦","duo sha o","多少","duo shao"}
}) do
 local items,out=segment(table.unpack(case))
 assert(out[1]==items[1] and out[2]==items[2] and #out==2)
end
local split=segment("duoshao","user_phrase","多杀哦","duo sha o","多少","duo shao")
for i=1,70 do table.insert(split,2,row("duoshao","备选"..i,"phrase")) end
local _,long=chain("duoshao",split)
assert(#long==#split and long[1]==split[1] and long[#split]==split[#split])
print("PASS: joined ao reading with learned splits, explicit punctuation and manual overrides")

-- A valid competing final should remain available. A full correction must
-- consume every letter and show the intended pronunciation only on a hit.
for key,expected in pairs({quereng="确认",daiquereng="待确认",yiquereng="已确认",
    zaiciquereng="再次确认",querengxinxi="确认信息",querengyixia="确认一下",
    querengqueren="确认确认",querenquereng="确认确认",querengquereng="确认确认"}) do
  local original=row(key,"原候选","phrase")
  local text,items=chain(key,{original})
  assert(text==expected.."|原候选" and items[2]==original,key)
  assert(items[1].start==0 and items[1]._end==#key and items[1].preedit==key)
  assert(items[1].comment=="que ren")
end
assert(chain("quereng",{row("quereng","却仍","phrase")},{["却仍"]="top"})=="却仍|确认")
assert(chain("quereng",{row("quereng","却仍","phrase")},{["确认"]="hide"})=="却仍")
assert(chain("woquereng",{row("woquereng","我却仍","phrase")})=="我却仍|我确认")
assert(chain("qingniquereng",{row("qingniquereng","原候选","sentence")})=="原候选|请你确认")
for _,kind in ipairs({"user_phrase","custom_phrase","user_table","table"}) do
  assert(page("quereng",kind,"个人词",true)=="个人词")
end
assert(page("quereng","phrase","却仍",false)=="却仍")
for _,key in ipairs({"reng","rengran","rengjiu","rengxia","que'reng","querengran","queren","daiqueren","querenguo"}) do
  local _,_,hint=f.suggest(key)
  assert(not hint,key)
end
print("PASS: bounded confirmation corrections, genuine finals and manual ordering")
