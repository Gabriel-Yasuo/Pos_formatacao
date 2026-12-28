@echo off
setlocal
set "GEAGRO_COLLECTOR_FILE=%~f0"
title Coletor Geagro 1.5.4
echo Coletando informacoes deste computador...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$text=[IO.File]::ReadAllText($env:GEAGRO_COLLECTOR_FILE); $marker='###GEAGRO_SCRIPT###'; & ([scriptblock]::Create($text.Substring($text.LastIndexOf($marker)+$marker.Length)))"
echo.
pause
exit /b
###GEAGRO_SCRIPT###
$ErrorActionPreference = 'Stop'

function Get-CimSafe([string]$ClassName) {
  try { return @(Get-CimInstance $ClassName -ErrorAction Stop) } catch { return @() }
}

function Find-GeagroCentral {
  $udp = New-Object System.Net.Sockets.UdpClient
  try {
    $udp.EnableBroadcast = $true
    $udp.Client.ReceiveTimeout = 1000
    $message = [Text.Encoding]::UTF8.GetBytes('GEAGRO_DISCOVER_V1')
    $targets = @('255.255.255.255')
    foreach ($adapter in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
      if ($adapter.OperationalStatus -ne 'Up' -or $adapter.NetworkInterfaceType -eq 'Loopback') { continue }
      foreach ($unicast in $adapter.GetIPProperties().UnicastAddresses) {
        if ($unicast.Address.AddressFamily -ne 'InterNetwork' -or -not $unicast.IPv4Mask) { continue }
        $addressBytes = $unicast.Address.GetAddressBytes()
        $maskBytes = $unicast.IPv4Mask.GetAddressBytes()
        $broadcast = for ($i = 0; $i -lt 4; $i++) { $addressBytes[$i] -bor (255 -bxor $maskBytes[$i]) }
        $targets += ($broadcast -join '.')
      }
    }
    if ($env:GEAGRO_DISCOVERY_ADDRESS) { $targets = @($env:GEAGRO_DISCOVERY_ADDRESS) }
    for ($attempt = 0; $attempt -lt 3; $attempt++) {
      foreach ($target in ($targets | Select-Object -Unique)) {
        try { [void]$udp.Send($message, $message.Length, $target, 41234) } catch { }
      }
      $deadline = [DateTime]::UtcNow.AddSeconds(2)
      while ([DateTime]::UtcNow -lt $deadline) {
        try {
          $remote = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
          $responseBytes = $udp.Receive([ref]$remote)
          $response = [Text.Encoding]::UTF8.GetString($responseBytes) | ConvertFrom-Json
          if ($response.service -eq 'inventario-geagro' -and [int]$response.port -eq 41235) {
            return [pscustomobject]@{ Address = $remote.Address.ToString(); Port = 41235 }
          }
        } catch { }
      }
    }
    return $null
  } catch {
    return $null
  } finally {
    $udp.Close()
  }
}

function Get-GeagroCentralByIp([string]$Address) {
  $parsed = $null
  if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$parsed) -or $parsed.AddressFamily -ne 'InterNetwork') {
    throw 'Informe somente o IPv4 mostrado na central, por exemplo 172.16.0.62.'
  }
  $addressText = $parsed.ToString()
  if ($addressText -notmatch '^(127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)') { throw 'Utilize o IP da rede interna.' }
  $status = Invoke-RestMethod -Uri "http://${addressText}:41235/api/status" -TimeoutSec 5
  if ($status.service -ne 'inventario-geagro') { throw 'O IP informado nao e uma central Geagro.' }
  return [pscustomobject]@{ Address = $addressText; Port = 41235 }
}

try {
  $cs = @(Get-CimSafe 'Win32_ComputerSystem') | Select-Object -First 1
  $bios = @(Get-CimSafe 'Win32_BIOS') | Select-Object -First 1
  $windows = @(Get-CimSafe 'Win32_OperatingSystem') | Select-Object -First 1
  $cpu = @(Get-CimSafe 'Win32_Processor') | Select-Object -First 1
  $disks = @(Get-CimSafe 'Win32_DiskDrive' | Where-Object { [double]$_.Size -gt 0 })
  $videos = @(Get-CimSafe 'Win32_VideoController' | ForEach-Object { $_.Name } | Where-Object { $_ })

  try { $biosRegistry = Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\BIOS' -ErrorAction Stop } catch { $biosRegistry = $null }
  try { $cpuRegistry = Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' -ErrorAction Stop } catch { $cpuRegistry = $null }
  try { $osRegistry = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop } catch { $osRegistry = $null }

  $computerName = if ($cs.Name) { [string]$cs.Name } else { [string]$env:COMPUTERNAME }
  $manufacturer = if ($cs.Manufacturer) { [string]$cs.Manufacturer } else { [string]$biosRegistry.SystemManufacturer }
  $model = if ($cs.Model) { [string]$cs.Model } elseif ($biosRegistry.SystemProductName) { [string]$biosRegistry.SystemProductName } else { [string]$biosRegistry.SystemFamily }
  $serial = if ($bios.SerialNumber) { [string]$bios.SerialNumber } elseif ($biosRegistry.SystemSerialNumber) { [string]$biosRegistry.SystemSerialNumber } else { '' }
  $processor = if ($cpu.Name) { [string]$cpu.Name } else { [string]$cpuRegistry.ProcessorNameString }

  $memoryBytes = if ($cs.TotalPhysicalMemory) { [double]$cs.TotalPhysicalMemory } else {
    try {
      Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction Stop
      [double](New-Object Microsoft.VisualBasic.Devices.ComputerInfo).TotalPhysicalMemory
    } catch { 0 }
  }

  $storageTypes = @()
  $storageBytes = 0
  if ($disks.Count -gt 0) {
    $storageBytes = ($disks | Measure-Object -Property Size -Sum).Sum
    foreach ($disk in $disks) {
      $description = "$($disk.MediaType) $($disk.Model)"
      $kind = if ($description -match 'SSD|NVMe|Solid State') { 'SSD' } else { 'HD' }
      if ($storageTypes -notcontains $kind) { $storageTypes += $kind }
    }
  } else {
    $fixedDrives = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady })
    $storageBytes = ($fixedDrives | Measure-Object -Property TotalSize -Sum).Sum
  }

  $osName = if ($windows.Caption) { [string]$windows.Caption } elseif ($osRegistry.ProductName) {
    $version = if ($osRegistry.DisplayVersion) { " $($osRegistry.DisplayVersion)" } else { '' }
    "$($osRegistry.ProductName)$version"
  } else { [Environment]::OSVersion.VersionString }

  $ipv4 = ''
  $mac = ''
  try {
    $interfaces = [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
      Where-Object { $_.OperationalStatus -eq 'Up' -and $_.NetworkInterfaceType -ne 'Loopback' }
    foreach ($adapter in $interfaces) {
      $properties = $adapter.GetIPProperties()
      $candidate = @($properties.UnicastAddresses | Where-Object {
        $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and
        -not $_.Address.ToString().StartsWith('127.')
      }) | Select-Object -First 1
      if ($candidate) {
        $ipv4 = $candidate.Address.ToString()
        $rawMac = $adapter.GetPhysicalAddress().ToString()
        if ($rawMac.Length -eq 12) { $mac = (($rawMac -split '(.{2})' | Where-Object { $_ }) -join ':') }
        break
      }
    }
  } catch { }

  $pcType = if ($cs.PCSystemType) { [int]$cs.PCSystemType } else { 0 }
  $type = if ($pcType -in @(2, 8, 9, 10) -or $model -match 'Notebook|Laptop|Latitude|ThinkPad|Inspiron') { 'Notebook' } else { 'Computador' }
  $equipment = [ordered]@{
    tipo = $type
    nome_rede = $computerName
    marca = $manufacturer
    modelo = $model
    numero_serie = $serial
    processador = $processor
    memoria_ram = if ($memoryBytes) { "$([math]::Round($memoryBytes / 1GB)) GB" } else { '' }
    armazenamento_tipo = ($storageTypes -join ' + ')
    armazenamento_capacidade = if ($storageBytes) { "$([math]::Round([double]$storageBytes / 1000000000)) GB" } else { '' }
    sistema_operacional = $osName
    placa_video = ($videos -join ' / ')
    mac_address = $mac
    ip = $ipv4
  }

  $identifier = if ($serial) { "SERIAL:$serial" } elseif ($mac) { "MAC:$mac" } else { "NOME:$computerName" }
  $report = [ordered]@{
    formato = 'inventario-geagro/1'
    identificador = $identifier
    gerado_em = (Get-Date).ToString('o')
    equipamento = $equipment
  }

  $json = $report | ConvertTo-Json -Depth 5
  $desktop = if ($env:GEAGRO_OUTPUT_DIR) { $env:GEAGRO_OUTPUT_DIR } else { [Environment]::GetFolderPath('Desktop') }
  if (-not (Test-Path -LiteralPath $desktop)) { New-Item -ItemType Directory -Path $desktop -Force | Out-Null }
  $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $safeName = $computerName -replace '[^A-Za-z0-9_-]', '_'
  $output = Join-Path $desktop "Inventario-Geagro-$safeName-$timestamp.json"
  $json | Set-Content -LiteralPath $output -Encoding UTF8

  Write-Host "Relatorio local salvo em: $output"
  Write-Host 'Procurando a central na rede...'
  $central = $null
  if ($env:GEAGRO_CENTRAL_IP) {
    try { $central = Get-GeagroCentralByIp $env:GEAGRO_CENTRAL_IP } catch { Write-Host $_.Exception.Message -ForegroundColor Yellow }
  }
  if (-not $central) { $central = Find-GeagroCentral }
  if ($central) {
    try {
      $uri = "http://$($central.Address):$($central.Port)/api/relatorios"
      $response = Invoke-RestMethod -Method Post -Uri $uri -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec 15
      if ($response.ok) { Write-Host 'RELATORIO ENVIADO COM SUCESSO PELA REDE!' -ForegroundColor Green; exit 0 }
    } catch { Write-Host "Envio nao concluido: $($_.Exception.Message)" -ForegroundColor Yellow }
  }
  if (-not $env:GEAGRO_NONINTERACTIVE) {
    Write-Host 'Se a descoberta estiver bloqueada, informe o IP mostrado em Recebimento ativo.' -ForegroundColor Yellow
    $centralIp = Read-Host 'IP da central (Enter para apenas salvar o arquivo)'
    if ($centralIp.Trim()) {
      try {
        $central = Get-GeagroCentralByIp $centralIp.Trim()
        $uri = "http://$($central.Address):$($central.Port)/api/relatorios"
        $response = Invoke-RestMethod -Method Post -Uri $uri -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec 15
        if ($response.ok) { Write-Host 'RELATORIO ENVIADO COM SUCESSO PELA REDE!' -ForegroundColor Green; exit 0 }
      } catch { Write-Host "Nao foi possivel conectar: $($_.Exception.Message). Verifique o recebimento e o firewall da central." -ForegroundColor Yellow }
    }
  }
  Write-Host 'RELATORIO DISPONIVEL PARA IMPORTACAO MANUAL.' -ForegroundColor Yellow
  Write-Host "Arquivo salvo em: $output"
  if (-not $env:GEAGRO_NO_EXPLORER) {
    Start-Process explorer.exe -ArgumentList "/select,`"$output`""
  }
  exit 0
} catch {
  Write-Host ''
  Write-Host "Erro: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}
