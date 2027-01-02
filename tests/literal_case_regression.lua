-- The real engine exercises final deduplication in learning_probe.h.
local filter = dofile("cree/output/cree-data/lua/cree/literal_case.lua")
local ctx = {get_option = function(self, name) return name == "ascii_mode" and self.ascii end}
local env = {engine = {context = ctx, schema = {schema_id = "wanxiang"}}}
local function applies(raw, start, stop)
  ctx.input = raw
  return filter.tags_match({start = start or 0, _end = stop or #raw}, env)
end

for _, raw in ipairs({"M","MA","Mabc","aBc","GitHub","Uabc","Q" .. string.rep("xy",64)}) do
  assert(applies(raw), raw)
end
for _, raw in ipairs({"","ma","nihao","U4E2D","R123","V1+2","N2025","/MA","`MA","A'B","A B","A_","A中"}) do
  assert(not applies(raw), raw)
end
assert(not applies("niMA",2) and not applies("MAxyz",0,2))
ctx.ascii = true
assert(not applies("MA"))
ctx.ascii = false
env.engine.schema.schema_id = "wanxiang_english"
assert(not applies("MA"))
env.engine.schema.schema_id = "wanxiang"

Candidate = function(kind, a, b, text, comment)
  return {type = kind, start = a, _end = b, text = text, comment = comment}
end
yield = coroutine.yield
local function run(raw, suggestions)
  assert(applies(raw))
  local i = 0
  local stream = {iter = function()
    return function()
      i = i + 1
      return suggestions[i]
    end
  end}
  local next_candidate = coroutine.wrap(function() filter.func(stream,env) end)
  local first = next_candidate()
  assert(i == 0 and first.start == 0 and first._end == #raw)
  assert(first.text == raw and first.preedit == raw)
  for _, c in ipairs(suggestions) do assert(next_candidate() == c) end
  assert(next_candidate() == nil)
end
run("Mabc", {})
local tail = {{text="MAC"},{text="MAN"},{text="MAP"},{text="MAD"}}
for i=1,90 do tail[#tail+1] = {text="tail"..i} end
run("MA", tail)
print("PASS: exact mixed case, empty menu, lazy candidate tail and scope guards")
