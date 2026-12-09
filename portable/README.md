# Portable agent configs

opencode's and pi's global config as plain files, to copy by hand onto any
machine (Linux, macOS, Windows), with or without Nix. Both talk to one model,
Qwen4-35B-A3B, on an OpenAI-compatible server at `http://127.0.0.1:8080/v1`
(that server is not part of this repository: [docs/opencode.md, The Qwen
server](../docs/opencode.md#the-qwen-server)).

On the NixOS workstations of this repository home-manager installs the same
config already; do not copy it there.

## What goes where

| Copy the contents of | Into                              | On           |
| -------------------- | --------------------------------- | ------------ |
| `opencode/`          | `~/.config/opencode/`             | Linux, macOS |
| `opencode/`          | `%USERPROFILE%\.config\opencode\` | Windows      |
| `pi/`                | `~/.pi/agent/`                    | Linux, macOS |
| `pi/`                | `%USERPROFILE%\.pi\agent\`        | Windows      |

opencode reads `$XDG_CONFIG_HOME/opencode` instead when that variable is
set; pi reads `$PI_CODING_AGENT_DIR` instead when set. Files already in those
directories that are not in these folders (sessions, `auth.json`,
`service.json`) stay.

```sh
mkdir -p ~/.config/opencode ~/.pi/agent
cp -r opencode/. ~/.config/opencode/
cp -r pi/. ~/.pi/agent/
```

On an update, delete `agents/` and `skills/` in `~/.config/opencode/` first:
copying merges, so an agent or skill removed here would stay active there.

## Install the agents

`VERSIONS` names the versions these files are checked with. From the agents'
own install instructions (not tried on other systems):

| Agent    | Linux, macOS                                                                  | Windows                            |
| -------- | ----------------------------------------------------------------------------- | ---------------------------------- |
| opencode | `curl -fsSL https://opencode.ai/v2/install \| bash -s -- --version <version>` | `npm i -g @opencode/cli@<version>` |
| pi       | `npm install -g --ignore-scripts @earendil-works/pi-coding-agent@<version>`   | the same (Node.js 22.19 or newer)  |

Turn their own updates off: opencode's is off in `opencode.json`; do not
run `pi update`.

## Set in the environment

What the config files cannot switch off (Windows: `setx NAME 1`):

| Variable                          | Why                                  |
| --------------------------------- | ------------------------------------ |
| `OPENCODE_DISABLE_MODELS_FETCH=1` | no model catalog download            |
| `OPENCODE_DISABLE_CLAUDE_CODE=1`  | no skills and rules from `~/.claude` |
| `OPENCODE_DISABLE_FREE_MODELS=1`  | no hosted free models                |
| `PI_OFFLINE=1`                    | no network traffic at pi's start     |

After changing them: `opencode service restart`.

Then, with the server running, `opencode models` and `pi --list-models`
list `qwen4-35b-a3b`.

## Another server address

Edit `baseURL` in the copied `opencode.json` and `baseUrl` in the copied
`models.json`.

## How this folder is kept current

The files are generated from the same sources as the home-manager config
(`home/flodet/_shared/components/opencode/config.nix`,
`home/flodet/_shared/components/pi/config.nix`); do not edit them here.
After a change to those sources or a nixpkgs update, `nix run .#portable`
writes them anew, and `checks.portable` (part of `nix run .#check`) fails
while this folder differs. How they differ from the home-manager config:
[docs/opencode.md](../docs/opencode.md#opencode-on-any-system-the-portable-setup),
[docs/pi.md](../docs/pi.md#pi-on-any-system).

pi has no permission system: it runs every command the model decides on
([docs/pi.md, Safety](../docs/pi.md#safety)).
