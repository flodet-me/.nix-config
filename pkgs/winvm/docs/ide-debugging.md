# Debugging your apps in a winvm VM: VS Code

Build on Linux, run in a clean Windows VM, debug with VS Code.

Contents: [What works where](#what-works-where) ·
[One-time setup](#one-time-setup) · [deploy](#deploy-copy-and-start-an-app) ·
[VS Code](#vs-code) ·
[Packaged apps](#packaged-apps-msix-winui-3-maui) ·
[How it works](#how-it-works) · [Troubleshooting](#troubleshooting)

## What works where

| App type                                 | VS Code                               |
| ---------------------------------------- | ------------------------------------- |
| WPF, WinForms, unpackaged WinUI 3 / MAUI | F5 (`...on the VM desktop`)           |
| Console app                              | F5                                    |
| Windows service (worker)                 | F5 (`...as Windows service`)          |
| Packaged WinUI 3 / MAUI (MSIX)           | attach after `deploy --install --run` |
| Classic UWP                              | –                                     |

Building: WPF, WinForms, console apps and services build
with `dotnet build -r win-x64 -p:EnableWindowsTargeting=true` (the generated
configurations do that). WinUI 3, MAUI and UWP need Windows to build; their
packages can still be installed from Linux with `deploy --install`.

"F5" means: build, copy into the VM, start there, debugger attached, from the
first line of `Main` (breakpoints in startup code work). "Attach" means the app
runs in the VM and you attach to it; with `--wait` it waits for you first.

Not supported: classic UWP, old-style (non-SDK) .NET Framework projects; Hot Reload and
Edit and Continue into the VM.

## One-time setup

1. A VM with the recipe **vs-deploy**:

   ```sh
   winvm new dev --recipe vs-deploy             # or on an existing VM: winvm apply vs-deploy --seal
   ```

   It installs the VS remote debugger (msvsmon), vsdbg (VS Code's debugger),
   the .NET 10 desktop runtime, the Windows App SDK runtimes, turns on
   Developer Mode.

2. Per solution, once:

   ```sh
   winvm -n dev vscode setup MySolution.sln     # .vscode/launch.json + tasks.json
   ```

   It adds only its own entries (named `winvm VM: ...`), leaves everything
   else in the files byte for byte as it was, and `--remove` takes exactly
   that out again. `--project A,B` limits it to some projects.

Requirements: `pwsh` and `python3` (both come with the winvm package), a .NET SDK
for building. On NixOS, run VS Code as `vscode-fhs` (the C# extension needs the
usual Linux libraries).

## deploy: copy and start an app

Every IDE integration ends in `deploy`; it is also useful by hand:

```sh
winvm deploy FOLDER --as MyApp                  # copy a build output to C:\deploy\MyApp
winvm deploy FOLDER --as MyApp --run            # ... and start it on the VM's desktop
winvm deploy FOLDER --as MyApp --run --wait     # ... started, but waiting for a debugger before Main
winvm deploy FOLDER --as MyApp --service        # ... as Windows service winvm-MyApp (LocalSystem)
winvm deploy FOLDER --as MyApp --service --wait # ... waiting up to 25 s for a debugger
winvm deploy FOLDER --run --args "a b"          # command line for --run / --service
winvm deploy AppPackages\MyApp_..._Test --install --run   # MSIX: install, then start
```

A redeploy stops the running copy (and the service) first. `--wait` uses a
.NET startup hook (`DOTNET_STARTUP_HOOKS`) for that one start: no change to
your app, nothing left behind. Services can't wait longer than 25 s: Windows
gives a service 30 s to start.

## VS Code

Needs the C# extension (`ms-dotnettools.csharp`). After `vscode setup`, _Run
and Debug_ lists per app:

| configuration                        | what F5 does                                                                                                                                               |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **winvm VM: APP**                    | build, copy, start it under the debugger in the SSH session: console apps (output in the Debug Console). A GUI app started this way has no visible window. |
| **winvm VM: APP on the VM desktop**  | build, copy, start it on the VM's desktop waiting for the debugger, attach: GUI apps, from `Main` on                                                       |
| **winvm VM: APP as Windows service** | (console projects) build, copy, register and start service `winvm-APP` waiting for the debugger, attach                                                    |
| **winvm VM: attach APP**             | attach to `APP.exe` running in the VM (no build)                                                                                                           |

Stop (Shift+F5) on an attached session detaches; the app keeps running.

vsdbg in the VM is kept matching your C# extension: `vscode setup` and every
F5 build check it and download the extension's own Windows build if needed
(one-time, about 15 s). A mismatch makes breakpoints fail.

The debugger pipe runs through `lib/ide/dap-pathmap.py`,
and builds for VS Code put Windows-style source paths into the PDB
(`C:\winvm-linux\home/...`, `PathMap` in `Winvm.targets`): vsdbg on Windows
rejects breakpoints with Linux paths. Nothing to do for you; it is why the
generated `pipeProgram` is `python3`.

## Packaged apps (MSIX, WinUI 3, MAUI)

Install a package and attach:

1. Build a sideloading package on Windows **with symbols** (vsdbg runs inside the
   VM, so the PDBs must be in the package):

   ```powershell
   msbuild MyApp.csproj /restore /p:Configuration=Debug /p:Platform=x64 `
     /p:GenerateAppxPackageOnBuild=true /p:AppxBundle=Never /p:UapAppxPackageBuildMode=SideloadOnly `
     /p:AppxPackageSigningEnabled=true /p:PackageCertificateThumbprint=THUMBPRINT `
     /p:AppxPackageIncludePrivateSymbols=true
   ```

   (or in Visual Studio: _Publish > Create App Packages > Sideloading_.) The
   certificate's subject must match the manifest's `Publisher`; a self-signed
   one is fine (`New-SelfSignedCertificate -Type CodeSigningCert -Subject CN=...`).

2. `winvm deploy AppPackages\MyApp_1.0.0.0_x64_Debug_Test --as MyApp --install --run`
   (works from Linux too): trusts the `.cer`, installs with its dependencies,
   starts the app. A previous install of the same version, or one Visual Studio
   registered from loose files, is removed first (so the app's local data is
   reset).
3. VS Code: **winvm VM: attach MyApp** (`vscode setup` adds only that for
   packaged projects).

## How it works

```
 your machine                                      VM
 ────────────                                      ──
 build ──> Winvm.targets (after Build) ──> deploy ──tar over SSH──> C:\deploy\APP
                                                  └─ lib/guest/deploy.ps1: stop old copy,
                                                     unpack, start (desktop task / service)
 VS Code ──────── ssh "C:\vsdbg\vsdbg.exe" (DAP over stdin/out) ──> vsdbg
```

Files:

| file                     | role                                                                   |
| ------------------------ | ---------------------------------------------------------------------- |
| `lib/ide/Winvm.targets`  | MSBuild: after a build with `WinvmDeploy=true`, run `deploy`           |
| `lib/guest/deploy.ps1`   | in the VM: unpack, stop/start, service, `--wait` hook, package install |
| `lib/guest/vsdbg.ps1`    | in the VM: vsdbg matching the C# extension                             |
| `lib/ide/vscode.ps1`     | write the VS Code configurations                                       |
| `lib/ide/ide-setup.ps1`  | entry point for it (pwsh)                                              |
| `lib/ide/dap-pathmap.py` | source paths between VS Code and vsdbg                                 |

## Troubleshooting

| Symptom                                                                              | Cause and fix                                                                                                                                                                                                                                                                                       |
| ------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| VS Code: breakpoints stay hollow / "Incorrect breakpoint request format"             | vsdbg doesn't match the C# extension (extension updated): run any VS Code F5 build, or `vscode setup` again; it updates `C:\vsdbg`. `winvm ssh "Get-Content C:\vsdbg\winvm-source.txt"` shows where it came from.                                                                                   |
| VS Code from Linux: breakpoints hollow, vsdbg current                                | The configuration predates the path relay: run `winvm vscode setup` again (its `pipeProgram` must be `python3 ... dap-pathmap.py`); the app must be built by the generated task (PathMap). Protocol log: add `"pipeEnv": {"WINVM_DAP_LOG": "/tmp/dap.log"}` to the configuration's `pipeTransport`. |
| VS Code: a GUI app starts but no window shows                                        | Use **...on the VM desktop**; **winvm VM: APP** runs it in the SSH session (session 0, no desktop).                                                                                                                                                                                                 |
| VS Code: "...preLaunchTask ... terminated with exit code 1"                          | Open the task's terminal: the build or `deploy` failed. `winvm -n VM status` (is the VM up?), `winvm deploy ...` by hand shows the error.                                                                                                                                                           |
| App exits immediately after deploy; deploy printed "needs Microsoft.NETCore.App N.x" | The VM lacks that .NET runtime (the recipe installs .NET 10): `winvm ssh "choco install -y dotnet-N.0-desktopruntime"`, add it to a recipe's `packages.txt`, or build self-contained.                                                                                                               |
| Service with `--wait`: starts without stopping at breakpoints                        | Attach within 25 s; after that it starts normally (Windows' 30 s service start limit).                                                                                                                                                                                                              |
| `deploy --install`: 0x80073CFB / "same identity ... contents are different"          | Fixed automatically (old registration removed); if it still fails, `winvm ssh "Get-AppxPackage NAME \| Remove-AppxPackage"`.                                                                                                                                                                        |
| Packaged app: attach works, breakpoints hollow                                       | The package has no PDBs: build it with `AppxPackageIncludePrivateSymbols=true`.                                                                                                                                                                                                                     |

Everything here was tested on 2026-11-05 (NixOS, QEMU VM, VS Code 1.140 +
C# 2.160.4) with console apps, a worker service, and a packaged WinUI 3 app
(install + attach).
