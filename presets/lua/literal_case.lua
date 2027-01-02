-- A Chinese composition containing a capital may be an abbreviation or
-- identifier. Keep it selectable even when no dictionary can complete it.
local M = {}

function M.tags_match(seg, env)
  local ctx = env.engine.context
  local raw = ctx.input
  -- Exclude partial conversions and codes containing digits or punctuation.
  return seg.start == 0 and seg._end == #raw and raw:find("[A-Z]") ~= nil
     and not raw:find("[^A-Za-z]")
     and env.engine.schema.schema_id == "wanxiang" and not ctx:get_option("ascii_mode")
end

function M.func(input, env)
  local raw = env.engine.context.input
  local literal = Candidate("cree_literal_case", 0, #raw, raw, "")
  literal.preedit = raw
  yield(literal)
  -- Leave exact duplicates to the final uniquifier and keep the stream lazy.
  for cand in input:iter() do yield(cand) end
end

return M
