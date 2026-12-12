# Custom VMs for special tests

Most tests run on a plain VM: `winvm start`, test, `winvm reset`. Some need a
VM prepared differently: German number formats, a non-admin user, 150 %
scaling, a slow offline PC, or an old version of your app for upgrade tests.
You set it up once; from then on `reset` returns to exactly that state.

There are two ways:

|                           | by hand, then `seal`       | recipe                        |
| ------------------------- | -------------------------- | ----------------------------- |
| effort                    | minutes, click through RDP | write a `setup.ps1`           |
| repeatable / shareable    | no                         | yes, it's in git              |
| survives an image rebuild | **no**, the VM is deleted  | yes, `winvm new` recreates it |
| good for                  | one-off investigations     | anything you'll need again    |

## What you need

A built image (`winvm build`, see the README). The recipe's image must be
built too (`IMAGE` in its `recipe.env`, else your default image).

## Make a VM from a recipe

1. See the recipes there are (shipped ones and yours):
   ```sh
   winvm recipes
   ```
   One line per recipe: its name, image and description.
2. Make the VM. This creates it, boots it with internet, applies the recipe
   and seals it. The recipe's output appears in your terminal:
   ```sh
   winvm new de --recipe german-formats
   ```
   It worked when it ends with `==> recipe applied`, then
   `==> sealed 'de': 'winvm -n de reset' returns to this state from now on`
   and the line `start: winvm -n de start    reset: winvm -n de reset    delete: winvm destroy de`.
3. Use it like any VM, and reset it after each test:
   ```sh
   winvm -n de start
   # ... test ...
   winvm -n de reset        # back to the German setup
   ```

## Set a VM up by hand

Fine for a one-off. Nobody can see or repeat what you did, and rebuilding the
image (when an evaluation expires, or for new updates) deletes the VM.

1. Make a fresh VM from the default image and start it:
   ```sh
   winvm new upgrade-test
   winvm -n upgrade-test start --wait
   ```
2. Prepare it, e.g. install and configure MyApp 1.0 over RDP:
   ```sh
   winvm -n upgrade-test rdp
   ```
3. Seal it. This shuts it down and makes this state the one `reset` returns
   to:
   ```sh
   winvm -n upgrade-test seal
   ```
4. Every test round:
   ```sh
   winvm -n upgrade-test start --wait
   winvm -n upgrade-test run ./MyApp-2.0-setup.exe /quiet
   # ... check the result ...
   winvm -n upgrade-test reset    # back to "MyApp 1.0 installed"
   ```

## Write your own recipe

1. Start one from the template:
   ```sh
   winvm recipes new my-test
   ```
   It copies `recipes/_template` to `$WINVM_HOME/recipes/my-test/` and says
   `==> created .../recipes/my-test/ - edit recipe.env, packages.txt and setup.ps1, then:`.
2. Edit the files there (format: [Recipe format](#recipe-format)).
3. Try it on a scratch VM instead of making a new VM each time:
   ```sh
   winvm new scratch
   winvm -n scratch apply my-test     # runs it; the VM stays running for a look
   winvm -n scratch ssh               # check; fix setup.ps1; apply again
   winvm -n scratch reset             # start over from the plain image
   ```
4. When it works, throw the scratch VM away and make the real one:
   ```sh
   winvm destroy scratch
   winvm new my-test --recipe my-test
   ```

Your recipes live in `$WINVM_HOME/recipes/`. To ship one with winvm, move it
into nix-config's `pkgs/winvm/recipes/`. Both survive image rebuilds.

## Day to day

```sh
winvm list                              # RESETS TO: image / sealed / recipe NAME
winvm -n de status                      # its settings, what reset returns to
winvm -n de reset                       # back to the sealed state
winvm -n de reset --image               # back to the plain image (drops the sealing)
winvm -n de seal                        # changed it by hand? make that the new clean state
winvm -n de apply other-recipe --seal   # layer another recipe on top
winvm -n de snapshot save before-x      # finer checkpoints on top of the sealed state
```

`seal` changes only this VM's clean state. `commit` changes the image itself,
for every future VM of that Windows version; it works only while no other VM
uses the image, and never on a sealed VM.

## If something goes wrong

When a recipe fails, the VM is left running. Look around with
`winvm -n NAME ssh` (`C:\winvm\recipe`, the event log, installer logs).

| You see                                                                                      | Probable cause                                                                  | What to do                                                                                                             |
| -------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `no recipe 'X' (recipes/NAME/recipe.env; winvm recipes lists them)`                          | name mistyped, or the folder has no `recipe.env`                                | `winvm recipes`; every recipe needs a `recipe.env`                                                                     |
| `VM 'de' exists already (winvm destroy de, or apply a recipe to it: ...)`                    | `new` needs a name that is not taken                                            | another name, `winvm destroy de`, or `winvm -n de apply RECIPE --seal`                                                 |
| `the win11 image isn't built yet; run 'winvm build --image win11'`                           | the recipe's `IMAGE` (or your `--image`) is not built                           | run that command, or `winvm new NAME --recipe R --image IMG` with a built one                                          |
| `ERROR: packages.txt needs Chocolatey, which offline-built images lack`                      | the image was built with `--offline`                                            | an online-built image, or no `packages.txt` (install from files in the recipe folder)                                  |
| `ERROR: choco install P failed`                                                              | wrong package name, or no network (it tried 3 times)                            | check the name on community.chocolatey.org; don't use `--offline` for a recipe with packages                           |
| `the recipe failed (exit code N); the VM is still running for a look: winvm -n de ssh / rdp` | `setup.ps1` threw an error or exited non-zero; the error is in the output above | fix `setup.ps1`, then `winvm destroy de` and `winvm new` again                                                         |
| `the recipe still asked for a restart after 5 runs`                                          | `setup.ps1` exits 3010 on every run                                             | let it exit 0 when done; `vs2026-community` can need more update rounds: `winvm -n NAME apply vs2026-community --seal` |
| `a recipe 'X' exists already`                                                                | `recipes new` with a name a shipped or own recipe has                           | another name                                                                                                           |
| `'de' runs with --temp: its changes are thrown away, there's nothing to seal`                | the VM was started with `--temp`                                                | stop it, start it without `--temp`, redo the changes, seal                                                             |
| `the proxy of 'de' runs; stop it first: winvm -n de proxy stop`                              | a sealed state would keep the proxy settings                                    | `winvm -n de proxy stop`, then seal                                                                                    |
| `'de' has its own reset point; 'winvm -n de seal' updates that ...`                          | `commit` on a sealed VM                                                         | `winvm -n de seal`                                                                                                     |
| A custom VM is gone after `winvm build --force`                                              | a rebuild deletes the image's VMs ([below](#when-the-image-is-rebuilt))         | run the `winvm new ... --recipe ...` lines the build printed; hand-made VMs must be made again by hand                 |

## Reference

### How it fits together

```
image (win10, win11, ...)        built once by `winvm build`, shared, read-only
  └─ sealed state of VM "de"     your preparation (recipe or by hand), this VM only
       └─ working disk           everything a test changes; `reset` throws it away
```

- **Image**: a Windows version installed and provisioned by `winvm build`.
- **VM**: a copy-on-write clone of an image, with its own disk, ports,
  snapshots, NVRAM and TPM. Cheap: it only stores what differs.
- **Sealed state**: what `winvm reset` returns to. For a plain VM that's the
  image. `winvm seal` (or `winvm new --recipe`) makes the VM's current state
  its own reset point. The image and the other VMs don't change. Sealing
  shuts the VM down and drops its snapshots (it asks first; `--yes` doesn't).
  Sealing again updates the sealed state.

### What `winvm new NAME --recipe R` does

```
  create VM from the image (IMAGE from recipe.env, --image wins)
        │
  copy the recipe's VM settings to state/vms/NAME/vm.env
        │
  boot (with internet, unless --offline)
        │
  copy recipes/R to C:\winvm\recipe, install packages.txt
        │
  run setup.ps1  ◀──────────────┐
        │                       │
        ├─ exit 3010 ─▶ restart ┘   ($env:WINVM_RECIPE_RUN = 2, 3, ... at most 5 runs)
        ├─ error ─────▶ stop; the VM stays running so you can look
        │
  exit 0: shut down, seal  ─▶  `reset` returns here from now on
```

`winvm -n NAME apply R` does the same on an existing VM (starting it if
needed) without touching its settings, and seals only with `--seal`; else it
prints `keep this as the state 'reset' returns to: winvm -n NAME seal`.
`--offline` on `apply` works only if the VM isn't running yet.

A recipe is found by name, first among the shipped ones (`recipes/` in the
package, nix-config's `pkgs/winvm/recipes/`), then in
`$WINVM_HOME/recipes/`; a shipped recipe wins on a name clash. A path to a
recipe folder works too. `winvm recipes` hides names starting with `_` (the
template).

### Shipped recipes

| recipe             | what it gives you                                                                                                                                                                                                                                                                                                                                               |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `german-formats`   | German regional settings: `1.234,56`, `31.10.2026`, German keyboard, Berlin time zone, de-DE system locale. Display language unchanged. For number/date parsing, CSV separators, sorting.                                                                                                                                                                       |
| `standard-user`    | The desktop signs in as `tester`, a standard (non-admin) user. `winvm run` starts programs there, without admin rights (Medium integrity). SSH and the other commands keep using the admin `dev`.                                                                                                                                                               |
| `hidpi`            | 150 % display scaling: layout, clipped text, blurry bitmaps. Change `$dpi` for 125 % (120) or 200 % (192).                                                                                                                                                                                                                                                      |
| `low-spec-offline` | 2 GB RAM, 1 CPU, no network. Only settings, no script.                                                                                                                                                                                                                                                                                                          |
| `vs-deploy`        | Visual Studio 2026 deploy target: Developer Mode, remote debugger at every sign-in, .NET desktop runtimes. See [ide-debugging.md](ide-debugging.md).                                                                                                                                                                                                            |
| `uwp-build`        | Build box for classic UWP (.NET Native) and native C++ (UWP app CRT and desktop) for x86/x64/ARM64: VS 2026 Build Tools at `C:\BuildTools2026` (UWP workload, C++ UWP and desktop tools, CMake, Windows SDK 26100), Developer Mode. 6 GB RAM, 6 CPUs.                                                                                                           |
| `vs2026-community` | Visual Studio 2026 Community IDE (use it over RDP) for classic UWP (.NET Native) and native C++ x86/x64/ARM64: all Windows updates first (the .NET 10 SDK needs them on old Windows 10 builds), UWP tools, C++ UWP and desktop tools, CMake, Git, Windows SDK 26100, Developer Mode. 8 GB RAM, 6 CPUs. Sign in with a Microsoft account after the 30-day trial. |

### Recipe format

```
recipes/my-test/
  recipe.env      description, image, the VM's settings          (required)
  packages.txt    Chocolatey packages to install                  (optional)
  setup.ps1       PowerShell, runs in the VM as admin             (optional)
  ...             any other files: installers, configs, test data (optional)
```

**recipe.env**

```sh
DESCRIPTION="MyApp 1.0 installed, for upgrade tests"
IMAGE="win11"            # Windows version; default: IMAGE from config.env
VM_RAM="4G"              # the VM's own settings, used whenever it starts
VM_CPUS=2
VM_INTERNET=0            # offline when it runs (installing the recipe is still online)
USB_DEVICES="0951:1666"  # host USB devices attached at every start
AUDIO="pipewire"
```

`VM_RAM`, `VM_CPUS`, `VM_INTERNET`, `USB_DEVICES`, `AUDIO` and `DISPLAY_MODE`
are copied to `state/vms/NAME/vm.env` when `winvm new` creates the VM. Edit
that file to change them later; `winvm -n NAME status` shows them.

**packages.txt**: one [Chocolatey](https://community.chocolatey.org/packages)
package per line (`#` comments). Installed in the first run, before
`setup.ps1`, each tried up to 3 times.

**setup.ps1** runs inside the VM:

- elevated, as the VM user `dev` (so `HKCU:` is the desktop user's registry,
  unless a recipe changes who signs in to the desktop),
- in the recipe folder (`C:\winvm\recipe`): `.\MyApp-1.0.msi` works,
- with the `PATH` the packages just changed,
- with `$ErrorActionPreference = 'Stop'` at the top (template): any error
  fails the recipe instead of half-applying it.

Restarts: `exit 3010` restarts the VM and runs the script again;
`$env:WINVM_RECIPE_RUN` is `1`, `2`, ... (5 runs at most). Use it for settings
that need a restart before the next step, or that only take effect at
sign-in:

```powershell
$ErrorActionPreference = 'Stop'
if ($env:WINVM_RECIPE_RUN -eq 1) {
    Start-Process msiexec '/i MyApp-1.0.msi /qn /norestart' -Wait
    Enable-WindowsOptionalFeature -Online -FeatureName NetFx3 -NoRestart | Out-Null
    exit 3010
}
# after the restart: check that it worked, so a broken recipe fails loudly
if (-not (Get-Service MyAppService -ErrorAction SilentlyContinue)) { throw 'MyAppService missing' }
Write-Host "MyApp $((Get-Item 'C:\Program Files\MyApp\myapp.exe').VersionInfo.FileVersion) ready"
```

Make `setup.ps1` safe to run twice (check before you add, `-Force`,
`-ErrorAction SilentlyContinue` where "already there" is fine): `apply` on an
already prepared VM and restarts both run it again.

Things a setup script often does:

```powershell
Start-Process msiexec '/i app.msi /qn /norestart' -Wait          # MSI
Start-Process .\setup.exe '/S' -Wait                              # NSIS/Inno: /S, /VERYSILENT
Add-AppxPackage .\app.msix                                        # MSIX
Set-ItemProperty 'HKCU:\Software\MyApp' -Name Server -Value 'test.local'
Copy-Item .\testdata -Destination C:\testdata -Recurse
New-NetFirewallRule -DisplayName 'block MyApp' -Program 'C:\Program Files\MyApp\myapp.exe' -Direction Outbound -Action Block
Set-Service MyAppUpdater -StartupType Disabled
Add-Content C:\Windows\System32\drivers\etc\hosts '10.0.2.2 api.myapp.test'   # 10.0.2.2 = this host
Enable-WindowsOptionalFeature -Online -FeatureName NetFx3 -NoRestart
```

### When the image is rebuilt

`winvm build --force --image IMG` deletes the image's VMs, custom ones
included: their sealed state is a layer on top of the old image and can't move
to a new one. The build prints the commands to recreate recipe-made VMs (one
`apply ... --seal` line per extra recipe layered on top):

```
    custom VMs of the old image were deleted; recreate them on the new one:
    winvm new de --recipe german-formats
```

VMs you set up by hand and sealed are gone after a rebuild: one more reason to
write a recipe.
