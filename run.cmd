@echo off
setlocal
cd /d "%~dp0"
call flutter build windows --release
if errorlevel 1 goto failure
for /d %%P in (build\windows\*) do if exist "%%P\runner\Release\pen_probe.exe" (
  start "" "%%P\runner\Release\pen_probe.exe"
  exit /b 0
)
:failure
echo Unable to build or locate the Windows runner.
pause
exit /b 1
