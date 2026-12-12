# Portable agent configs

opencode's and pi's global config as plain files, to copy by hand onto any
machine (Linux, macOS, Windows), with or without Nix. Both talk to one model,
Qwen4-35B-A3B, on an OpenAI-compatible server at `http://127.0.0.1:8080/v1`.
Do not copy them onto this repository's NixOS workstations: home-manager
installs the same config there already.

## What you need

- A Qwen server the machine can reach. It is not part of this repository;
  what it must do: [docs/opencode.md, The Qwen
  server](../docs/opencode.md#the-qwen-server).
- This folder (`portable/`) on the machine.
- For pi: Node.js 22.19 or newer with `npm`. For opencode on Windows: `npm`.

## Install

1. **Install the agents** in the versions in `VERSIONS` (the versions these
   files are checked with). From the agents' own install instructions, not
   tried on other systems:

   | Agent    | Linux, macOS                                                                  | Windows                            |
   | -------- | ----------------------------------------------------------------------------- | ---------------------------------- |
   | opencode | `curl -fsSL https://opencode.ai/v2/install \| bash -s -- --version <version>` | `npm i -g @opencode/cli@<version>` |
   | pi       | `npm install -g --ignore-scripts @earendil-works/pi-coding-agent@<version>`   | the same                           |

2. **Copy the files.** On Linux and macOS, in this folder:

   ```sh
   mkdir -p ~/.config/opencode ~/.pi/agent
   cp -r opencode/. ~/.config/opencode/
   cp -r pi/. ~/.pi/agent/
   ```

   Where each folder goes:

   | Copy the contents of | Into                              | On           |
   | -------------------- | --------------------------------- | ------------ |
   | `opencode/`          | `~/.config/opencode/`             | Linux, macOS |
   | `opencode/`          | `%USERPROFILE%\.config\opencode\` | Windows      |
   | `pi/`                | `~/.pi/agent/`                    | Linux, macOS |
   | `pi/`                | `%USERPROFILE%\.pi\agent\`        | Windows      |

   opencode reads `$XDG_CONFIG_HOME/opencode` instead when that variable is
   set; pi reads `$PI_CODING_AGENT_DIR` instead when set. Files already in
   those directories that are not in these folders (sessions, `auth.json`,
   `service.json`) stay.

3. **Set the environment**: what the config files cannot switch off. Put
   them in your shell profile; on Windows run `setx NAME 1` for each.

   | Variable                          | Why                                  |
   | --------------------------------- | ------------------------------------ |
   | `OPENCODE_DISABLE_MODELS_FETCH=1` | no model catalog download            |
   | `OPENCODE_DISABLE_CLAUDE_CODE=1`  | no skills and rules from `~/.claude` |
   | `OPENCODE_DISABLE_FREE_MODELS=1`  | no hosted free models                |
   | `PI_OFFLINE=1`                    | no network traffic at pi's start     |

   Then, in a new shell: `opencode service restart` (opencode's background
   service keeps the environment it started with).

4. **Turn off their own updates**: opencode's is off in `opencode.json`; do
   not run `pi update`.

5. **Check**, with the server running, in a project directory:

   ```sh
   opencode run "say hi"
   pi -p "say hi"
   ```

   Each prints an answer from the model. (`opencode models` and
   `pi --list-models` list `qwen4-35b-a3b` too, but they read only the
   config: they show it also when no server runs.)

## Update

Delete `agents/` and `skills/` in `~/.config/opencode/` first, then repeat
step 2. Copying merges, so an agent or skill removed here would stay active
there.

## Another server address

Edit `baseURL` in the copied `opencode.json` and `baseUrl` in the copied
`models.json`. Write the address itself: pi does not read an environment
variable there.

## If something goes wrong

| You see                                                                                                    | Probable cause                                          | What to do                                                                               |
| ---------------------------------------------------------------------------------------------------------- | ------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| opencode: `retrying (attempt N): ECONNREFUSED: Unable to connect. Is the computer able to access the url?` | no server at the address in `opencode.json`             | start the server, or fix `baseURL` ([Another server address](#another-server-address))   |
| pi: `Connection error.: connect ECONNREFUSED 127.0.0.1:8080`                                               | no server at the address in `models.json`               | start the server, or fix `baseUrl`                                                       |
| pi: `Invalid URL`                                                                                          | `baseUrl` is not a URL (for example `"$QWEN_BASE_URL"`) | write the address itself                                                                 |
| answers with `<tool_call>` or `<think>` text, empty answers, context errors                                | the server, not these files                             | [docs/opencode.md, If something goes wrong](../docs/opencode.md#if-something-goes-wrong) |

pi has no permission system: it runs every command the model decides on
([docs/pi.md, Safety](../docs/pi.md#safety)).

## How this folder is kept current

The files are generated from the same sources as the home-manager config
(`home/flodet/_shared/components/opencode/config.nix`,
`home/flodet/_shared/components/pi/config.nix`); do not edit them here. Only
this README is written by hand.

After a change to those sources or a nixpkgs update, run `nix run .#portable`
in the repository root. It rewrites `opencode/`, `pi/` and `VERSIONS`;
commit them with the change that caused them. `checks.portable` (part of
`nix run .#check`) fails while this folder differs.

| You see                                                                                       | What to do                                   |
| --------------------------------------------------------------------------------------------- | -------------------------------------------- |
| `portable/ differs from its sources: run nix run .#portable and commit portable/`             | run `nix run .#portable`, commit `portable/` |
| `portable FAILED: run it from the repository root (no flake.nix and portable/README.md here)` | `cd` to the repository root and run it again |

How the copies differ from the home-manager config:
[docs/opencode.md](../docs/opencode.md#opencode-on-any-system-the-portable-setup),
[docs/pi.md](../docs/pi.md#pi-on-any-system).
