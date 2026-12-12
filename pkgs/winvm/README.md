# winvm — clean, reproducible Windows test VMs

winvm builds a Windows VM once, fully unattended, then starts, tests and
resets it from the Linux command line in seconds. Plain QEMU/KVM: no libvirt,
no root. Every file winvm makes stays in one directory, `WINVM_HOME`.

What you get:

- **Windows 10, 11, 11 LTSC, Server 2025**, installed unattended with all
  updates, online or fully **offline** (air-gapped).
- **Reset in a second**: the installed Windows is a read-only base image;
  every VM is a thin copy-on-write layer on top. Snapshots with RAM,
  throwaway sessions.
- **Run your app from the host**: `winvm run ./app.exe` copies it in, runs it
  and reports exit code, output and a WinDbg crash analysis.
- **Real-PC firmware**: UEFI, Secure Boot (Microsoft keys) and TPM 2.0, for
  BitLocker, VBS, Windows Hello.
- **Clean Windows**: no ads, suggested apps, Bing/Cortana, OneDrive or News;
  minimal telemetry, also for user accounts created later.
- **Test, debug and capture**: 30+ test tools preinstalled, remote debugging
  (Visual Studio, WinDbg, kernel, gdb), UI automation (WinAppDriver),
  screenshots, `.pcapng`, mitmproxy, Process Monitor traces.
- **Several VMs** of one or more Windows versions, each with its own ports.
  With one VM there is nothing extra to do.

Help: `winvm help`, `winvm <command> --help`. Login in the VM: `dev` / `dev`.

## Contents

[Requirements](#requirements) · [Quick start](#quick-start) · [Everyday
use](#everyday-use) · [Troubleshooting](#troubleshooting) · [How it
works](#how-it-works) · [Commands](#commands) · [Windows
versions](#windows-versions) · [Several VMs](#several-vms) · [Custom
VMs](#custom-vms) · [Running apps](#running-and-testing-apps) · [Managing the
VM](#managing-what-runs-in-the-vm) · [Online /
offline](#online-offline-isolated) · [Capturing](#capturing) ·
[Debugging](#remote-debugging) · [IDE debugging guide](docs/ide-debugging.md) ·
[UI testing](#remote-ui-testing) · [Test tools](#test-tools) ·
[Hardware](#hardware) · [Configuration](#configuration) · [Where the data
lives](#installed-use-and-where-the-data-lives) · [Reference](#reference)

## Requirements

|          |                                                                                                                                                                                |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Host     | x86-64 Linux with KVM (`/dev/kvm` writable by your user)                                                                                                                       |
| Software | The `winvm` package of nix-config (`pkgs/winvm`): on PATH on the workstations, with QEMU, swtpm, OVMF, FreeRDP, ... ([Installed use](#installed-use-and-where-the-data-lives)) |
| Disk     | ~25 GB free per Windows version (base image ~20 GB) plus a few GB per VM                                                                                                       |
| RAM      | 8 GB for the VM by default (`VM_RAM`) on top of what the host needs                                                                                                            |

## Quick start

1. See what exists and what to do next:
   ```sh
   winvm status
   ```
   The last line, `next`, names the command to run.
2. Build Windows 10 (install, provisioning, all updates; typically 1-2 h):
   ```sh
   winvm build
   ```
   It downloads the Windows ISO if it can. If Microsoft refuses, it stops
   with `Windows ISO for 'win10' not found at ...` and the download page:
   save the ISO under the path shown and run `winvm build` again
   ([details](#windows-versions)). Progress lines appear as it goes; it
   worked when it ends with
   `==> done. 'winvm start' boots it, 'winvm reset' returns to this state`.
3. Boot it and wait until Windows answers (ends with `==> VM is up`):
   ```sh
   winvm start --headless --wait
   ```
4. Use it:
   ```sh
   winvm ssh     # PowerShell in the VM
   winvm rdp     # desktop with clipboard; $WINVM_HOME/share is \\tsclient\share
   ```
5. Go back to the freshly built state:
   ```sh
   winvm reset   # ==> 'default' reset to the clean win10 base image (snapshots discarded)
   ```

## Everyday use

Start, test, reset, again:

```sh
winvm start --wait                 # window on the host (--headless: none)
winvm run ./myapp.exe --flag       # run your build, get exit code + crash analysis
winvm screenshot                   # captures/....png
winvm stop                         # clean shutdown
winvm reset                        # clean again
```

## Troubleshooting

Start with `winvm status`: it lists problems and the next command. Errors
start with `winvm:`.

| You see                                                                                                        | Probable cause                                                         | What to do                                                                                                                               |
| -------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `Windows ISO for 'win10' not found at ...`, then `Download it (English) from https://...`                      | Microsoft's bot protection refused the download (depends on IP or VPN) | download it from the page shown, save it under the path shown (or set `WIN_ISO` in `images/IMG.local.env`), run `build` again            |
| `/dev/kvm not accessible`                                                                                      | virtualization off in the firmware, or your user may not use KVM       | turn on virtualization in the BIOS/UEFI; add your user to the `kvm` group                                                                |
| `missing tools: qemu-system-x86_64 ...` (in `status`: `qemu-system-x86_64 not found (use the winvm package)`)  | the script was run directly, not the package                           | run the packaged winvm (`nix run .#winvm` in nix-config)                                                                                 |
| `could not download the VirtIO driver ISO (no internet on the host?)`                                          | no network on the host                                                 | connect, run `build` again                                                                                                               |
| `the win10 image exists; 'build --force' rebuilds it and deletes its VMs (...)`                                | the image is built already                                             | `winvm build --force` only if you want a rebuild                                                                                         |
| `build runs on the host, not in a jail (...)`                                                                  | `build` in a repository jail                                           | run `winvm build` on the host; the jail sees its base images read-only                                                                   |
| `offline build needs cache/openssh.msi for SSH access; run 'winvm fetch' once with internet`                   | `build --offline` before any `fetch`                                   | `winvm fetch` with internet, then the offline build                                                                                      |
| `VM stopped before Windows was installed (disk is nearly empty). ...`                                          | `WIN_UI_LANGUAGE` / `WIN_EDITION` don't match the ISO                  | fix them; run `build` with the GUI to see Setup's errors                                                                                 |
| `provisioning reported failures (see above)` or `provisioning did not finish (VM stopped early?)`              | a provisioning step failed; the failed step is printed above           | install log: `state/images/IMG/install-serial.log`; in the guest: `C:\winvm\provision.log`. Then `winvm build --image IMG` (starts over) |
| `status`: `not answering SSH yet (booting, updating or hung: winvm screenshot)`                                | still booting or installing updates                                    | `winvm wait`; hung? `winvm screenshot`                                                                                                   |
| `SSH not reachable after 300s`                                                                                 | Windows is slow, or hangs                                              | `winvm screenshot`, `winvm rdp`; `winvm wait 600`                                                                                        |
| `the win11 image isn't built yet; run 'winvm build --image win11'`                                             | no base image for this VM's image                                      | run the printed command                                                                                                                  |
| `'default' is not running (winvm start)`                                                                       | the command needs a running VM                                         | `winvm start --wait`; for `rdp` the message also names the VMs that do run                                                               |
| `warning: the win11-ltsc evaluation expires in N days ...` or `... EXPIRED ...: Windows shuts down every hour` | evaluation editions run 90 or 180 days                                 | `winvm build --force --image IMG` (deletes that image's VMs)                                                                             |
| `status`: `only NG free on the disk holding state/`                                                            | low disk space (a build needs ~25 GB)                                  | `winvm destroy NAME` for unused VMs; `winvm destroy --all` removes everything including base images                                      |
| `could not load snapshot 'X'`                                                                                  | sound or USB setup differs from when the RAM snapshot was saved        | the same `AUDIO` and `USB_DEVICES` as then                                                                                               |
| `no permission to pass /dev/bus/usb/... through to the VM. On NixOS add`                                       | no udev rule for the device                                            | add the printed rule to the NixOS config, switch, replug the device                                                                      |
| `other VMs are built on the win10 image (test2); destroy them first: ...`                                      | `commit` while other VMs use the image                                 | destroy them, or use `seal` for this VM only                                                                                             |
| `... is read-only here (in a jail: the host's base images, shared read-only); ...`                             | `commit` or `destroy --all` in a repository jail                       | do it on the host; in the jail `destroy NAME...`                                                                                         |
| `... is not a btrfs subvolume: VM images would be in the snapshots of its parent; ...`                         | `WINVM_HOME` was made with `mkdir`                                     | move it away, let winvm create it (`winvm recipes new NAME` or `build`), move your files back in                                         |
| `Secure Boot blocks kernel debugging (bcdedit /debug). Build with SECURE_BOOT=0 or FIRMWARE=bios`              | the image was built with Secure Boot                                   | `SECURE_BOOT=0` (or `FIRMWARE=bios`) in `config.local.env`, then `winvm build --force`                                                   |
| Wrong keyboard layout in the VM                                                                                | `WIN_INPUT_LOCALE` is `en-US`                                          | `WIN_INPUT_LOCALE` in `config.local.env` + `build --force`, or a recipe like `german-formats`                                            |

---

## How it works

```
  iso/win10.iso ──── winvm build ────▶  base image "win10"      state/images/win10/
                    (unattended,        read-only, one per
                     drivers, tools,    Windows version
                     updates)                 │
                                              │ copy-on-write: a VM stores only
                         ┌────────────────────┼──────────────── what it changed
                         ▼                    ▼                    ▼
                    VM "default"          VM "test2"           VM "de"         state/vms/NAME/
                    overlay disk          overlay disk         sealed state (recipe)
                    NVRAM, TPM, ports     NVRAM, TPM, ports      └ overlay disk
```

- **Image**: a Windows version (`win10`, `win11`, ...) installed by
  `winvm build`. It is never modified while VMs use it.
- **VM**: a disk layer on top of an image, plus its own UEFI NVRAM, TPM,
  hardware identity, snapshots and host ports. Without `-n NAME`, every
  command uses the VM `default`.
- **Reset point**: what `winvm reset` returns to. Normally the image. A
  [custom VM](#custom-vms) has its own (`seal`).

### Undo, from coarse to fine

```
  base image ──▶ [sealed state] ──▶ snapshot A ──▶ snapshot B ──▶ now
       ▲               ▲                 ▲
  reset --image      reset         snapshot load A          start --temp: nothing written
```

| you want to...                            | command                                       | keeps                                  |
| ----------------------------------------- | --------------------------------------------- | -------------------------------------- |
| throw away everything since the build     | `winvm reset`                                 | image (or sealed state)                |
| go back to a named checkpoint             | `winvm snapshot save X` ... `snapshot load X` | disk, plus RAM + TPM if it was running |
| test without writing anything             | `winvm start --temp` or `winvm run --temp`    | nothing of the session                 |
| keep the current state for this VM        | `winvm seal`                                  | becomes this VM's reset point          |
| keep the current state for all future VMs | `winvm commit`                                | becomes the new base image             |

NVRAM and TPM go with the disk: `reset` restores them, `commit` and `seal`
save them. Snapshots are gone after `reset`, `seal` and `commit`.

---

## Commands

Commands take `-n NAME` to act on another VM: `winvm -n test2 start` (except
`build`, which takes `--image`). Each has `--help`.

| Set up                                                                                       |                                                                          |
| -------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| `fetch [--image IMG] [--refresh]`                                                            | download ISOs and tools into `iso/` and `cache/` (`build` does this too) |
| `build [--image IMG] [--force] [--headless] [--offline\|--online] [--updates\|--no-updates]` | install Windows → base image                                             |
| `images`                                                                                     | Windows versions, built or not, days left for evaluation editions        |
| `completion`                                                                                 | bash completion script (`source <(winvm completion)`)                    |
| `home`                                                                                       | print `WINVM_HOME`                                                       |

| Run                                                                                              |                                                                                   |
| ------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------- |
| `start [--headless\|--gui] [--wait] [--temp] [--online\|--offline] [--image IMG] [--kd] [--gdb]` | boot; the first start creates the VM                                              |
| `stop [--force]`                                                                                 | shut down (ACPI, forced after 3 min) / pull the plug                              |
| `status [--json]`                                                                                | what exists, config, state, guest ready?, ports, next step (`--json` for scripts) |
| `list`                                                                                           | all VMs: state, ports, size, reset point                                          |
| `wait [SEC]`                                                                                     | block until SSH answers (default 300 s)                                           |

| Undo                                       |                                                         |
| ------------------------------------------ | ------------------------------------------------------- |
| `reset [--image]`                          | back to the reset point (`--image`: to the plain image) |
| `snapshot save\|load\|delete\|list [NAME]` | named checkpoints (with RAM while running)              |
| `seal [--yes]`                             | current state becomes this VM's reset point             |
| `commit [--yes]`                           | current state becomes the base image                    |
| `destroy [NAME...] [--all] [--yes]`        | delete VMs (`--all`: also base images)                  |

| Custom VMs                                        |                                                       |
| ------------------------------------------------- | ----------------------------------------------------- |
| `new NAME [--recipe R] [--image IMG] [--offline]` | create a VM, optionally set up by a recipe and sealed |
| `recipes [list \| new NAME]`                      | list recipes / start a new one from the template      |
| `apply RECIPE [--seal] [--offline]`               | run a recipe in an existing VM                        |

| Access                  |                                                           |
| ----------------------- | --------------------------------------------------------- |
| `ssh [COMMAND...]`      | PowerShell, or run one command                            |
| `scp SRC... DST`        | copy; `vm:PATH` is a guest path                           |
| `rdp [FREERDP_ARGS...]` | desktop, clipboard, `share/` as `\\tsclient\share`        |
| `ssh-config`            | entry for `~/.ssh/config` (VS Code Remote-SSH, plain ssh) |

| Inside the VM                                                                |                                                                         |
| ---------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| `info`                                                                       | version, license, uptime, memory, disk, signed-in user, pending restart |
| `ps [FILTER]` / `kill NAME\|PID [--tree]`                                    | processes / end one                                                     |
| `service [list\|show\|start\|stop\|restart\|enable\|manual\|disable] [NAME]` | services                                                                |
| `apps [FILTER] [--store]` / `apps uninstall NAME`                            | installed programs / silent uninstall                                   |
| `events [FILTER] [--since 2h] [--errors\|--all] [--log NAME]`                | event log (default: warnings and errors of the last hour)               |
| `ports`                                                                      | listening ports with process and service                                |
| `windows [TITLE] [--all] [--children]`                                       | visible windows and their controls                                      |
| `key KEYS...`                                                                | send keys, e.g. `ctrl-alt-delete`, also on the lock screen              |
| `reboot [--no-wait]`                                                         | restart Windows and wait                                                |

| Test, debug, capture                                                            |                                   |
| ------------------------------------------------------------------------------- | --------------------------------- |
| `run [--dir DIR] [--timeout S] [--no-wait] [--temp] [--limited] PROGRAM [ARGS]` | run a host program in the VM      |
| `crashes [list \| analyze [DUMP]]`                                              | crash dumps, analyzed with WinDbg |
| `debug [info\|vs\|windbg\|stop\|kernel on\|off]`                                | remote debugging                  |
| `uitest [info\|start\|stop]`                                                    | WinAppDriver for UI automation    |
| `screenshot [FILE.png]`                                                         | PNG of the screen                 |
| `netcap start\|stop`                                                            | network capture (`.pcapng`)       |
| `proxy start\|stop`                                                             | HTTP(S) through mitmproxy         |
| `trace start\|stop [--etw]`                                                     | Process Monitor trace             |
| `usb [list \| attach VID:PID \| detach VID:PID]`                                | USB passthrough                   |

| Develop ([guide](docs/ide-debugging.md))                                                           |                                                                                                                              |
| -------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `deploy FOLDER [--as APP] [--run\|--service] [--wait] [--exe NAME.exe] [--args "..."] [--install]` | copy a build to `C:\deploy\APP`, start it on the desktop or as service, optionally waiting for a debugger; `--install`: MSIX |
| `vscode setup SOLUTION [--project A,B] [--remove]`                                                 | VS Code configurations: build, copy, debug in the VM                                                                         |

---

## Windows versions

```sh
winvm images                        # what's available, built, days left
winvm build --image win11           # build another version
winvm -n win11 start                # its first VM; a VM named like an image uses that image
winvm -n w11b start --image win11   # any other name: say which image
```

| image             | edition                                  | ISO                                                                                                                    | expires            |
| ----------------- | ---------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- | ------------------ |
| `win10` (default) | Windows 10 22H2 Pro                      | consumer ISO: auto-download, or [by hand](https://www.microsoft.com/software-download/windows10ISO) → `iso/win10.iso`  | no (not activated) |
| `win11`           | Windows 11 Pro                           | consumer ISO: auto-download, or [by hand](https://www.microsoft.com/software-download/windows11) → `iso/win11-pro.iso` | no (not activated) |
| `win11-ltsc`      | Windows 11 Enterprise LTSC 2024          | Evaluation Center, auto-download                                                                                       | 90 days            |
| `server2025`      | Server 2025 Standard, Desktop Experience | Evaluation Center, auto-download                                                                                       | 180 days           |

- **Consumer ISOs** go through Microsoft's download API (like Rufus/Fido). Its
  bot protection often refuses, depending on IP or VPN. Then `build` prints
  the page to download from by hand. `winvm status` shows whether the ISO is
  present. The language is `WIN_ISO_LANGUAGE` (default `English`), as named on
  that page; for `English International` the Windows 11 page uses
  "English (United Kingdom)", which winvm picks itself.
- **Updates**: builds install all Windows updates (`--no-updates` or
  `BUILD_UPDATES=0` skips them; they add 30-60 min).
- **Expiry**: evaluation editions shut down every hour once expired.
  `images`/`status` show the days left, `start` warns 14 days ahead. A rebuild
  starts a new evaluation period: `winvm build --force --image win11-ltsc`.
  **This deletes the image's VMs.** Recipe VMs can be recreated with the
  commands the build prints.
- **Not activated**: generic keys install without activation. Fine for
  testing; some personalization settings stay locked. Home editions don't
  work (no RDP server). Your own key: `images/win11.local.env`.
- **Add a version**: copy a file in `images/`. Per-image overrides (your own
  key, ISO checksum `WIN_ISO_SHA256`) go in `images/NAME.local.env`.
- **Default version**: `IMAGE=win11` in `config.local.env`.

---

## Several VMs

```sh
winvm -n test2 start --headless   # created from the base image on first start
winvm list                        # NAME, IMAGE, STATE, SSH, RDP, OVERLAY, RESETS TO
winvm destroy test2               # the base image stays
```

Or set `WINVM_VM=test2` in your shell instead of passing `-n` every time. VM
names: lowercase letters, digits and `-`.

Each VM gets a slot number; its ports are the configured port + slot:

```
  host 127.0.0.1                         guest
  ─────────────────────────────          ──────────────────────
  VM default (slot 0)   :2222   ───────▶  :22    SSH
                        :33890  ───────▶  :3389  RDP
  VM test2   (slot 1)   :2223   ───────▶  :22
                        :33891  ───────▶  :3389
  ...                                    guest sees the host as 10.0.2.2
```

`winvm status` and `winvm list` show the actual ports.

- VMs of one image are clones with the same computer name, SID and TPM
  endorsement key. Fine for isolated tests, but they can't join the same
  domain.
- VMs reach each other through the host: from VM A, `10.0.2.2:<B's port>`
  (e.g. a debugger VM attaching to a target VM).
- `commit` only works while no other VM uses the same image.

---

## Custom VMs

For tests that need a specially prepared VM (German formats, non-admin user,
150 % scaling, slow offline PC, old app version for upgrade tests). `reset`
returns to the prepared state, not the plain image.

```sh
winvm recipes                          # german-formats, standard-user, hidpi, low-spec-offline, vs-deploy, uwp-build, vs2026-community
winvm new de --recipe german-formats   # create + set up + seal
winvm -n de start                      # ... test ...
winvm -n de reset                      # back to the German setup
winvm recipes new my-test              # write your own: $WINVM_HOME/recipes/my-test/
```

Tutorial and recipe format: **[docs/custom-vms.md](docs/custom-vms.md)**.

---

## Running and testing apps

Build on Linux, run in Windows, e.g. with `zig cc -target x86_64-windows-gnu`,
`cargo-xwin`, `pkgsCross.mingwW64` or `dotnet publish -r win-x64`.

```sh
winvm run ./app.exe --some-arg      # copy in, run on the desktop, wait
winvm run --dir build/ bin/app.exe  # copy the whole folder (DLLs, .pdb, data)
winvm run --temp ./installer.exe    # in a throwaway session (VM must be stopped)
winvm run --timeout 30 ./app.exe    # kill it and what it started after 30 s
winvm run vm:C:/path/app.exe        # a program already in the VM
```

```
  host                                   VM
  ./app.exe ───── copy ────────────────▶ C:\winvm\runs\ID\app.exe  runs on the desktop
  runs/VM-TIME/ ◀── exit code, stdout/stderr, crash dump, WinDbg analysis
```

```
exit code : -1073741819 (0xC0000005) — access violation
crash dump: crash.exe.4160.dmp
      SYMBOL_NAME:  crash!parse_config+d
      FAILURE_BUCKET_ID:  INVALID_POINTER_WRITE_c0000005_crash.exe!parse_config
      stack:
        crash!parse_config+0xd
        crash!main+0x3e
```

- Crash codes are decoded (access violation, missing DLL, stack overflow,
  ...). With a `.pdb` next to the program, the stack has function names.
- `winvm run` exits with the program's exit status, so it works in scripts
  and CI.
- It runs elevated (the desktop user's administrator token); `--limited`
  runs it like a normal terminal of the desktop user. `--no-wait` starts it
  and returns. Ctrl+C stops waiting; the program keeps running.
- `winvm crashes` lists and analyzes dumps of anything else that crashed
  (every crash in the VM is dumped to `C:\dumps`).
- Other ways to move files: `winvm scp ./f vm:C:/t/`, or `\\tsclient\share`
  in RDP.

---

## Managing what runs in the VM

Quick looks and changes without opening the desktop:

```sh
winvm info                        # version + build, license, uptime, memory, disk, user, pending restart
winvm ps myapp                    # processes: memory, CPU, user, window title
winvm kill myapp --tree           # end it and its children
winvm service show MyAppSvc       # binary, account, dependencies, recovery, recent crashes
winvm service restart MyAppSvc    # also start, stop, enable, manual, disable
winvm apps myapp                  # installed programs (--store: MSIX too)
winvm apps uninstall "MyApp"      # silent (MSI or the app's quiet uninstaller)
winvm events --since 2h myapp     # warnings/errors from System + Application
winvm ports                       # listening ports with process and service
winvm windows --children          # windows and controls: title, class, process, position
winvm key ctrl-alt-delete         # lock screen, secure desktop, hung UI
winvm reboot                      # restart Windows, wait until it's back
```

---

## Online, offline, isolated

| when     | online (default)              | offline                                                                                   |
| -------- | ----------------------------- | ----------------------------------------------------------------------------------------- |
| running  | `VM_INTERNET=1`: NAT internet | `VM_INTERNET=0` or `start --offline`: no network at all. SSH/RDP from the host still work |
| building | `BUILD_INTERNET=1`            | `build --offline`: like an air-gapped PC, run `winvm fetch` first                         |

An offline build differs as follows (also printed when the build starts):

- no Chocolatey packages (`provision/packages.txt`)
- OpenSSH from the Win32-OpenSSH MSI in `cache/` instead of Windows Update
- tools from `provision/tools.txt` only if they are already in `cache/`
- optional features only if their payload is on the ISO (`sources\sxs`,
  e.g. .NET 3.5)
- no updates: Windows, Defender signatures and root certificates stay at the
  ISO's level

---

## Capturing

Results go to `captures/`.

| command                                        | result                                                                                                                   |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `winvm screenshot`                             | PNG of the screen                                                                                                        |
| `winvm netcap start` ... `stop`                | all VM traffic as `.pcapng`. In Wireshark, `!(tcp.port == 22)` hides winvm's own SSH                                     |
| `winvm proxy start` ... `stop`                 | HTTP(S) through mitmproxy with a live web UI. The VM trusts its CA while active; `seal` and `commit` refuse until `stop` |
| `winvm trace start [--etw]` ... `stop [--etw]` | Process Monitor `.pml` + `.csv` (+ ETW `.etl`)                                                                           |

---

## Remote debugging

`winvm debug` prints the exact connection strings for the current VM.

| what                    | how                                                                                                                                                                   |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| VS Code, from this host | `winvm vscode setup SOLUTION` (needs the recipe `vs-deploy`): F5 builds for Windows, copies into the VM and debugs it there over SSH ([guide](docs/ide-debugging.md)) |
| VS Code, inside the VM  | `winvm ssh-config >> ~/.ssh/config`, then Remote-SSH to `winvm` (other VMs: `winvm-NAME`)                                                                             |
| Visual Studio 2026      | `winvm debug vs`, attach to `127.0.0.1:40260` (connection type _Remote (Windows - No Authentication)_)                                                                |
| WinDbg, user mode       | `winvm debug windbg`, process server `tcp:Port=50050,Server=127.0.0.1`                                                                                                |
| WinDbg, kernel          | `winvm debug kernel on`, `winvm start --kd`, `windbg -k com:ipport=50150,port=127.0.0.1,reconnect`. Needs `SECURE_BOOT=0` or `FIRMWARE=bios`                          |
| whole VM / firmware     | `winvm start --gdb`, `gdb -ex 'target remote 127.0.0.1:12340'`                                                                                                        |

Visual Studio and WinDbg are Windows programs. Run them in a second VM
(`winvm -n dbg start`, connect to `10.0.2.2:PORT`) or on a Windows PC through
`ssh -L PORT:127.0.0.1:PORT you@this-host`.

### VS Code from this host

F5 in VS Code builds on Linux, copies into the VM and debugs there: WPF,
WinForms, console apps, services; packaged WinUI 3 / MAUI apps by installing
and attaching. The VM needs the recipe `vs-deploy` once
(`winvm apply vs-deploy --seal`). **Guide, configurations, test status and
troubleshooting: [docs/ide-debugging.md](docs/ide-debugging.md).**

```sh
winvm vscode setup MySolution.sln     # VS Code: F5 builds, copies, starts in the VM, debugs (--remove: undo)
winvm deploy bin/Debug/net10.0/win-x64 --as MyApp --run --wait   # by hand: start, wait for a debugger
```

---

## Remote UI testing

```
  host: Python/C#/Java test  ──WebDriver──▶  127.0.0.1:47230  ──▶  WinAppDriver in the VM ──▶ your app
```

```sh
winvm uitest start                 # starts WinAppDriver on the VM's desktop, prints examples
pip install Appium-Python-Client
python examples/uitest.py          # opens Notepad, types, reads back, takes a screenshot
```

- To find element names and AutomationIds, use Accessibility Insights or
  FlaUInspect in the VM, or `winvm ssh "Get-Window -Children"`.
- WinAppDriver 1.2 speaks the old JSON Wire Protocol. The `WinAppDriver`
  class in `examples/uitest.py` adapts current Appium/Selenium clients to it.
  Another VM's port: `python examples/uitest.py PORT`.

---

## Test tools

Installed in `C:\Tools`, on `PATH`, and in the Start menu and desktop folder
"Test Tools". The list is in `provision/tools.txt`. Tools you add there are
installed by the next `build --force`.

| area                                    | tools                                                                               |
| --------------------------------------- | ----------------------------------------------------------------------------------- |
| file types, URL protocols, default apps | FileTypesMan, URLProtocolView, OpenWithView                                         |
| shell extensions, context menus         | ShellExView, ShellMenuView                                                          |
| windows, UI Automation tree             | GUIPropView, WinLister, Accessibility Insights, FlaUInspect                         |
| scripted UI actions                     | AutoHotkey v2                                                                       |
| processes, handles, DLLs                | Process Explorer, System Informer, Handle, ListDLLs, Dependencies                   |
| services and drivers                    | ServiWin, PsService, Autoruns                                                       |
| file / registry / network activity      | Process Monitor, ProcessActivityView, TCPView, RegScanner                           |
| what an installer changed               | FolderChangesView, RegistryChangesView, InstalledAppView, Autoruns                  |
| robustness                              | TestLimit (exhaust memory/handles), clumsy (packet loss, latency)                   |
| binaries, API calls                     | PE-bear, Detect It Easy, API Monitor, Sigcheck                                      |
| permissions, kernel objects             | AccessChk, WinObj                                                                   |
| crashes, logs, timeline                 | BlueScreenView, FullEventLogView, LastActivityView                                  |
| debugging                               | x64dbg, WinDbg (cdb, kd, dbgsrv), VS 2026 remote debugger, DebugView, VMMap, RAMMap |
| .NET                                    | dnSpyEx                                                                             |
| UI automation                           | WinAppDriver                                                                        |
| finding files                           | Everything                                                                          |

The PowerShell module `WinvmTest` is loaded in every session, including SSH:

```powershell
Get-FileHandler .pdf, .html                    # effective handler, incl. the user's choice
Get-UrlHandler mailto; Get-UrlHandler -All
Invoke-Handler https://example.com             # open like a click, report what started
Invoke-Handler C:\t\a.pdf -Expect msedge.exe   # fail if that app didn't start
Get-Window -Process notepad -Children          # HWND, class, style, position
Start-Interactive notepad.exe                  # start on the desktop, also from SSH
Invoke-Interactive { Get-Clipboard }           # run on the desktop, get the output
Get-Crash                                      # recent dumps + crash events
```

From the host: `winvm ssh "Invoke-Handler https://example.com"`.

---

## Hardware

|          |                                                                                                                                                                        |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sound    | Intel HD Audio → host PipeWire. `AUDIO=pipewire\|pa\|alsa\|none`                                                                                                       |
| USB      | `winvm usb list`, `winvm usb attach VID:PID`. `USB_DEVICES="VID:PID ..."` attaches at every start. If your user can't access the device, `attach` prints the udev rule |
| Graphics | standard VGA, no 3D acceleration. DirectX/OpenGL apps use Windows' software renderer (slow, but they run)                                                              |

RAM snapshots only load with the same sound/USB setup they were saved with.

---

## Configuration

Defaults: `config.env` (in the package). Your overrides:
`$WINVM_HOME/config.local.env`.

```sh
# $WINVM_HOME/config.local.env
IMAGE="win11"                         # default Windows version
VM_RAM="12G"; VM_CPUS=6
WIN_INPUT_LOCALE="de-DE"              # keyboard layout
WIN_TIMEZONE="W. Europe Standard Time"
DISPLAY_MODE="none"                   # always headless (gtk | sdl | none)
```

| what changes                                                               | takes effect                                           |
| -------------------------------------------------------------------------- | ------------------------------------------------------ |
| `VM_RAM`, `VM_CPUS`, `VM_INTERNET`, `AUDIO`, `USB_DEVICES`, `DISPLAY_MODE` | next `start`                                           |
| one VM only                                                                | `state/vms/NAME/vm.env` (same variables), next `start` |
| locale, user, edition, `FIRMWARE`, `SECURE_BOOT`, anything in `provision/` | `winvm build --force`                                  |
| quick one-off change to the image                                          | install it in the VM, then `winvm commit`              |

What the build installs (`provision/`):

| file              |                                                                                          |
| ----------------- | ---------------------------------------------------------------------------------------- |
| `tools.txt`       | test/debug tools, downloaded on the host                                                 |
| `packages.txt`    | Chocolatey packages (online builds only)                                                 |
| `remove-apps.txt` | preinstalled apps to remove (`DEBLOAT=1`). Store, winget, Photos, Calculator stay        |
| `features.txt`    | optional features (Sandbox, Hyper-V, WSL, .NET 3.5, ...). Hypervisor features run nested |
| `custom.ps1`      | your own steps; `$Online` tells you whether the build has network                        |

---

## Installed use and where the data lives

This directory is `pkgs/winvm` in nix-config (moved there from its own
repository with its history, ADR 0006). The package puts the whole tree,
read-only, into the Nix store (`share/winvm`), wraps `winvm` with its tools
and `WINVM_OVMF_DIR`, and installs tab completion for bash and zsh. The
workstations (desktop, laptop) have it on PATH (home-manager,
`home/flodet/_shared/desktop.nix`).

The code never changes at run time. Everything winvm writes or you configure
lives in `WINVM_HOME` (`winvm home` prints it):

| in `WINVM_HOME`                                             | what                                                                                |
| ----------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| `state/images/NAME/`, `state/vms/NAME/`, `state/id_ed25519` | base images, VMs (disk, NVRAM, TPM, `vm.env`), the SSH key                          |
| `iso/`, `cache/`                                            | installation media, downloaded tools                                                |
| `share/`, `runs/`, `captures/`                              | RDP share (`\\tsclient\share`), `winvm run` results, screenshots, pcaps, traces     |
| `config.local.env`, `images/NAME.local.env`                 | your settings                                                                       |
| `recipes/NAME/`                                             | your own recipes (`winvm recipes new NAME`); a shipped recipe of the same name wins |

- Where it is: `$WINVM_HOME` if set, else the first line of
  `${XDG_CONFIG_HOME:-~/.config}/winvm/home` (an absolute path), else
  `${XDG_DATA_HOME:-~/.local/share}/winvm`.
- Default: `${XDG_DATA_HOME:-~/.local/share}/winvm`. Both workstations use
  it. The first command that writes creates it, on btrfs as a subvolume of
  its own: the hourly `/home` snapshots (btrbk) do not contain nested
  subvolumes, so VM images stay out of them. It also gets `chattr +C` (no
  copy-on-write, the usual setting for VM disk images; it only takes on an
  empty directory).
- Let winvm create it (`winvm recipes new NAME` or the first `build`) before
  you put `config.local.env` there: a directory made with `mkdir` is a plain
  one inside the snapshots (winvm says so).
- Only commands that may write create `WINVM_HOME`; reads (`help`, `home`,
  `images`, `list`, `status`, `recipes list`, `ssh-config`, `completion`) and
  unknown commands do not.
- Removing a home: stop its VMs, then `rm -r` it (that removes the subvolume
  too, once empty; an empty subvolume also goes with `rmdir`).
- In a repository jail (`pkgs/jail`) `WINVM_HOME` is the jail's own; with
  the `.jail` line `winvm` it has your built base images and SSH key
  read-only, so `build`, `commit` and `destroy --all` stay on the host
  ([jail README](../jail/README.md#windows-vms)).
- Without a PipeWire socket (a jail, an ssh login) `start` leaves out the
  audio device (`no PipeWire socket (...): starting without audio`).

### Changing winvm

Edit it here in nix-config, then try it without switching:

```sh
nix run .#winvm -- status                       # the working tree's winvm, your WINVM_HOME
nix build .#checks.x86_64-linux.scripts         # shellcheck + the no-VM test (test.nix)
WINVM=$(nix build --no-link --print-out-paths .#winvm)/bin/winvm pkgs/winvm/tests/smoke.sh
```

Then switch to get it on PATH. Shipped settings (`config.env`,
`images/*.env`, `provision/`, the recipes) change the same way; your own go in
`WINVM_HOME`.

---

## Reference

**Directory layout** of the package (this directory, read-only in the
store); for `WINVM_HOME` see
[Installed use](#installed-use-and-where-the-data-lives).

```
config.env                     default settings
images/NAME.env                Windows versions
provision/                     what the build installs
recipes/                       custom VM recipes
completions/winvm.bash         tab completion
tests/smoke.sh                 smoke test of winvm itself
default.nix, test.nix          the Nix package and its no-VM test
```

**Security and identity**

- Login `dev` / `dev`. SSH key: `state/id_ed25519`.
- All forwarded ports listen on 127.0.0.1 only (the VS debugger runs without
  authentication).
- Every VM gets its own SMBIOS serial and UUID (`state/vms/NAME/smbios`).
  QEMU's default identity is registered with some organization's Windows
  Autopilot and would enroll the VM into their MDM. The build fails if an
  Autopilot profile is ever applied.

**Test-friendly Windows settings**: crash dumps of every process in
`C:\dumps`, developer mode, long paths, no fast startup, verbose boot/logon
messages, automatic Windows/Store updates off (`DISABLE_WINDOWS_UPDATE`),
Defender on but not uploading samples.

**Testing winvm itself**: `tests/smoke.sh [--image IMG] [--keep]` runs the
everyday commands on a throwaway VM `smoke-test` (4 GB RAM): status, start,
ssh/scp, `run` with exit code, output and a real crash, management commands,
live snapshots, stop/reset. It needs a built image, takes about 5 minutes and
exits non-zero if any check fails. Run it after changing `winvm`; it tests
the winvm in `$WINVM`, else the one on PATH (command in
[Changing winvm](#changing-winvm)).

**Tab completion**: installed with the package for bash and zsh
(`_winvm_zsh`, through zsh's `bashcompinit`). For a winvm from elsewhere, add
`source <(winvm completion)` to `~/.bashrc`. For zsh, run
`autoload -U +X bashcompinit && bashcompinit` first.
