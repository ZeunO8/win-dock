# enable-admin-ssh.ps1 — run ONCE inside the VM, in an *elevated* PowerShell.
#
# Why: Windows UAC normally hands an SSH session a *filtered* (non-elevated)
# token even for administrator accounts, and there's no desktop to approve a
# UAC prompt over SSH. Setting LocalAccountTokenFilterPolicy=1 makes admin SSH
# logons receive the full (elevated) token, so `win -a` / `win -i -a` get a
# real Administrator shell.
#
# Trade-off: this makes ALL SSH sessions for admin accounts run elevated — fine
# for a dedicated dev VM. Reconnect SSH after running this for it to take effect.

$ErrorActionPreference = 'Stop'

# Must be run elevated (it writes to HKLM Policies).
if (-not (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Write-Error "Run this in an elevated PowerShell (Administrator). In the VM's GUI: right-click Start -> Terminal (Admin)."
  exit 1
}

New-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' `
  -Name LocalAccountTokenFilterPolicy -Value 1 -PropertyType DWord -Force | Out-Null

Write-Host "Admin-over-SSH enabled (LocalAccountTokenFilterPolicy=1)." -ForegroundColor Green
Write-Host "Reconnect SSH, then test from the Mac:  ./scripts/win -a 'whoami /groups | findstr Level'" -ForegroundColor Cyan
