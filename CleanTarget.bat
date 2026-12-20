@echo off
setlocal

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"

REM 1. Remove Keil/IAR build output directories (never touch .git or local tool dirs)
for /d /r "%ROOT%" %%d in (Objects Listings Output Debug Release settings) do (
    if exist "%%~fd\" call :RemoveDir "%%~fd"
)

REM 2. Remove Keil/IAR build intermediate files (*.py is intentionally NOT deleted)
for /r "%ROOT%" %%f in (*.bak *.ddk *.edk *.lst *.lnp *.mpf *.mpj *.obj *.omf *.plg *.rpt *.tmp *.__i *._2i *.fed *.l2p *.crf *.o *.d *.axf *.tra *.dep *.iex *.bin) do (
    if exist "%%~ff" call :RemoveFile "%%~ff"
)
for /r "%ROOT%" %%f in (*.uvguix.* *.dblite *.uvgui.* *.vpwhist *.vtg *.vpj *.vpw *.hex *.out *.sim *.map *.browse *.linf *.pbd *.pbi *.xcl *.db *.log *.ewd *.ewt JLinkLog.txt EventRecorderStub.scvd JLinkSettings.ini) do (
    if exist "%%~ff" call :RemoveFile "%%~ff"
)

exit /b 0

:RemoveDir
call :IsProtected "%~1"
if errorlevel 1 exit /b 0
echo del dir: %~1
rd /s /q "%~1" 2>nul
exit /b 0

:RemoveFile
call :IsProtected "%~1"
if errorlevel 1 exit /b 0
echo del file: %~1
del /f /q "%~1" 2>nul
exit /b 0

:IsProtected
setlocal EnableDelayedExpansion
set "P=%~1\"
if not "!P:\.git\=!"=="!P!" (endlocal & exit /b 1)
if not "!P:\.agents\=!"=="!P!" (endlocal & exit /b 1)
if not "!P:\.codeartsdoer\=!"=="!P!" (endlocal & exit /b 1)
if not "!P:\.security\=!"=="!P!" (endlocal & exit /b 1)
if not "!P:\.vscode\=!"=="!P!" (endlocal & exit /b 1)
if not "!P:\.claude\=!"=="!P!" (endlocal & exit /b 1)
endlocal & exit /b 0
