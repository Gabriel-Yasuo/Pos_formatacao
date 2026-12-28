@echo off
rem ==============================================================
rem  Pos-Formatacao - inicializador
rem  Abre a interface grafica. O pedido de administrador (UAC)
rem  e feito automaticamente pela propria ferramenta.
rem ==============================================================
setlocal
cd /d "%~dp0"

if not exist "%~dp0PosFormatacao.ps1" (
    echo [ERRO] O arquivo PosFormatacao.ps1 nao foi encontrado nesta pasta.
    echo Mantenha Iniciar.bat, PosFormatacao.ps1 e catalogo.json juntos.
    pause
    exit /b 1
)

set "PSEXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PSEXE=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"

start "" "%PSEXE%" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0PosFormatacao.ps1"
exit /b 0
