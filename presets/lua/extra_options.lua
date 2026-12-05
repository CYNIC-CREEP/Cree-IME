-- Cree additions only; the upstream emoji switch is independent.
local data=require("cree.pinyin_extras")
local symbols={jia=true,jiajia=true,jiahao=true,jian=true,jianhao=true,jianqu=true,cheng=true,chengyi=true,chenghao=true,chu=true,chuyi=true,chuhao=true,jiajianchengchu=true}
local M={}
function M.init(env)
 local cfg=env.engine.schema.config
 env.cree_emoji=cfg:get_bool("cree_extras/emoji")~=false
 env.cree_kaomoji=cfg:get_bool("cree_extras/kaomoji")~=false
 env.cree_extra_count=cfg:get_int("cree_extras/count")==1 and 1 or 2
end
function M.values(code,env)
 local raw=data[code]
 if not raw then return nil end
 if symbols[code] then return raw end
 local out={}
 if env.cree_emoji and raw[1] then out[#out+1]=raw[1] end
 if env.cree_kaomoji and raw[2] and #out<env.cree_extra_count then out[#out+1]=raw[2] end
 if #out>0 then return out end
 return nil
end
return M
