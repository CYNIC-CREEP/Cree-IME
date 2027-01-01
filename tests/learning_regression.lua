-- Verify that deferring a write handle doesn't disable explicit creation.
-- No database is ever opened by this fixture.
package.path="presets/lua/?.lua;"..package.path
local closed,created,updates=0,0,0
function Memory(engine,schema)
  created=created+1
  return {
    update_userdict=function(_,entry,count,prefix)
      assert(entry.text=="反查造词" and count==1 and prefix=="")
      updates=updates+1
      return true
    end,
    disconnect=function()closed=closed+1 end,
  }
end
local stock={init=function(env)
  env.main_translator_mode=true
  env.memory=Memory()
  env.en_memory={tag="en"}
end,func=function()end,fini=function(env)env.memory:disconnect()end}
local helper={init=function()end,func=function()end,tags_match=function()return true end,fini=function()end}
package.loaded["wanxiang/auto_phrase"]=stock
package.loaded["wanxiang/super_lookup"]=helper
local module=dofile("presets/lua/learning_v442.lua")
local function signal()
  local s={}
  function s:connect(f)
    s.fire=f
    return {disconnect=function()s.fire=nil end}
  end
  return s
end
local ctx={commit_notifier=signal(),update_notifier=signal(),property_update_notifier=signal()}
local now=1000
rime_api={get_time_ms=function()return now end}
local env={engine={context=ctx,schema={}}}
module.auto_phrase.init(env)
assert(created==1 and closed==1 and updates==0)
assert(env.en_memory.tag=='en' and module.auto_phrase.func==stock.func)
for _=1,500 do ctx.commit_notifier.fire(ctx) end
assert(created==1 and closed==1)
assert(env.memory:update_userdict({text="反查造词"},1,""))
assert(created==2 and closed==2 and updates==1)
ctx.property_update_notifier.fire(ctx,"unrelated")
assert(created==2)
ctx.property_update_notifier.fire(ctx,"cree_recent_focus")
ctx.property_update_notifier.fire(ctx,"cree_recent_focus")
assert(created==3 and closed==3)
ctx.commit_notifier.fire(ctx)
now=now+5000
ctx.property_update_notifier.fire(ctx,"cree_recent_focus")
assert(created==3)
module.auto_phrase.fini(env)
assert(not ctx.commit_notifier.fire and not ctx.property_update_notifier.fire)
module.lookup.init(env)
env.mem=Memory()
env.main_translator=Memory()
ctx.is_composing=function()return true end
ctx.update_notifier.fire(ctx)
assert(env.mem and env.main_translator and closed==3)
ctx.is_composing=function()return false end
ctx.update_notifier.fire(ctx)
assert(not env.mem and not env.main_translator and closed==5)
module.lookup.fini(env)
assert(not ctx.update_notifier.fire)
print("PASS: explicit dictionary writes, ordinary learning, focus and lookup cleanup")
