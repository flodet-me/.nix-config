# Security updates and CVE monitoring

On NixOS, security fixes arrive by updating the flake inputs (mainly
`nixpkgs`) and redeploying. This page is about noticing when that is needed:
checking the hosts for known vulnerabilities (CVEs) and acting on a report.
A GitHub workflow does the same every Monday.

## What you need

- The dev shell in `~/.nix-config` (or `nix run .#check-cves`).
- `~/.nix-secrets` at the commit `flake.lock` names: `check-cves` builds
  every host (docs/secrets.md).

## Check for CVEs

```sh
check-cves                  # every host of this machine's architecture
check-cves vps laptop       # only these hosts
check-cves --min-cvss 9     # only critical ones
```

It builds each host first (`==> <host>`), so it takes a while. Each finding
is one line, highest score first:
`<host>  <package> <version>  CVSS <score>  <CVE ids>`. It ends with:

- `No CVEs with CVSS >= 7 in: <hosts>` (exit 0): nothing to do.
- `Found CVEs with CVSS >= 7. Update (nix flake update), rebuild, or whitelist false positives in security/vulnix-whitelist.toml (docs/security-updates.md).`
  (exit 1): go on below.

## When something is reported

1. **Update first:** `nix flake update`, rebuild, `check-cves` again. Most
   reports disappear, because the fix is already in nixpkgs. The scan runs
   against the _locked_ nixpkgs, so a lock that is weeks old shows many.
2. **Still there?** Look up the CVE (nvd.nist.gov, or search the nixpkgs
   issue tracker for its id). Common cases:
   - _False positive:_ vulnix matches by package name, e.g. `git` vs. a
     Jenkins git plugin, or a Rust crate called `nix`. Whitelist it.
   - _Not fixed upstream yet:_ is the vulnerable feature reachable on that
     host? On a server: is it exposed? If not, whitelist it with `until` and
     a reason; if yes, mitigate (turn the feature or service off) or remove
     the package.
   - _Fixed in nixpkgs but not in your channel yet:_ wait for the next
     update, or pin an input with the fix for that package (AGENTS.md,
     "Conventions").
3. **Whitelist** in `security/vulnix-whitelist.toml`, always with a reason
   (`comment`); the file's header shows the format.
4. **Deploy** the update: `update` on the workstations, `nixos-rebuild` for
   the servers (docs/cloud.md).

For something like a remotely exploitable OpenSSH bug, update and deploy
right away instead of waiting for Monday. Such issues are usually announced
on the NixOS Discourse (category _Security_) and the oss-security mailing
list before scans catch them.

## The weekly run on GitHub

`.github/workflows/security.yml` runs every Monday at 05:17 UTC (and on
demand under Actions):

1. **Update PR:** it updates `flake.lock` and opens a pull request
   "flake.lock: weekly update". Merge it after CI is green, then deploy.
2. **CVE scan:** `check-cves` for each host. The table is in the run
   summary. If anything is found, the run fails and GitHub sends you a
   notification (Settings → Notifications → Actions: "Send notifications for
   failed workflows only").

For CI to build the update PR, add a fine-grained GitHub token (this repo,
_Contents_ and _Pull requests_: read/write) as the repository secret
`FLAKE_UPDATE_TOKEN`.

## If something goes wrong

| You see                                                                 | Probable cause                                                        | What to do                                                                                                          |
| ----------------------------------------------------------------------- | --------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `check-cves: vulnix produced no scan for <host> (see its output above)` | vulnix itself failed                                                  | read its error above, run again                                                                                     |
| `check-cves: no hosts to scan`                                          | no host of this machine's architecture                                | run it on x86_64-linux                                                                                              |
| A build error after `==> <host>`                                        | the host does not build (or `~/.nix-secrets` lacks the locked commit) | fix the build; `git -C ~/.nix-secrets pull`                                                                         |
| Warning `FLAKE_UPDATE_TOKEN is not set` in the update job               | no token: the PR is opened with the default one                       | add the token (above); until then CI does not build the PR                                                          |
| The update job fails with 403                                           | no token, and Actions may not create pull requests                    | add the token, or turn on _Settings → Actions → General → Allow GitHub Actions to create and approve pull requests_ |
| Many reports at once                                                    | `flake.lock` is weeks old                                             | update first (step 1 above)                                                                                         |
| A CVE you know of is not reported                                       | it has no CVSSv3 score, or is below `--min-cvss`                      | look at it by hand; `--min-cvss 0` shows all, unscored ones too                                                     |

## How it works

### check-cves

`scripts/check-cves/check-cves.sh`
(`check-cves [--min-cvss 7] [--markdown] [host...]`). For each host it
builds `config.system.build.toplevel` and runs
`vulnix --closure --json --whitelist security/vulnix-whitelist.toml` on it:
known vulnerabilities in what the host actually runs (its runtime closure,
not build tools), CVSS >= 7 by default, minus the whitelist. Without host
names it scans every `nixosConfigurations` entry of the current system.
`--markdown` prints a table (used by CI). A package's score is the highest
CVSSv3 score of its CVEs; CVEs without a CVSSv3 score count as 0 and are not
reported at any `--min-cvss` above 0.

### The workflow

- **`update` job:** `DeterminateSystems/update-flake-lock` with the label
  `dependencies`. It names every input except `secrets` (private, updated by
  hand: docs/secrets.md); a new input in `flake.nix` must be added to its
  list too. PRs opened with the default token do not trigger the build
  workflow, hence `FLAKE_UPDATE_TOKEN`; the default token can only open the
  PR at all with the setting in the 403 row above.
- **`cves` job:** one per host of `nixosConfigurations` (all of them), built
  against `secrets-stub/` instead of the private secrets, with
  `check-cves --markdown <host>`.
- The workflows' third-party actions are pinned to commits; Dependabot
  (`.github/dependabot.yml`) proposes updates weekly.

### Reduce what can be vulnerable

Every package in a closure is attack surface and scan noise. Servers
deliberately do not import `cli-defaults.nix` (media libraries, nmap,
strace, ...).
`nix why-depends .#nixosConfigurations.<host>.config.system.build.toplevel <store path>`
shows why something is there.

### Testing the workflows locally

`act` (in the dev shell; needs Docker, rootless on the workstations, see
[testing.md](testing.md)) runs `.github/workflows/*` without pushing. Build
the runner image once, the usual one plus Nix:
`docker build -t ubuntu-act-nix:local .github/act` (`.actrc` selects it).
Then, for example:

```sh
act -W .github/workflows/nix.yml -j checks
act -W .github/workflows/security.yml -j cves --matrix host:vps
```

The `update` job needs a real token and cannot be tried this way.
