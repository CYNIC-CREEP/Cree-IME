-- Staged tables and lazy tails are tested with deterministic public fixtures.
package.path="cree/output/cree-data/lua/?.lua;"..package.path
local total=0
for _,name in ipairs({"chinese_mixed_v024","chinese_abbreviations","english_prefix"}) do
 local map=require("cree."..name)
 local n=0
 for code,words in pairs(map) do
   local found=map[code]
   assert(found and #found==#words and table.concat(found,"\t")==table.concat(words,"\t"),code)
   found[1]="changed"
   assert(map[code][1]==words[1],"a lookup must not change the stored table")
   n=n+1
 end
 assert(n>100 and not map[""] and not map["a\nb"] and not map["a:"],name)
 total=total+n
end
local calls=0
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function()calls=calls+1;return "pinyin" end}
package.loaded["cree.extra_options"]={init=function()end,values=function()return nil end}
package.loaded["cree.english_learning"]={init=function()end,fini=function()end}
local rank=require("cree.rank_v020")
local ctx={input="t",caret_pos=1,composition={empty=function()return false end,
            back=function()return {start=0,_end=1}end},get_option=function()return false end}
local env={engine={context=ctx,schema={schema_id="wanxiang"}}}
rank.init(env)
local function run(late)
 local rows,out={},{}
 for i=1,150 do rows[i]={type="phrase",start=0,_end=1,text="item"..i} end
 rows[1].type="custom_phrase"
 rows[2].text="她";rows[3].text="他";rows[late].text="它"
 local n=0
 local it={iter=function()return function()n=n+1;return rows[n]end end}
 local firstRead
 yield=function(c)firstRead=firstRead or n;out[#out+1]=c end
 rank.func(it,env)
 assert(out[1]==rows[1] and out[2]==rows[3] and out[3]==rows[2] and out[4]==rows[late])
 assert(#out==150 and out[150]==rows[150],"candidate tail was lost")
 assert(firstRead==(late>12 and late or 12),"unexpected lookahead")
end
run(4);run(83)
assert(calls==1,"repeated spelling mode scan")
local aliases=require("cree.latin_names_v025")
local symbols=require("cree.punctuation_v022")
local abbr=require("cree.abbreviation_v023")
local spell=require("cree.spelling")
local rules=require("cree.candidate_rules")
env.enabled=true;env.rules={};env.suppress=false;env.version="1"
ctx.get_property=function()return "1" end
for _,module in ipairs({aliases,symbols,abbr,spell,rules})do assert(not module.tags_match({},env))end
ctx.input="python";assert(aliases.tags_match({},env))
ctx.input="douhao";assert(symbols.tags_match({},env))
ctx.input="nh";assert(abbr.tags_match({},env))
ctx.input="tijaiao";assert(spell.tags_match({},env))
env.version="0";assert(rules.tags_match({},env),"changed rules must refresh")
env.version="1";env.overlay={tijaiao={}};assert(rules.tags_match({},env),"dynamic overrides must apply")
print("PASS: "..total.." compact keys, all ordered values, lazy tail, rule revisions and trigger guards")
