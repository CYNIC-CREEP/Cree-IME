@echo off
echo Cree IME V0.02: direct install disabled. VM-only NSIS testing after build validation.
exit /b 1
@echo off

rem argument 1: [ /s | /t ] register ime as zh_CN | zh_TW keyboard layout
set install_option=/s
if /i "%1" == "/t" set install_option=/t

set CD_BACK=%CD%
cd "%~dp0"

if /i "%2" == "/register" goto register

echo stopping service from an older version.
call stop_service.bat

echo configuring preset input schemas...
CreeDeployer.exe /install

echo administrative permissions required. detecting permissions...
net session >nul 2>&1
if not %errorlevel% == 0 (
  echo elevating command prompt...
  cscript sudo.js "%~nx0" %install_option% /register
  exit /b
)

:register
echo registering Cree IME to your system.
echo install_option=%install_option%

cscript check_windows_version.js
if errorlevel 2 goto win7_x64_install
if errorlevel 1 goto xp_install

:win7_install
CreeSetup.exe %install_option%
rem regsvr32.exe /s "%CD%\cree.dll"
goto next

:win7_x64_install
CreeSetupx64.exe %install_option%
rem regsvr32.exe /s "%CD%\cree.dll"
rem regsvr32.exe /s "%CD%\creex64.dll"
goto next

:xp_install
CreeSetup.exe %install_option%
goto next

:next
reg add "HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Run" /v CreeServer /t REG_SZ /d "%CD%\CreeServer.exe" /f

:done
start CreeServer.exe

if /i "%2" == "/register" pause
echo installed.
cd "%CD_BACK%"
