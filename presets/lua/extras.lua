local options=require("cree.extra_options")
local wx=require("wanxiang/wanxiang")
local M={}
function M.init(env)
  env.is_pinyin=wx.get_input_method_type(env)=="pinyin"
  options.init(env)
end
function M.func(input,seg,env)
 local ctx=env.engine.context
 if ctx:get_option("ascii_mode") or not env.is_pinyin then return end
 if seg.start~=0 or seg._end~=#ctx.input or input~=ctx.input then return end
 local values=options.values(input,env)
 if not values then return end
 for _,v in ipairs(values) do
  local c=Candidate("cree_symbol",seg.start,seg._end,v,"")
  c.preedit=input;c.quality=-1;yield(c)
 end
end
return M
