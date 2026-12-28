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
assert(explicit('/rmzhangwei')[1]=='张伟')
assert(explicit('/rmshanzhiyuan')[1]=='单志远')
assert(explicit('/rmouyangxue')[1]=='欧阳雪')
assert(explicit('/renminglixiang')[1]=='李享')
assert(#explicit('/bq')==0)
local family,given=0,0
for _,a in pairs(require("cree.name_families")) do family=family+#a end
for _,a in pairs(require("cree.name_given")) do given=given+#a end
assert(family*given>=100000 and family*given<=300000)
local partial=set('lixiang');partial.start=2
assert(not names.F.tags_match(partial,fe))
ascii=true
assert(#explicit('/rmzhangwei')==0)
assert(ordinary('lixiang',{'raw'})[1]=='raw')
print('PASS: isolated name queries, private precedence, ordinary phrase protection',family*given)
