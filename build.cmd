@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "LAZBUILD=C:\lazarus\lazbuild.exe"
if not exist "%LAZBUILD%" set "LAZBUILD=lazbuild.exe"
if not exist bin mkdir bin
"%LAZBUILD%" --build-mode=Default app\nano_logger.lpi || exit /b 1
if not exist bin\nano_logger.exe (
  echo ERROR: bin\nano_logger.exe was not produced
  exit /b 1
)
echo OK: bin\nano_logger.exe
