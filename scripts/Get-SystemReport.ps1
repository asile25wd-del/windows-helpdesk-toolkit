<#
.SYNOPSIS
    Собирает сведения о компьютере для заявки в техподдержку.

.DESCRIPTION
    Скрипт ничего не меняет в системе, только читает информацию:
    ОС, процессор, память, диски, сеть, доступ в интернет, последние ошибки в журнале.
    Отчёт сохраняется в текстовый файл на рабочем столе. Если найдены проблемы
    (мало места на диске, мало свободной памяти, нет интернета), они выводятся
    в разделе «Предупреждения».

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Get-SystemReport.ps1
#>

$warnings = @()
$report   = @()

function Add-Section($title) {
    $script:report += ""
    $script:report += "===== $title ====="
}

# ---------- Общие сведения ----------
$os       = Get-CimInstance Win32_OperatingSystem
$computer = Get-CimInstance Win32_ComputerSystem
$uptime   = (Get-Date) - $os.LastBootUpTime

Add-Section "Общие сведения"
$report += "Дата отчёта:        $(Get-Date -Format 'dd.MM.yyyy HH:mm')"
$report += "Имя компьютера:     $env:COMPUTERNAME"
$report += "Пользователь:       $env:USERNAME"
$report += "Операционная система: $($os.Caption) (сборка $($os.BuildNumber))"
$report += "Модель:             $($computer.Manufacturer) $($computer.Model)"
$report += "Время работы:       $($uptime.Days) дн. $($uptime.Hours) ч. $($uptime.Minutes) мин."

if ($uptime.Days -ge 7) {
    $warnings += "Компьютер не перезагружался $($uptime.Days) дн. Рекомендуется перезагрузка."
}

# ---------- Процессор и память ----------
$cpu        = Get-CimInstance Win32_Processor | Select-Object -First 1
$totalRamGb = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
$freeRamGb  = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
$freeRamPct = [math]::Round($os.FreePhysicalMemory / $os.TotalVisibleMemorySize * 100)

Add-Section "Процессор и память"
$report += "Процессор:          $($cpu.Name.Trim())"
$report += "Загрузка ЦП:        $($cpu.LoadPercentage) %"
$report += "Оперативная память: всего $totalRamGb ГБ, свободно $freeRamGb ГБ ($freeRamPct %)"

if ($freeRamPct -lt 15) {
    $warnings += "Свободно меньше 15 % оперативной памяти. Проверить процессы в диспетчере задач."
}

# ---------- Диски ----------
Add-Section "Диски"
$disks = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3"   # 3 = локальный диск
foreach ($disk in $disks) {
    $sizeGb  = [math]::Round($disk.Size / 1GB, 1)
    $freeGb  = [math]::Round($disk.FreeSpace / 1GB, 1)
    $freePct = [math]::Round($disk.FreeSpace / $disk.Size * 100)
    $report += "$($disk.DeviceID)  всего $sizeGb ГБ, свободно $freeGb ГБ ($freePct %)"

    if ($freePct -lt 10) {
        $warnings += "На диске $($disk.DeviceID) свободно меньше 10 %. Нужно освободить место."
    }
}

# ---------- Сеть ----------
Add-Section "Сеть"
$adapters = Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq "Up" }
foreach ($adapter in $adapters) {
    $report += "Адаптер:   $($adapter.InterfaceAlias)"
    $report += "  IP-адрес: $($adapter.IPv4Address.IPAddress -join ', ')"
    $report += "  Шлюз:     $($adapter.IPv4DefaultGateway.NextHop -join ', ')"
    $report += "  DNS:      $($adapter.DNSServer.ServerAddresses -join ', ')"
}
if (-not $adapters) {
    $warnings += "Нет ни одного подключённого сетевого адаптера. Проверить кабель или Wi-Fi."
}

# ---------- Проверка доступа ----------
Add-Section "Проверка доступа"
$pingIp  = Test-Connection -ComputerName "8.8.8.8" -Count 2 -Quiet
$pingDns = Test-Connection -ComputerName "ya.ru"   -Count 2 -Quiet

$report += "Пинг 8.8.8.8 (интернет по IP): $(if ($pingIp)  { 'OK' } else { 'НЕТ ОТВЕТА' })"
$report += "Пинг ya.ru (работа DNS):       $(if ($pingDns) { 'OK' } else { 'НЕТ ОТВЕТА' })"

if (-not $pingIp) {
    $warnings += "Нет доступа в интернет. См. статью knowledge-base/01-no-internet.md"
} elseif (-not $pingDns) {
    $warnings += "Интернет по IP есть, а по имени сайта нет: проблема с DNS. Попробовать Repair-Network.ps1"
}

# ---------- Ошибки в журнале ----------
Add-Section "Последние 10 ошибок в журнале System"
try {
    $events = Get-WinEvent -FilterHashtable @{ LogName = "System"; Level = 1, 2 } -MaxEvents 10 -ErrorAction Stop
    foreach ($e in $events) {
        $message = ($e.Message -split "`n")[0]
        $report += "$($e.TimeCreated.ToString('dd.MM HH:mm'))  [$($e.ProviderName)]  $message"
    }
} catch {
    $report += "Ошибок не найдено."
}

# ---------- Итог ----------
$header = @("ОТЧЁТ О СОСТОЯНИИ КОМПЬЮТЕРА", "")
if ($warnings.Count -gt 0) {
    $header += "===== Предупреждения ($($warnings.Count)) ====="
    $header += $warnings | ForEach-Object { "! $_" }
} else {
    $header += "Проблем не обнаружено."
}

$desktop = [Environment]::GetFolderPath("Desktop")
$path    = Join-Path $desktop "SystemReport_${env:COMPUTERNAME}_$(Get-Date -Format 'yyyyMMdd_HHmm').txt"
($header + $report) | Out-File -FilePath $path -Encoding utf8

($header + $report) | ForEach-Object { Write-Host $_ }
Write-Host ""
Write-Host "Отчёт сохранён: $path" -ForegroundColor Green
