-- Use the real staged formatter, not a mock of its spacing rules.
package.path="cree/output/cree-data/lua/?.lua;"..package.path
package.loaded["wanxiang/wanxiang"]={is_special_mode=function()return false end}
local function signal()
 return {connect=function(self,fn)self.fire=fn;return {disconnect=function()self.fire=nil end}end}
end
function Candidate(kind,start,finish,text,comment)return {type=kind,start=start,_end=finish,text=text,comment=comment}end
function ShadowCandidate(c,kind,text,comment)return Candidate(kind,c.start,c._end,text,comment)end
local function render(schema,spacing)
 local run="a"
 local ctx={input="",commit_notifier=signal(),update_notifier=signal(),
  get_property=function()return run end,get_commit_text=function(self)return self.committed end}
 local config={get_string=function(_,key)if key=="wanxiang_english/english_spacing" then return spacing end end,
               get_double=function()return 5 end}
 local env={engine={context=ctx,schema={schema_id=schema,config=config}}}
 local f=schema=="wanxiang" and require("wanxiang/super_english").F or require("cree.english_boundary")
 f.init(env)
 local function emit(code,text,preedit)
   ctx.input=code;ctx.update_notifier.fire(ctx)
   local rows={}
   if text then rows[1]={text=text,preedit=preedit or code,comment="",type="phrase",start=0,_end=#code} end
   local result
   yield=function(c)result=c.text end
   f.func({iter=function()local i=0;return function()i=i+1;return rows[i]end end},env)
   return result
 end
 local function commit(text)
   ctx.committed=text;ctx.commit_notifier.fire(ctx)
   ctx.input="";ctx.update_notifier.fire(ctx)
 end
 commit("hello")
 local second=emit("world","world")
 if spacing=="smart" then
   assert(second==" world","the baseline must reproduce the unwanted space")
 else
   assert(second=="world","no space before a second selection")
   commit("Python")
   assert(emit("github","GitHub")=="GitHub")
   commit("你好")
   assert(emit("hello","hello")=="hello")
   assert(emit("helloworld","helloworld","hello world")=="helloworld")
   assert(emit("newyork","New York","new york")=="New York")
   assert(emit("manual","  keep  both  ")=="  keep  both  ")
   if schema=="wanxiang_english" then
     commit("hello")
     assert(emit("test","test")=="test")
     assert(emit("testcase",nil)=="testcase","no inferred fallback separator")
     run="b"
     assert(emit("testcasez",nil)==nil,"no cross-session fallback")
   end
 end
 f.fini(env)
end
for _,schema in ipairs({"wanxiang","wanxiang_english"})do
 render(schema,"smart")
 render(schema,"off")
end
print("PASS: pre-change smart spacing, mixed input, completion, fallback and literal spaces")
