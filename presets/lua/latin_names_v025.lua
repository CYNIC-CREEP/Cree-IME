-- Explicit, exact Latin technology-name aliases in Chinese pinyin only.
-- These are optional candidates, never automatic text replacement.
local wx=require("wanxiang/wanxiang")
-- A lookup only runs on exact spellings. The surrounding phrase is never
-- inferred by scanning application titles, clipboard data or prior commits.
local names={
  chatgpt="ChatGPT", openai="OpenAI", claude="Claude", gemini="Gemini", deepseek="DeepSeek",
  codex="Codex", copilot="Copilot", cursor="Cursor", grok="Grok", perplexity="Perplexity",
  ollama="Ollama", comfyui="ComfyUI", midjourney="Midjourney", huggingface="Hugging Face",
  github="GitHub", gitlab="GitLab", gitee="Gitee", git="Git", vscode="VS Code",
  visualstudio="Visual Studio", intellijidea="IntelliJ IDEA", jetbrains="JetBrains",
  androidstudio="Android Studio", pycharm="PyCharm", webstorm="WebStorm", datagrip="DataGrip",
  xcode="Xcode", sublime="Sublime Text", neovim="Neovim", typora="Typora", postman="Postman",
  python="Python", javascript="JavaScript", typescript="TypeScript", kotlin="Kotlin",
  java="Java", swift="Swift", cpp="C++", csharp="C#", golang="Go", rust="Rust", lua="Lua",
  ruby="Ruby", html="HTML", css="CSS", json="JSON", yaml="YAML", sql="SQL", markdown="Markdown",
  numpy="NumPy", pytorch="PyTorch", tensorflow="TensorFlow", fastapi="FastAPI", jupyter="Jupyter",
  langchain="LangChain", langgraph="LangGraph", matplotlib="Matplotlib", pandas="pandas",
  nodejs="Node.js", react="React", vue="Vue", nextjs="Next.js", vite="Vite", tailwindcss="Tailwind CSS",
  tauri="Tauri", electron="Electron", docker="Docker", kubernetes="Kubernetes", nginx="NGINX",
  postgresql="PostgreSQL", mysql="MySQL", sqlite="SQLite", redis="Redis", mongodb="MongoDB",
  firebase="Firebase", vercel="Vercel", cloudflare="Cloudflare", azure="Azure",
  windows="Windows", macos="macOS", linux="Linux", ubuntu="Ubuntu", debian="Debian",
  android="Android", ios="iOS", iphone="iPhone", ipad="iPad", macbook="MacBook", airpods="AirPods",
  google="Google", chrome="Chrome", microsoft="Microsoft", edge="Edge", firefox="Firefox",
  safari="Safari", brave="Brave", bing="Bing", gmail="Gmail", outlook="Outlook", icloud="iCloud",
  notion="Notion", obsidian="Obsidian", word="Word", excel="Excel", powerpoint="PowerPoint",
  office="Office", microsoftoffice="Microsoft Office", wps="WPS", onenote="OneNote",
  onedrive="OneDrive", googledrive="Google Drive", dropbox="Dropbox", teams="Teams",
  slack="Slack", zoom="Zoom", lark="Lark", dingtalk="DingTalk", wechat="WeChat", weixin="WeChat",
  telegram="Telegram", whatsapp="WhatsApp", discord="Discord", facebook="Facebook",
  instagram="Instagram", youtube="YouTube", tiktok="TikTok", twitter="Twitter", bilibili="bilibili",
  netflix="Netflix", spotify="Spotify", steam="Steam", epicgames="Epic Games", xbox="Xbox",
  playstation="PlayStation", nintendo="Nintendo", adobe="Adobe", photoshop="Photoshop",
  illustrator="Illustrator", lightroom="Lightroom", premiere="Premiere Pro", aftereffects="After Effects",
  figma="Figma", sketch="Sketch", canva="Canva", indesign="InDesign", blender="Blender",
  autocad="AutoCAD", solidworks="SOLIDWORKS", sketchup="SketchUp", maya="Maya", unity="Unity",
  unrealengine="Unreal Engine", davinciresolve="DaVinci Resolve", capcut="CapCut",
  powershell="PowerShell", windowsterminal="Windows Terminal", everything="Everything",
  winrar="WinRAR", vmware="VMware", virtualbox="VirtualBox", vlc="VLC", obs="OBS Studio",
  rime="Rime", creeime="Cree IME", zotero="Zotero", matlab="MATLAB", latex="LaTeX",
}
local prefix={yong="用",woyong="我用",shiyong="使用",dakai="打开",anzhuang="安装",
              gengxin="更新",xiazai="下载",yunxing="运行",qidong="启动"}
local suffix={wenjian="文件",xiangmu="项目",jiaocheng="教程",zhanghao="账号",
              wangzhan="网站",guanwang="官网",daima="代码",chajian="插件",
              banben="版本",shezhi="设置",wendang="文档",biaoge="表格"}
local function lookup(raw)
  if #raw<3 or #raw>28 then return end
  local code=raw:lower()
  if names[code] then return names[code],false end
  if #code<7 then return end
  -- Bounded lookups; never expand a cross product of software and phrases.
  for n=4,math.min(8,#code-3) do
    local p=prefix[code:sub(1,n)]
    if p then
      local name=names[code:sub(n+1)]
      if name then return p..name,true end
    end
    local s=suffix[code:sub(-n)]
    if s then
      local name=names[code:sub(1,-n-1)]
      if name then return name..s,true end
    end
  end
end
local M={}
-- Skip creating a pass-through coroutine when the input cannot match.
function M.tags_match(seg,env)
  return lookup(env.engine.context.input or "")~=nil
end
function M.func(input,env)
 local ctx=env.engine.context
 local raw=ctx.input or ""
 local name,mixed=lookup(raw)
 local comp=ctx.composition
 if not name or env.engine.schema.schema_id~="wanxiang" or
    wx.get_input_method_type(env)~="pinyin" or ctx:get_option("ascii_mode") or
    ctx.caret_pos~=#raw or not comp or comp:empty() then
   for c in input:iter() do yield(c) end;return
 end
 local seg=comp:back()
 if seg.start~=0 or seg._end~=#raw then for c in input:iter() do yield(c) end;return end
 local count,emitted=0,false
 local function alias()
   if not emitted then
     local c=Candidate("cree_latin_name",0,#raw,name,"")
     c.preedit=raw;yield(c);emitted=true
   end
 end
 for c in input:iter() do
   -- A complete software phrase beats an accidental pinyin split. A
   -- native custom phrase and the user's original spelling stay selectable.
   if count==0 and c.text~=name and c.type~="custom_phrase" and
      c.type~="user_phrase" and c.type~="user_table" then
     if mixed then
       alias()
     elseif c.start==0 and c._end==#raw then
       local literal=c.text:lower():gsub(" ","")
       local code=raw:lower()
       -- Native English tables can return a longer variant (e.g. Vite+)
       -- before the exact key. Never jump over a Chinese or learned result.
       if literal==code or ((c.type=="table" or c.type=="completion") and
          literal:match("^[%w%p]+$") and literal:sub(1,#code)==code) then alias() end
     end
   end
   if not emitted and count>=2 then alias() end
   if c.start==0 and c._end==#raw and c.text==name then
     if not emitted then yield(c);emitted=true;count=count+1 end
   else
     yield(c);count=count+1
   end
 end
 alias()
end
return M
