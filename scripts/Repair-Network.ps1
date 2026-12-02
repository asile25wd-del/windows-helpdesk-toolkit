<#
.SYNOPSIS
    Типовые шаги восстановления сети в Windows.

.DESCRIPTION
    1. Очистка кэша DNS
    2. Обновление IP-адреса (release / renew)
    3. Сброс каталога Winsock (вступает в силу после перезагрузки)
    Требует запуска от имени администратора.

.EXAMPLE
    Правый клик по PowerShell → «Запуск от имени администратора», затем:
    powershell -ExecutionPolicy Bypass -File .\Repair-Network.ps1
#>

# Проверка прав администратора
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host "Запустите PowerShell от имени администратора." -ForegroundColor Red
    exit 1
}

Write-Host "Скрипт выполнит сброс сетевых настроек. Подключение пропадёт на несколько секунд."
$answer = Read-Host "Продолжить? (y/n)"
if ($answer -ne "y") {
    Write-Host "Отменено."
    exit 0
}

Write-Host "[1/3] Очистка кэша DNS..." -ForegroundColor Cyan
ipconfig /flushdns

Write-Host "[2/3] Обновление IP-адреса..." -ForegroundColor Cyan
ipconfig /release | Out-Null
ipconfig /renew   | Out-Null

Write-Host "[3/3] Сброс Winsock..." -ForegroundColor Cyan
netsh winsock reset

Write-Host ""
Write-Host "Готово. Перезагрузите компьютер, чтобы сброс Winsock вступил в силу." -ForegroundColor Green
