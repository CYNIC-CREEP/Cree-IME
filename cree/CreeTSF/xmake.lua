target("CreeTSF")
  set_kind("shared")
  add_files("./*.cpp", "CreeTSF.def")
  add_rules("add_rcfiles", "use_creeconstants")
  add_deps("CreeIPC", "CreeUI")
  local fname = ''
  if is_arch("x86") then
    fname = "cree.dll"
  elseif is_arch("x64") then
    fname = "creex64.dll"
  elseif is_arch("arm") then
    fname = "creeARM.dll"
  elseif is_arch("arm64") then
    fname = "creeARM64.dll"
  end
  set_filename(fname)

  add_files("$(projectdir)/PerMonitorHighDPIAware.manifest")
  add_shflags("/DEBUG /OPT:REF /OPT:ICF")
  before_build(function(target)
    local target_dir = path.join(target:targetdir(), target:name())
    if not os.exists(target_dir) then
      os.mkdir(target_dir)
    end
    target:set("targetdir", target_dir)
  end)

  after_build(function(target)
    os.cp(path.join(target:targetdir(), "cree*.dll"), "$(projectdir)/output")
    os.cp(path.join(target:targetdir(), "cree*.pdb"), "$(projectdir)/output")
  end)
