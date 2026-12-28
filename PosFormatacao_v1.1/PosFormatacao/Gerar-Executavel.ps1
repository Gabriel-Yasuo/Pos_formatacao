#Requires -Version 5.1
<#
    Gera o PosFormatacao.exe a partir do PosFormatacao.ps1 usando o módulo PS2EXE.
    Execute no Windows (PowerShell 5.1):

        powershell -ExecutionPolicy Bypass -File .\Gerar-Executavel.ps1 -InstalarModulo

    -InstalarModulo instala o PS2EXE da PowerShell Gallery para o usuário atual, se ainda não estiver instalado
    (requer internet). O executável gerado:
      • pede administrador automaticamente (manifesto requireAdministrator);
      • roda em 64 bits, modo STA, sem janela de console;
      • deve ficar na mesma pasta do catalogo.json (e da pasta Instaladores, se usada).
#>
[CmdletBinding()]
param([switch]$InstalarModulo)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$src  = Join-Path $root 'PosFormatacao.ps1'
$out  = Join-Path $root 'PosFormatacao.exe'

Write-Host '1/4  Verificando sintaxe do script…'
$tok = $null; $err = $null
[void][Management.Automation.Language.Parser]::ParseFile($src, [ref]$tok, [ref]$err)
if ($err.Count -gt 0) {
    $err | ForEach-Object { Write-Host ("     Linha {0}: {1}" -f $_.Extent.StartLineNumber, $_.Message) -ForegroundColor Red }
    throw 'O script contém erros de sintaxe. O executável não foi gerado.'
}

Write-Host '2/4  Verificando módulo PS2EXE…'
if (-not (Get-Module -ListAvailable -Name ps2exe)) {
    if (-not $InstalarModulo) {
        Write-Host '     O módulo ps2exe não está instalado. Execute novamente com -InstalarModulo (requer internet).' -ForegroundColor Yellow
        exit 1
    }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue)) {
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
    }
    Install-Module -Name ps2exe -Scope CurrentUser -Force
}
Import-Module ps2exe

$m = Select-String -LiteralPath $src -Pattern "\`$AppVersion\s*=\s*'([\d\.]+)'" | Select-Object -First 1
$ver = if ($m) { $m.Matches[0].Groups[1].Value + '.0' } else { '1.0.0.0' }

Write-Host "3/4  Compilando versão $ver…"
if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Force }
Invoke-ps2exe -inputFile $src -outputFile $out -noConsole -STA -x64 -requireAdmin -DPIAware `
    -title 'Pós-Formatação' -description 'Preparação de estações Windows 10/11' -product 'Pós-Formatação' -version $ver

Write-Host '4/4  Conferindo resultado…'
if (-not (Test-Path -LiteralPath $out)) { throw 'O executável não foi gerado.' }
$fi = Get-Item -LiteralPath $out
Write-Host ("     Gerado: {0} ({1:N0} KB)" -f $fi.FullName, ($fi.Length / 1KB)) -ForegroundColor Green
Write-Host '     Distribua o PosFormatacao.exe junto com o catalogo.json (e a pasta Instaladores).'
Write-Host '     Observação: executáveis gerados pelo PS2EXE podem ser sinalizados por alguns antivírus; se ocorrer, use o Iniciar.bat.'
