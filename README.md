# win-dock

A local **Windows 11 ARM64 VM** on this Apple Silicon Mac Mini, driveable from
the Mac over SSH so you can send PowerShell commands and test projects in a real
Windows environment.

> **Why not `windows-docker-machine`?** That project boots an **x86-64** Windows
> Server VM (its `2019-box`/`2022-box` images are amd64) under VMware Fusion or
> VirtualBox. On Apple Silicon no hypervisor runs x86 Windows guests at usable
> speed, so that project can't work here. This setup gives you the same practical
> outcome — a scriptable Windows box — using a native **ARM64** Windows VM.

## Layout

```
win-dock/
├── win-dock.conf          # [GENERATED] VM name, host IP, user, key  ← edit after install
├── win-dock_ed25519(.pub) # [GENERATED] dedicated SSH keypair (Mac → VM)
├── scripts/
│   ├── gen-keypair        # run this right away to generate a unique keypair to connect to the Win VM
│   ├── win                # run PowerShell in the VM:  ./scripts/win 'Get-Date'
│   ├── win-vm             # VM power control via utmctl: start/stop/status/ip
│   └── setup-ssh.ps1      # run ONCE inside Windows to enable SSH + install key
└── README.md
```

## One-time setup

- Install **UTM** (`brew install --cask utm`) — includes the `utmctl` CLI.
- Generate a dedicated SSH keypair (`./scripts/gen-keypair`).

### 🙋 Your manual steps

**1. Download the Windows 11 ARM64 disk image.**
Microsoft provides an official ARM64 ISO:
- Go to <https://www.microsoft.com/software-download/windows11arm64>
- Select **Windows 11 (multi-edition ARM64 ISO)**, choose a language, and download.
  (Save it anywhere, e.g. `~/Downloads`.)

**2. Create the VM in UTM.**
- Open **UTM** → **Create a New Virtual Machine** → **Virtualize** (not Emulate)
  → **Windows**.
- Check **Import VHDX Image** *off*; under **Boot ISO Image**, browse to the
  Windows 11 ARM64 ISO from step 1.
- Recommended specs: **4+ CPU cores**, **8 GB RAM** (4 GB minimum), **64 GB** disk.
- Leave **Install drivers and SPICE tools** checked (gives clipboard sharing).
- On the **Summary** screen, set the **Name** to exactly **`win-dock`**
  (the scripts use this name), then **Save**.

**3. Install Windows (in the UTM window).**
- Start the VM and follow the Windows installer.
- ⚠️ If the VM boots into a **UEFI Interactive Shell** instead of the installer
  (the boot-from-CD prompt timed out), at the `Shell>` prompt type `FS0:` ⏎ then
  `\EFI\BOOT\BOOTAA64.EFI` ⏎, and press a key the instant *"Press any key to boot
  from CD…"* appears.
- ⚠️ Windows 11 setup demands a network/Microsoft account. To create a **local**
  admin account instead: when you reach the OOBE **region / "connect to a network"**
  screen (after Windows installs and reboots — *not* during the early file-copy
  phase), press **Shift+F10** and run `start ms-cxh:localonly` to open the
  local-account dialog. On 24H2+ `oobe\bypassnro` no longer exists; if `ms-cxh`
  also misbehaves, run
  `reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE /v BypassNRO /t REG_DWORD /d 1 /f`
  then `shutdown /r /t 0`, and pick *"I don't have internet"* after reboot.
  **Use the same username you'll put in `win-dock.conf`**, and make sure it's an
  **Administrator** (the first local account created in OOBE is).

**4. Enable SSH inside Windows.**
- In the VM, open **PowerShell as Administrator** (right-click Start → *Terminal
  (Admin)* or *Windows PowerShell (Admin)*).
- PowerShell blocks scripts by default; lift it for this session, then run the
  script (get it into the VM via UTM clipboard/shared folder):
  ```powershell
  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
  .\setup-ssh.ps1
  ```
- It prints the VM's **IP address(es)** at the end — note one on the
  `192.168.x.x` / `10.x` range.
- If `Add-WindowsCapability` fails with **0x8024402c**, that's a Windows Update
  reachability error. First check the VM actually has internet
  (`Test-NetConnection 8.8.8.8 -Port 443`); if there's no network at all, install
  the **VirtIO/SPICE guest tools** (run `spice-guest-tools-*.exe` from the
  mounted tools CD) and reboot. The script auto-falls back to Microsoft's GitHub
  OpenSSH build if the capability install keeps failing.

**5. Point the Mac at the VM.**
- Edit `win-dock.conf`: set `WIN_HOST` to the IP from step 4, and `WIN_USER`
  to your Windows username if it isn't `steven`.
- Alternatively, get the IP automatically: `./scripts/win-vm ip`

## Daily use

```bash
cd ~/Projects/win-dock

./scripts/win-vm start                 # boot the VM (can run headless)
./scripts/win 'whoami; $PSVersionTable' # send a PowerShell command
./scripts/win -f ./scripts/setup-ssh.ps1   # run a local .ps1 file in the VM
echo 'Get-ChildItem C:\' | ./scripts/win - # pipe PowerShell via stdin
./scripts/win -i                        # interactive PowerShell shell
./scripts/win -i -a                     # interactive Administrator PowerShell shell
./scripts/win -i --dev                  # interactive Developer Tools PowerShell shell
./scripts/win -i --dev -a               # interactive Administrator Developer Tools PowerShell shell
./scripts/win-vm stop                   # shut it down
```

Quoting is handled for you — `win` ships commands as `-EncodedCommand`, so single
or double quotes in your PowerShell don't need escaping.

### Administrator sessions (`-a`)

Add `-a` (or `--admin`) to require an **elevated** session:

```bash
./scripts/win -i -a                 # interactive Administrator PowerShell
./scripts/win -a 'Stop-Service foo' # run one command elevated
```

Windows UAC normally hands an SSH session a *filtered, non-elevated* token even
for admin accounts, and there's no desktop to approve a UAC prompt over SSH. So
`-a` only works after you enable admin-over-SSH **once**, inside the VM:

1. In the VM open **PowerShell as Administrator** and run `enable-admin-ssh.ps1`
   (it sets `LocalAccountTokenFilterPolicy=1`):
   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\enable-admin-ssh.ps1
   ```
2. **Reconnect** (new SSH session) — it'll now be elevated.

After that, `-a` confirms the session really is elevated and aborts loudly
(exit 3) if it isn't, so you never silently run unprivileged. Note this makes
*all* admin SSH sessions elevated, which is the norm for a dedicated dev VM.

## Testing other projects in Windows

To test a Mac-side project under Windows, copy it into the VM and run it:

```bash
# copy a folder into the VM (uses the same key)
scp -i win-dock_ed25519 -r ~/Projects/myproj steven@$WIN_HOST:C:/Users/steven/myproj
./scripts/win 'cd C:\Users\steven\myproj; .\build.ps1'
```

(Set `WIN_HOST` in your shell first, or read it from `win-dock.conf`.)

## Troubleshooting

- **`win` hangs / connection refused** → VM not booted (`win-vm start`), wrong
  `WIN_HOST`, or SSH not enabled (re-run `setup-ssh.ps1` in the VM).
- **`win-vm ip` prints nothing** → guest agent not reporting yet; read the IP
  from inside Windows with `ipconfig` and set it manually in `win-dock.conf`.
- **Permission denied (publickey)** → the user in `win-dock.conf` must match the
  Windows account, and that account must be an Administrator for the
  `administrators_authorized_keys` path used by `setup-ssh.ps1`.
- **Clipboard paste not working in UTM** → ensure SPICE tools installed in the
  guest, or use a UTM **Shared Directory** to move `setup-ssh.ps1` into the VM.
- **`utmctl` / `win-vm` fails with `OSStatus error -1743`** → macOS hasn't granted
  your terminal permission to control UTM. Run `tccutil reset AppleEvents` then
  `utmctl list` and click **OK** on the prompt, or enable it under System Settings
  → Privacy & Security → Automation → (your terminal) → UTM. UTM must be running.
- **`win-vm ip` prints nothing even when connected** → UTM can only report the
  guest IP once the SPICE/QEMU guest tools are installed in Windows; otherwise read
  it with `ipconfig` inside the VM.
