# Debugging your apps in a winvm VM: VS Code

Build a .NET app on Linux, run it in a clean Windows VM and debug it there
from VS Code with F5: WPF, WinForms, console apps and Windows services.
Packaged WinUI 3 / MAUI apps work by installing the package and attaching.

## What you need

- A VM with the recipe `vs-deploy` (step 1 below).
- VS Code with the C# extension (`ms-dotnettools.csharp`). On NixOS, run VS
  Code as `vscode-fhs` (the C# extension needs the usual Linux libraries).
- A .NET SDK for building. `pwsh` and `python3` come with the winvm package.

What works where:

| App type                                 | VS Code                               |
| ---------------------------------------- | ------------------------------------- |
| WPF, WinForms, unpackaged WinUI 3 / MAUI | F5 (`...on the VM desktop`)           |
| Console app                              | F5                                    |
| Windows service (worker)                 | F5 (`...as Windows service`)          |
| Packaged WinUI 3 / MAUI (MSIX)           | attach after `deploy --install --run` |
| Classic UWP                              | –                                     |

Not supported: classic UWP, old-style (non-SDK) .NET Framework projects, Hot
Reload and Edit and Continue into the VM. WinUI 3, MAUI and UWP need Windows
to build; their packages can still be installed from Linux with
`deploy --install`.

## Debug an app with F5

1. Make a VM with the recipe `vs-deploy`, once:
   ```sh
   winvm new dev --recipe vs-deploy     # or on an existing VM: winvm apply vs-deploy --seal
   ```
   It installs the VS remote debugger (msvsmon), vsdbg (VS Code's debugger),
   the .NET 10 desktop runtime and the Windows App SDK runtimes, and turns on
   Developer Mode. It ends with `==> recipe applied` and
   `==> sealed 'dev': ...`.
2. Write the VS Code configurations, once per solution:
   ```sh
   winvm -n dev vscode setup MySolution.sln
   ```
   It takes a `.sln`, a `.slnx`, or a folder with exactly one of them. It
   worked when it prints
   `==> MyApp, ...: .vscode/launch.json (...), .vscode/tasks.json (...) in <folder>`
   and lists the configurations. `--project A,B` limits it to some projects;
   `--remove` takes the entries out again.
3. Open that folder in VS Code, go to _Run and Debug_ and pick a
   configuration for your app (VM `dev`, app `MyApp`):
   - **winvm dev: MyApp** for a console app (output in the Debug Console),
   - **winvm dev: MyApp on the VM desktop** for a GUI app,
   - **winvm dev: MyApp as Windows service** for a worker service.
4. Press F5. It builds, copies the build into the VM, starts it there and
   stops at your breakpoints, from the first line of `Main` on. Stop
   (Shift+F5) on an attached session detaches; the app keeps running.

## Debug a packaged app (MSIX, WinUI 3, MAUI)

1. Build a sideloading package on Windows **with symbols** (vsdbg runs inside
   the VM, so the PDBs must be in the package):

   ```powershell
   msbuild MyApp.csproj /restore /p:Configuration=Debug /p:Platform=x64 `
     /p:GenerateAppxPackageOnBuild=true /p:AppxBundle=Never /p:UapAppxPackageBuildMode=SideloadOnly `
     /p:AppxPackageSigningEnabled=true /p:PackageCertificateThumbprint=THUMBPRINT `
     /p:AppxPackageIncludePrivateSymbols=true
   ```

   (or in Visual Studio: _Publish > Create App Packages > Sideloading_.) The
   certificate's subject must match the manifest's `Publisher`; a self-signed
   one is fine (`New-SelfSignedCertificate -Type CodeSigningCert -Subject CN=...`).

2. Install and start it in the VM (works from Linux too):
   ```sh
   winvm -n dev deploy AppPackages/MyApp_1.0.0.0_x64_Debug_Test --as MyApp --install --run
   ```
   It trusts the `.cer` next to the package, installs it with its
   dependencies and starts the app. A previous install of the same version,
   or one Visual Studio registered from loose files, is removed first (so the
   app's local data is reset).
3. In VS Code, start **winvm dev: attach MyApp** (`vscode setup` adds only
   that one for packaged projects).

## Start an app by hand: `deploy`

The VS Code configurations end in `deploy`; it is also useful on its own. It
starts the VM if needed and ends with `==> deployed FOLDER -> VM:C:\deploy\APP`.

```sh
winvm deploy FOLDER --as MyApp                  # copy a build output to C:\deploy\MyApp
winvm deploy FOLDER --as MyApp --run            # ... and start it on the VM's desktop
winvm deploy FOLDER --as MyApp --run --wait     # ... started, but waiting for a debugger before Main
winvm deploy FOLDER --as MyApp --service        # ... as Windows service winvm-MyApp (LocalSystem)
winvm deploy FOLDER --as MyApp --service --wait # ... waiting up to 25 s for a debugger
winvm deploy FOLDER --run --args "a b"          # command line for --run / --service
winvm deploy FOLDER --run --exe Other.exe       # start another program than APP.exe
winvm deploy AppPackages/MyApp_..._Test --install --run   # MSIX: install, then start
```

Without `--as`, APP is the folder's name. Then attach with
**winvm VM: attach APP**. Build Windows apps on Linux with
`dotnet build -r win-x64 -p:EnableWindowsTargeting=true` (the generated
configurations do that).

## If something goes wrong

| You see                                                                                                   | Probable cause                                                                                | What to do                                                                                                                                                                                                                             |
| --------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Breakpoints stay hollow, or "Incorrect breakpoint request format"                                         | vsdbg doesn't match the C# extension (the extension was updated)                              | run any F5 build, or `winvm -n dev vscode setup ...` again; both update `C:\vsdbg`. Where it came from: `winvm ssh "Get-Content C:\vsdbg\winvm-source.txt"`                                                                            |
| Breakpoints hollow although vsdbg is current                                                              | the configuration predates the path relay, or the app was not built by the generated task     | run `winvm vscode setup` again (its `pipeProgram` must be `python3`, running `dap-pathmap.py`); build with the generated task. Protocol log: add `"pipeEnv": {"WINVM_DAP_LOG": "/tmp/dap.log"}` to the configuration's `pipeTransport` |
| A GUI app starts but no window shows                                                                      | started with **winvm VM: APP**, which runs it in the SSH session (session 0, no desktop)      | use **winvm VM: APP on the VM desktop**                                                                                                                                                                                                |
| "...preLaunchTask ... terminated with exit code 1"                                                        | the build or `deploy` failed                                                                  | open the task's terminal; `winvm -n VM status` (is the VM up?); `winvm deploy ...` by hand shows the error                                                                                                                             |
| Deploy printed `warning: APP needs FRAMEWORK N.x, which this VM doesn't have: ...`; the app exits at once | the VM lacks that .NET runtime (the recipe installs .NET 10)                                  | `winvm ssh "choco install -y dotnet-N.0-desktopruntime"`, add it to a recipe's `packages.txt`, or deploy a self-contained build                                                                                                        |
| A service started with `--wait` runs without stopping at breakpoints                                      | you attached later than 25 s (Windows gives a service 30 s to start)                          | attach within 25 s                                                                                                                                                                                                                     |
| `deploy --install`: 0x80073CFB, or "same identity ... contents are different"                             | an older registration of the package                                                          | removed automatically; if it still fails: `winvm ssh "Get-AppxPackage NAME \| Remove-AppxPackage"`                                                                                                                                     |
| Packaged app: attach works, breakpoints hollow                                                            | the package has no PDBs                                                                       | build it with `AppxPackageIncludePrivateSymbols=true`                                                                                                                                                                                  |
| `the VM needs the recipe vs-deploy: winvm -n dev apply vs-deploy, if it isn't set up yet`                 | `vscode setup` did not find `vs-deploy` among the VM's sealed recipes                         | `winvm -n dev apply vs-deploy --seal` (ignore it if you set the VM up another way)                                                                                                                                                     |
| `skipped NAME (web app: include it with the project option)`                                              | web apps (ASP.NET Core, Blazor) are left out by default                                       | `winvm vscode setup SOLUTION --project NAME`                                                                                                                                                                                           |
| `skipped NAME (UWP: Visual Studio's debugger only)`                                                       | classic UWP is not supported in VS Code                                                       | Visual Studio with the `vs-deploy` VM                                                                                                                                                                                                  |
| `no VS Code C# extension found (~/.vscode/extensions): C:\vsdbg stays as the recipe installed it`         | the extension is in another folder, or not installed                                          | install it, or set `WINVM_VSCODE_EXTENSIONS` to your extensions folder                                                                                                                                                                 |
| `winvm: deploying into 'dev' failed`                                                                      | the error in the VM is printed above it (no package found, `--service` with `--install`, ...) | fix what it names                                                                                                                                                                                                                      |

## How it works

```
 your machine                                      VM
 ────────────                                      ──
 build ──> Winvm.targets (after Build) ──> deploy ──tar over SSH──> C:\deploy\APP
                                                  └─ lib/guest/deploy.ps1: stop old copy,
                                                     unpack, start (desktop task / service)
 VS Code ──────── ssh "C:\vsdbg\vsdbg.exe" (DAP over stdin/out) ──> vsdbg
```

**The configurations.** `vscode setup` writes `.vscode/launch.json` and
`tasks.json` next to the solution, for every Windows app, console app and
service in it (web apps only with `--project`). Their names start with
`winvm VM:`, where VM is the VM's name. It adds only those entries and leaves
everything else in the files (other configurations, comments, formatting) as
it was; `--remove` takes exactly those out again.

| configuration                        | what F5 does                                                                                                                                               |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **winvm VM: APP**                    | build, copy, start it under the debugger in the SSH session: console apps (output in the Debug Console). A GUI app started this way has no visible window. |
| **winvm VM: APP on the VM desktop**  | build, copy, start it on the VM's desktop waiting for the debugger, attach: GUI apps, from `Main` on                                                       |
| **winvm VM: APP as Windows service** | (console projects) build, copy, register and start service `winvm-APP` waiting for the debugger, attach                                                    |
| **winvm VM: attach APP**             | attach to `APP.exe` running in the VM (no build)                                                                                                           |

"F5" means: build, copy into the VM, start there, debugger attached, from the
first line of `Main` (breakpoints in startup code work). "Attach" means the
app runs in the VM and you attach to it; with `--wait` it waits for you
first. The generated tasks build with
`dotnet build -r win-x64 -p:EnableWindowsTargeting=true`.

**deploy.** A redeploy stops the running copy (and the service) first.
`--wait` uses a .NET startup hook (`DOTNET_STARTUP_HOOKS`) for that one
start: no change to your app, nothing left behind. Services can't wait longer
than 25 s: Windows gives a service 30 s to start. Services are registered
with manual start, as LocalSystem. An installed package can be started
(`--run`), not as a service or waiting for a debugger.

**vsdbg** in the VM is kept matching your C# extension: `vscode setup` and
every F5 build check it and download the extension's own Windows build if
needed (one-time, about 15 s). A mismatch makes breakpoints fail.

**Source paths.** vsdbg on Windows rejects breakpoints with Linux paths. So
builds for VS Code put Windows-style source paths into the PDB
(`C:\winvm-linux\home/...`, `PathMap` in `Winvm.targets`), and the debugger
pipe runs through `lib/ide/dap-pathmap.py`, which translates the paths both
ways. That is why the generated `pipeProgram` is `python3`. Nothing to do for
you.

**Store paths.** `vscode setup` writes store paths of the winvm package
(`lib/ide/dap-pathmap.py`, `lib/ide/Winvm.targets`) into the configurations.
After a winvm update, once garbage collection removes the old package, run it
again.

Files:

| file                     | role                                                                   |
| ------------------------ | ---------------------------------------------------------------------- |
| `lib/ide/Winvm.targets`  | MSBuild: after a build with `WinvmDeploy=true`, run `deploy`           |
| `lib/guest/deploy.ps1`   | in the VM: unpack, stop/start, service, `--wait` hook, package install |
| `lib/guest/vsdbg.ps1`    | in the VM: vsdbg matching the C# extension                             |
| `lib/ide/vscode.ps1`     | write the VS Code configurations                                       |
| `lib/ide/ide-setup.ps1`  | entry point for it (pwsh)                                              |
| `lib/ide/dap-pathmap.py` | source paths between VS Code and vsdbg                                 |

Everything here was tested on 2026-11-05 (NixOS, QEMU VM, VS Code 1.140 +
C# 2.160.4) with console apps, a worker service, and a packaged WinUI 3 app
(install + attach). `tests/smoke.sh` covers `deploy`, `--wait` and
`vscode setup`.
