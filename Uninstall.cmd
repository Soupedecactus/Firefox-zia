@echo off
rem Runs scripts\uninstall.ps1 for this process only (no system-wide policy change).
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\uninstall.ps1" %*
if errorlevel 1 (
  echo.
  echo Firefox-Zia: the operation failed. See the messages above.
  pause
  exit /b 1
)
exit /b 0
