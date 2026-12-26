-- A cached English engine must not reuse the previous run's partial words.
-- The staged formatter preserves explicit spaces and skips automatic ones.
local original=require("cree.english_format").F
local M={}
function M.init(env)
  original.init(env)
  env.cree_run=env.engine.context:get_property("cree_rules_english_run")
end
function M.func(input,env)
  local run=env.engine.context:get_property("cree_rules_english_run")
  if env.cree_run~=run then
    env.cree_run=run
    env.prev_commit_is_eng=false
    env.last_commit_time=0
    if env.memory then env.memory={} end
  end
  return original.func(input,env)
end
function M.fini(env)
  original.fini(env)
end
return M
