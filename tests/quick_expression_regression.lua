-- Isolated fixture for the production translator, generated pinyin index and
-- collector. These assertions are complemented by native service key tests.
package.path = "cree/output/cree-data/lua/?.lua;presets/lua/?.lua;"..package.path
local records,db_opens={},0
package.loaded["wanxiang/userdb"]={LevelDb=function(name)
 assert(name=="cree_expression")
 db_opens=db_opens+1
 return {
  loaded=function()return false end,
  open=function()return true end,
  meta_fetch=function(_,key)return records[key] end,
  meta_update=function(_,key,value)
   assert(#value<=256 and value:match("^[%d,;]+$"),"only numeric IDs and frequency")
   records[key]=value;return true
  end
 }
end}
local emitted={}
function Candidate(kind,start,finish,text,comment)
 return {type=kind,start=start,_end=finish,text=text,comment=comment}
end
function yield(item)
 emitted[#emitted+1]=item
end
local quick=require("cree.quick_expression")
local function setup(flags)
 flags=flags or {}
 local ctx={input="",get_option=function()return flags.ascii end}
 ctx.commit_notifier={connect=function(_,callback)
  ctx.commit=callback
  return {disconnect=function()ctx.commit=nil end}
 end}
 ctx.get_commit_text=function()return ctx.text end
 local env={engine={context=ctx,schema={config={get_bool=function(_,key)return flags[key] end}}}}
 quick.init(env)
 local function send(raw,start)
  emitted={}
  ctx.input=raw
  quick.func(raw,{start=start or 0,_end=#raw},env)
  local seen,words={},{}
  for _,item in ipairs(emitted) do
   assert(item.start==0 and item._end==#raw and item.preedit==raw)
   assert(item.type=="cree_symbol" and not seen[item.text])
   assert(item.text~="" and utf8.len(item.text) and not item.text:find("[\r\n\t]"))
   words[#words+1]=item.text
   seen[item.text]=true
  end
  return words
 end
 local function choose(text)
  ctx.text=text
  if ctx.commit then ctx.commit(ctx) end
 end
 return env,ctx,send,choose
end
local env,ctx,send,choose=setup()
for _,code in ipairs({"nihao","/","/b","/emoji?cat","/emoji.cat","/emoji/cat","/sym","/wx","/rm","a/bq","/bq2","/fh/","/bq"..string.rep("a",48)}) do
 assert(#send(code)==0,code)
end
assert(#send("/bq",1)==0 and db_opens==0 and not package.loaded["cree.quick_catalog"])
local lengths={}
for _,pair in ipairs({{"/bq","/biaoqing","/emoji"},{"/ywz","/yanwenzi"},{"/fh","/fuhao"}}) do
 local first=send(pair[1])
 lengths[#lengths+1]=#first
 for i=2,#pair do assert(table.concat(send(pair[i]))==table.concat(first)) end
 assert(#first>=42)
end
assert(db_opens==1)
local checks={
 ["/bqha"]="😂",["/bqku"]="😭",["/bqxin"]="❤️",["/bqmao"]="🐱",
 ["/bqzan"]="👍",["/bqgou"]="🐶",["/bqshengqi"]="😡",["/fhdanwei"]="℃",
 ["/ywzkaixin"]="(＾▽＾)",["/ywzwuyu"]="(￣_￣)",["/fhjiantou"]="→",["/fhxuhao"]="①"
}
for input,word in pairs(checks)do assert(send(input)[1]==word,input) end
assert(#send("/bqkatfgfdg")==0)
assert(next(records)==nil)
local first=send("/bq")
choose("不能保存任意提交")
assert(next(records)==nil)
choose(first[4])
assert(send("/bq")[1]==first[4])
assert(send("/emoji")[1]==first[4])
assert(send("/ywz")[1]=="(＾▽＾)")
send("/bqmao");choose(first[4])
assert(not records.quick_emoji:find(",2$")) -- not offered for this search
for i=1,32 do send("/bq");choose(first[i]) end
local _,separators=records.quick_emoji:gsub(";","")
assert(separators==11)
quick.fini(env)
assert(ctx.commit==nil)
local env2,ctx2,again=setup()
assert(again("/bq")[1]==first[32])
quick.fini(env2)
local flags={["cree_extras/emoji"]=false,["cree_extras/kaomoji"]=false,["translator/enable_user_dict"]=false}
local hidden,c,off=setup(flags)
assert(#off("/bq")==0 and #off("/emoji")==0 and #off("/ywz")==0 and #off("/fh")>0)
assert(c.commit==nil)
quick.fini(hidden)
local muted,d,nonlearning=setup({["translator/enable_user_dict"]=false})
assert(nonlearning("/bq")[1]=="😂" and d.commit==nil)
quick.fini(muted)
local english,z,ascii=setup({ascii=true})
assert(#ascii("/bq")==0 and z.commit==nil)
quick.fini(english)

local uv=require("cree.uv_priority")
local function check_readings(raw,items,expect,enabled)
 local context={input=raw,caret_pos=#raw,get_option=function()return false end}
 local list={size=1,get_value_at=function()return {get_string=function()return enabled and "fuzz/^([nl])u$/$1v/" or "fuzz/^tian$/tain/" end}end}
 local state={engine={schema={config={get_list=function()return list end}},context=context}}
 uv.init(state)
 local applies=uv.tags_match({start=0,_end=#raw},state)
 if not enabled then assert(not applies);return end
 assert(applies)
 local input={iter=function()
  local i=0
  return function()
   i=i+1
   local row=items[i]
   if row then return Candidate(row[3] or "phrase",0,#raw,row[1],row[2]) end
  end
 end}
 emitted={};uv.func(input,state)
 assert(#emitted==#items and emitted[1].text==expect,raw)
end
check_readings("lv",{{"路","lù"},{"旅","lǚ"}},"旅",true)
check_readings("lu",{{"路","lù"},{"旅","lǚ"}},"路",true)
check_readings("lvshui",{{"卤水","lǔ shuǐ"},{"绿水","lǜ shuǐ"}},"绿水",true)
check_readings("lue",{{"略","lüè"},{"卤鹅","lǔ é"}},"略",true)
check_readings("nuhai",{{"女孩","nǚ hái","user_phrase"},{"怒海","nù hǎi"}},"女孩",true)
check_readings("nuhai",{},"",false)
print("PASS: slash aliases, search, local selection history, U/V priority. Unique default menus",table.unpack(lengths))
