-- Only a reverse lookup needs a second dictionary writer. A permanently
-- subscribed Memory starts its own transaction on *every* confirmation,
-- finalizing the native translator's entry before BackSpace can undo it.
local upstream = require("wanxiang/auto_phrase")
local M = { func = upstream.func }
-- The Rime transaction is shared between sessions. Only the session of
-- the last confirmation may seal it at a focus boundary. Keep no text.
local generation = 0

local function guard_focus(env)
  local ctx = env.engine.context
  if not ctx.property_update_notifier or not rime_api or not rime_api.get_time_ms then return end
  env.cree_commit = ctx.commit_notifier:connect(function()
    generation = generation + 1
    env.cree_generation = generation
    env.cree_committed_at = rime_api.get_time_ms()
  end)
  env.cree_focus = ctx.property_update_notifier:connect(function(_, key)
    if key ~= "cree_recent_focus" or env.cree_generation ~= generation then return end
    env.cree_generation = nil
    local elapsed = rime_api.get_time_ms() - env.cree_committed_at
    if elapsed < 0 or elapsed >= 4000 then return end
    -- The SDK uses second-resolution timestamps for its three-second
    -- rollback. Releasing a same-dictionary handle commits pending writes
    -- (UserDictionary::~UserDictionary); never inject a key or delete a row.
    local barrier = Memory(env.engine, env.engine.schema)
    barrier:disconnect()
  end)
end
function M.fini(env)
  if env.cree_commit then env.cree_commit:disconnect();env.cree_commit=nil end
  if env.cree_focus then env.cree_focus:disconnect();env.cree_focus=nil end
  upstream.fini(env)
end


function M.init(env)
  upstream.init(env)
  if not env.main_translator_mode or not env.memory then return end
  env.memory:disconnect()
  guard_focus(env)
  env.memory = {
    disconnect = function() end,
    update_userdict = function(_, entry, commits, prefix)
      local writer = Memory(env.engine, env.engine.schema)
      local ok, result = pcall(writer.update_userdict, writer, entry, commits, prefix)
      writer:disconnect()
      if not ok then error(result) end
      return result
    end,
  }
end

-- Explicit reverse lookups own two additional readers. Do not let their
-- subscriptions survive into the next ordinary spelling or learn it twice.
local lookup = require("wanxiang/super_lookup")
local L = { func = lookup.func, tags_match = lookup.tags_match }

function L.init(env)
  lookup.init(env)
  local ctx=env.engine.context
  env.cree_release=ctx.update_notifier:connect(function(c)
    if not env.mem or c:is_composing() then return end
    env.mem:disconnect()
    env.mem=nil
    if env.main_translator and env.main_translator.disconnect then
      pcall(function() env.main_translator:disconnect() end)
    end
    env.main_translator=nil
  end)
end
function L.fini(env)
  if env.cree_release then env.cree_release:disconnect();env.cree_release=nil end
  lookup.fini(env)
end
return {auto_phrase=M, lookup=L}
