# Goals

Open goals only (factory skill: goal, Accept lines, items, status). A goal
leaves this file in the commit that finishes it (`factory: G-<n> done`), so
the finished ones are in git history:

```sh
git log --oneline -- docs/goals.md          # every goal, item and done commit
git show fc929d4:docs/goals.md              # G-1 to G-6, the last full version
git log -p --grep 'G-<n>' -- docs/goals.md  # one goal's history
```

## G-14 jail rdp: RDP into a jail's Windows VM from the host  (status: open)

Goal: "Should I make this one command, e.g. `jail rdp app [VM]` on the host?
It would read the port from the jail and start the RDP client." User: "yes".
Accept:
- `jail rdp [DIR|NAME] [VM] [-- FREERDP-ARGS]` on the host connects FreeRDP to
  the jail's VM: the port comes from the VM's slot in the jail's WINVM_HOME,
  must be one of the jail's approved and forwarded `port` lines, and must be
  listened on by that jail's forward; otherwise a message says which `port`
  line to add or why not.
- Without VM: the only VM of the jail, else the list to choose from.
- The jail's data is untrusted: names and slots validated, credentials from
  winvm's defaults (not the jail's config), no host drive and no clipboard
  shared unless asked (`--clipboard`).
- Refused inside a jail; completion; VM test (stand-in listener, a fake
  FreeRDP); README, docs/jail.md, ADR 0007 note; Check (`-- --jail`) and
  Gate green.
Not in scope: GUI inside the jail, a jail-aware `winvm rdp`.

| Item | What | Status | Commit |
|---|---|---|---|
| I1 jail-rdp | jail rdp command, checks, tests, docs | open | |
