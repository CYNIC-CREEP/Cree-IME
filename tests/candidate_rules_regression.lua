-- Lua filter fixtures; not an IPC or real-engine test.
package.loaded["wanxiang/wanxiang"]={get_input_method_type=function() return "pinyin" end}
package.loaded["cree.english_common"]={hello=true,more=true}
local filter=dofile("presets/lua/candidate_rules.lua")
local function run(code,rows,words,ascii,schema,caret)
  local out={}
  yield=function(c) out[#out+1]=c.text end
  local list={size=#rows,get_value_at=function(_,i)return {get_string=function()return rows[i+1]end}end}
  local ctx={input=code,caret_pos=caret or #code,get_option=function()return ascii or false end,
    composition={empty=function()return false end,back=function()return {start=0,_end=#code}end}}
  local env={engine={context=ctx,schema={schema_id=schema or "wanxiang",config={get_list=function()return list end,get_bool=function()return true end}}}}
  filter.init(env)
  filter.func({iter=function()
    local i=0
    return function()
      i=i+1
      local w=words[i]
      if w then return {start=0,_end=#code,text=w} end
    end
  end},env)
  return table.concat(out,"|")
end
local hide={"mor\tmor\thide"}
assert(run("mor",hide,{"默认","mor","mor ","末日"})=="默认|末日")
assert(run("mor",hide,{"mor"},true)=="mor")
assert(run("mor",hide,{"mor"},false,"wanxiang_english")=="mor")
assert(run("mor",hide,{"mor"},false,"wanxiang",1)=="mor")
assert(run("hub",hide,{"湖北","hub"})=="湖北")
assert(run("mor",{},{"默认","mor"})=="默认")
assert(run("hub",{},{"hub"})=="hub")
assert(run("more",{},{"more","默认"})=="more|默认")
assert(run("hub",{"hub\thub\ttop"},{"湖北","hub"})=="hub|湖北")
assert(run("mor",{"mor\t末日\ttop","mor\t磨人\tup","mor\t默认\tdown","mor\tmor\thide"},{"默认","mor","磨人","沫若","末日"})=="末日|磨人|沫若|默认")
local many={}
for i=1,60 do many[i]="词"..i end
many[61]="mor"
local v=run("mor",{"mor\t词2\ttop","mor\tmor\thide"},many)
assert(v:match("^词2|词1|") and not v:find("mor",1,true))
assert(run("mor",{"mor\tmor\tinvalid"},{"mor"})=="mor")
print("PASS: candidate display preference and scoped Latin suppression fixtures (12 cases)")
