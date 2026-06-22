# setup-ssh.ps1 — run ONCE inside the Windows VM, in an *Administrator* PowerShell.
# Enables OpenSSH Server, opens the firewall, sets PowerShell as the default SSH
# shell, and installs the Mac's public key so `win` can connect passwordless.
#
# How to run it inside the VM (pick one):
#   * Paste this whole script into an elevated PowerShell window, OR
#   * Save it as setup-ssh.ps1 and run:
#       powershell -ExecutionPolicy Bypass -File .\setup-ssh.ps1

$ErrorActionPreference = 'Stop'

# 1. Install the OpenSSH server. Prefer the Windows capability; if Windows
#    Update is unreachable (error 0x8024402c), fall back to Microsoft's GitHub
#    build, which doesn't touch Windows Update.
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
  try {
    Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 -ErrorAction Stop | Out-Null
  } catch {
    Write-Host "Capability install failed ($($_.Exception.Message)); using GitHub build..." -ForegroundColor Yellow
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'ARM64' } else { 'Win64' }
    $zip  = "$env:TEMP\OpenSSH.zip"
    Invoke-WebRequest -UseBasicParsing `
      -Uri "https://github.com/PowerShell/Win32-OpenSSH/releases/latest/download/OpenSSH-Win64-$arch.zip" `
      -OutFile $zip
    Expand-Archive $zip "$env:ProgramFiles\OpenSSH" -Force
    & (Get-ChildItem "$env:ProgramFiles\OpenSSH" -Recurse -Filter install-sshd.ps1).FullName
  }
}
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd

# 2. Allow inbound TCP 22 through the firewall (idempotent).
if (-not (Get-NetFirewallRule -Name 'sshd-tcp22' -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -Name 'sshd-tcp22' -DisplayName 'OpenSSH Server (TCP 22)' `
    -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 | Out-Null
}

# 3. Make PowerShell the default shell for SSH sessions (so `win -i` lands in PS).
New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell `
  -Value 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' `
  -PropertyType String -Force | Out-Null

# 4. Install the Mac's public key. Admin accounts use a special shared file
#    (administrators_authorized_keys) with locked-down ACLs.
$pubKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGGHmmpXBOYqGiBuSZ1fAt2hyj3unTIT8dhxQw5AuNwF win-dock@macmini'
$akFile = 'C:\ProgramData\ssh\administrators_authorized_keys'

if (-not (Test-Path $akFile) -or -not (Select-String -Path $akFile -SimpleMatch $pubKey -Quiet)) {
  Add-Content -Path $akFile -Value $pubKey -Encoding ascii
}
# Required ACLs: only Administrators + SYSTEM may access this file.
icacls $akFile /inheritance:r | Out-Null
icacls $akFile /grant 'Administrators:F' 'SYSTEM:F' | Out-Null

Restart-Service sshd
Write-Host "`nOpenSSH ready. From the Mac, test with:  ./scripts/win 'whoami'" -ForegroundColor Green
Write-Host "This machine's IP addresses:" -ForegroundColor Cyan
(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' }).IPAddress
