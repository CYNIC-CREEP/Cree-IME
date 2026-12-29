-- Synthetic checks over the real staged name data. No profile access.
package.path="cree/output/cree-data/lua/?.lua;"..package.path
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function() return "pinyin" end}
local names=require("cree.names")
local private={"lixiang\t李享\tlǐ xiǎng","shanjie\t单杰\tshàn jié"}
local config={get_list=function(_,path)
  assert(path=="cree_name_directory")
  return {size=#private,get_value_at=function(_,n)
    return {get_string=function() return private[n+1] end}
  end}
end}
local ascii=false
local ctx={get_option=function()return ascii end}
local eng={context=ctx,schema={schema_id="wanxiang",config=config}}
local te,fe={engine=eng},{engine=eng}
names.T.init(te);names.F.init(fe)
local out={}
function Candidate(kind,start,finish,text,comment)
  return {type=kind,start=start,_end=finish,text=text,comment=comment}
end
function yield(c)out[#out+1]=c.text end
local function set(key)
  out={}
  ctx.input=key
  ctx.caret_pos=#key
  return {start=0,_end=#key}
end
local function explicit(key)
  names.T.func(key,set(key),te)
  return out
end
local function ordinary(key,leading)
  local seg=set(key)
  if not names.F.tags_match(seg,fe) then return leading end
  local input={iter=function()
    local i=0
    return function()
      i=i+1
      if leading[i] then return Candidate("phrase",0,#key,leading[i],"") end
    end
  end}
  names.F.func(input,fe)
  return out
end
assert(ordinary('wangzhe',{'王者','望着'})[1]=='王者')
assert(ordinary('lixiang',{'理想','李享'})[1]=='李享')
assert(ordinary('shanjie',{'删解'})[1]=='单杰')
assert(ordinary('wojiaozhangwei',{'我叫张维'})[1]=='我叫张伟')
assert(ordinary('lianxiliming',{'联系黎明'})[1]=='联系李明')
assert(ordinary('zhangweihaishiliming',{'原句'})[2]=='张伟还是李明')
assert(ordinary('lixianghaishiyangguang',{'理想还是阳光'})[1]=='理想还是阳光')
assert(ordinary('woshixuesheng',{'我是学生'})[1]=='我是学生')
assert(ordinary('lianxixuesheng',{'联系学生'})[1]=='联系学生')
assert(not package.loaded["cree.name_public"],'never load public index in ordinary typing')
-- Generate full and abbreviated menus from the same private readings.
-- A synthetic store checks commit-only learning and no plaintext at rest.
assert(not package.loaded["cree.name_public_initials"])
local enabled=true
local history=nil
local opens,reads,writes,callbacks=0,0,0,0
local store={
 loaded=function()return true end,
 meta_fetch=function(_,key)assert(key=="rank");reads=reads+1;return history end,
 meta_update=function(_,key,value)
   assert(key=="rank" and #value<=4096 and value:match("^[0-9,;]+$"))
   history=value
   writes=writes+1
   return true
 end
}
package.loaded["wanxiang/userdb"]={LevelDb=function(name)
 assert(name=="cree_name_frequency");opens=opens+1;return store
end}
config.get_bool=function(_,key)assert(key=="translator/enable_user_dict");return enabled end
ctx.commit_notifier={connect=function(_,fn)
 assert(not ctx.oncommit)
 callbacks=callbacks+1;ctx.oncommit=fn
 return {disconnect=function()ctx.oncommit=nil;callbacks=callbacks-1 end}
end}
local function reload()
 names.T.fini(te);names.F.fini(fe)
 assert(callbacks==0)
 te={engine=eng};fe={engine=eng}
 names.T.init(te);names.F.init(fe)
end
local function select_name(code,text,status,kind)
 set(code)
 ctx.composition={empty=function()return false end,back=function()
  return {start=0,_end=#code,status=status or "kConfirmed"}
 end}
 ctx.get_selected_candidate=function()return Candidate(kind or "cree_name",0,#code,text,"") end
 ctx.get_commit_text=function()return text end
 if ctx.oncommit then ctx.oncommit(ctx) end
end
local examples={
 "anan\t安安\tān ān","annianna\t安妮安娜\tān nī ān nà",
 "lixiang\t李享\tlǐ xiǎng",
 "yujing\t虞镜\tyú jìng","yujing\t虞静\tyú jìng",
 "hanjinfan\t韩锦帆\thán jǐn fān","ouyangxue\t欧阳雪\tōu yáng xuě",
 "lvqi\t吕琪\tlǚ qí","yujingjing\t俞晶晶\tyú jīng jīng",
 "ouyangzhi\t欧阳志\tōu yáng zhì","zhangzhong\t张中\tzhāng zhōng"
}
private=examples
reload()
assert(opens==0 and callbacks==1)
assert(ordinary("hjf",{"胡椒粉","怀旧服","好家风"})[3]=="韩锦帆")
assert(ordinary("lq",{"录取","篮球","力量"})[3]=="吕琪")
assert(ordinary("zz",{"正在","自己"})[3]=="张中")
assert(ordinary("oyx",{"欧阳修","欧阳询"})[3]=="欧阳雪")
assert(ordinary("oyz",{"欧阳","欧洲"})[3]=="欧阳志")
assert(ordinary("yjj",{"研究局","一节街"})[3]=="俞晶晶")
assert(opens==0)
assert(table.concat(ordinary("anan",{"安安"}),",")=="安安,安妮安娜")
local lead={"已经","意见","研究","虞静","虞镜","一家"}
assert(table.concat(ordinary("yj",lead),",")=="已经,意见,虞镜,虞静,研究,一家")
assert(table.concat(ordinary("yj",{"虞镜","已经","虞静","意见"}),",")=="已经,意见,虞镜,虞静")
assert(ordinary("yj",{"已经"})[2]=="虞镜")
assert(ordinary("yujing",{"预警","虞镜"})[1]=="虞镜")
assert(ordinary("yjx",{"意见箱"})[1]=="意见箱")
assert(not package.loaded["cree.name_public_initials"] and writes==0)
assert(explicit("/rmanan")[2]=="安妮安娜")
select_name("yj","虞静","kGuess")
select_name("yj","虞静","kConfirmed","phrase")
select_name("yj","普通词")
select_name("other","虞静")
assert(writes==0)
select_name("yj","虞静")
assert(writes==1)
assert(ordinary("yj",lead)[3]=="虞静" and ordinary("yujing",{"预警"})[1]=="虞静")
assert(explicit("/rmyj")[1]=="虞静")
assert(explicit("/renmingyujing")[1]=="虞静")
assert(explicit("/rmoyx")[1]=="欧阳雪")
assert(explicit("/rmzw")[1]=="张伟")
select_name("yujing","虞静")
select_name("/rmyj","虞镜")
assert(ordinary("yj",lead)[3]=="虞静")
select_name("/renmingyujing","虞镜")
assert(ordinary("yujing",{"预警"})[1]=="虞镜") -- tie uses the latest actual choice
select_name("yj","虞静")
reload()
assert(ordinary("yj",lead)[3]=="虞静" and explicit("/rmyj")[1]=="虞静")
local state=history
enabled=false
local calls=reads+opens+writes
reload()
assert(ordinary("yj",lead)[3]=="虞镜" and explicit("/rmyj")[1]=="虞镜")
select_name("yj","虞静")
assert(history==state and callbacks==0 and reads+opens+writes==calls)
enabled=true
private={}
reload()
assert(callbacks==0)
assert(table.concat(ordinary("yj",{"已经","意见"}),",")=="已经,意见")
assert(ordinary("yujing",{"预警"})[1]=="预警")
private=examples
history=nil
reload()
assert(ordinary("yj",lead)[3]=="虞镜")
assert(explicit('/rmzhangwei')[1]=='张伟')
assert(explicit('/rmshanzhiyuan')[1]=='单志远')
assert(explicit('/rmouyangxue')[1]=='欧阳雪')
assert(explicit('/rmyujing')[1]=='虞镜')
assert(explicit('/renminglixiang')[1]=='李享')
assert(#explicit('/bq')==0)
local family,given=0,0
for _,a in pairs(require("cree.name_families")) do family=family+#a end
for _,a in pairs(require("cree.name_given")) do given=given+#a end
assert(family*given>=100000 and family*given<=300000)
local partial=set('lixiang');partial.start=2
assert(not names.F.tags_match(partial,fe))
local shortSeg=set('yj');ctx.caret_pos=1
assert(not names.F.tags_match(shortSeg,fe))
ascii=true
assert(#explicit('/rmzhangwei')==0)
assert(ordinary('lixiang',{'raw'})[1]=='raw')
print('PASS: isolated name queries, private precedence, ordinary phrase protection',family*given)
