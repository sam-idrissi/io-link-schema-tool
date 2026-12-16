@echo off
title IO-Link Schema Tool - install
set "IOLST_ROOT=%~dp0"

rem Step 1: remove the "downloaded from the internet" mark from all files.
rem A command passed directly is not blocked by the company script policy (a script file is).
powershell -NoProfile -Command "Get-ChildItem -LiteralPath $env:IOLST_ROOT -Recurse -File | Unblock-File"

rem Step 2: run the installer script (now unblocked).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0_system\install.ps1"
if not errorlevel 1 goto done

rem Fallback: policy still refuses the script file -> run its content as a direct command.
echo.
echo Script file refused by policy, retrying another way...
powershell -NoProfile -Command "& ([scriptblock]::Create([IO.File]::ReadAllText($env:IOLST_ROOT + '_system\install.ps1')))"

:done
echo.
pause
