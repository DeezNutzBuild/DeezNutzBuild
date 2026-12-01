@echo off
rem One-click GTA VI on VIctory-NVIDIA (DLSS + frame generation). ASCII only.
rem   PLAY_FRAMEGEN.cmd          menu (Series S starts by itself after 10 seconds)
rem   PLAY_FRAMEGEN.cmd 0..6     start that mode directly
rem   PLAY_FRAMEGEN.cmd check    only show paths and what is ready
setlocal
set "PS1=%~dp0scripts\play-gta6-framegen.ps1"
set "PSH=powershell"
where pwsh >nul 2>nul && set "PSH=pwsh"
if not exist "%PS1%" (
  echo Not found: %PS1%
  pause
  exit /b 1
)
if /i "%~1"=="check" (
  %PSH% -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -Check
  pause
  exit /b 0
)
set "PICK=%~1"
if not "%PICK%"=="" goto :run

echo ================================================
echo   GTA VI - VIctory-NVIDIA, DLSS + frame generation
echo   (RTX 50: frame generation 4x automatically)
echo ================================================
echo   0. Series S + DLSS Quality, no frame gen        (default, starts in 10 s)
echo   1. Series X 1440p + DLSS Quality + frame gen
echo   2. Series X 1440p + DLSS Quality, no frame gen
echo   3. Series S + DLSS Quality + frame gen         (faster, softer)
echo   4. Series X 1440p + DLSS Performance + frame gen
echo   5. EXTREME Series S: DLSS Performance + frame gen + big pools + High priority
echo   6. EXTREME Series X: 1440p DLSS Performance + frame gen + big pools + High priority
echo   Q. Quit
echo   (Settings saved in the game's F1 menu still go over the mode.)
echo.
choice /c 0123456Q /n /t 10 /d 0 /m "Choose 0-6 or Q: "
if errorlevel 8 goto :end
if errorlevel 7 (set "PICK=6") else if errorlevel 6 (set "PICK=5") else if errorlevel 5 (set "PICK=4") else if errorlevel 4 (set "PICK=3") else if errorlevel 3 (set "PICK=2") else if errorlevel 2 (set "PICK=1") else (set "PICK=0")

:run
echo.
%PSH% -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -Mode %PICK%

:end
echo.
pause
