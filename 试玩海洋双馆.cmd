@echo off
setlocal
"%USERPROFILE%\.taptap-maker\lua-lsp-venv\Scripts\python.exe" "%~dp0devtools\island_trial.py" --galleries
if errorlevel 1 pause
endlocal
