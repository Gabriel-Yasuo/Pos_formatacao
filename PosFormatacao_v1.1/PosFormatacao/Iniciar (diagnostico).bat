@echo off
rem ==============================================================
rem  Pos-Formatacao - modo diagnostico
rem  Use somente se a interface nao abrir pelo Iniciar.bat.
rem  Mantem uma janela do PowerShell visivel com eventuais erros.
rem ==============================================================
setlocal
cd /d "%~dp0"
set "PSEXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PSEXE=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%PSEXE%" -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0PosFormatacao.ps1" -Diagnostico
echo.
echo Se a janela da ferramenta nao abriu, verifique as mensagens acima
echo e a pasta de logs: %ProgramData%\PosFormatacao\Logs
pause
