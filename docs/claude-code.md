# Claude Code plugins and skills

Everything Claude Code needs on `desktop` and `laptop` is declared in Nix:
plugins, skills, MCP servers, settings, and the tools their hooks call. A
switch and a login set it all up; there are no manual `npm`, `pip` or
`/plugin install` steps. Read this page to change that setup or to pick the
right plugin for a job. Why Nix owns it:
[ADR 0005](adr/0005-nix-owns-claude-config.md).

## Common tasks

**After an install or reinstall:** switch (`update`, or
`nixos-rebuild switch --flake .#<HOST>`), log in and wait for the sync
service. Its first run downloads a few hundred MB. Then start Claude Code and
check:

```sh
systemctl --user status claude-plugins-sync   # active (exited) when it worked
claude plugin list                            # or /plugin and /mcp inside Claude
```

The service log ends with `Done. Restart Claude Code to load new plugins.`

**Keep a settings change** (`/model`, `/permissions`, `/effort`, a skill
toggled in `/skills`, ...): it lasts only until the next switch. Edit
`home/flodet/_shared/components/claude-code/settings.json` and switch.

**Add or remove a plugin:** see
[Adding or removing a plugin](#adding-or-removing-a-plugin).

**Turn on an opt-in plugin in one project** (impeccable, superpowers, a
language server): put this in the project's committed `.claude/settings.json`:

```json
{ "enabledPlugins": { "impeccable@impeccable": true } }
```

**Use Codex** for second opinions: log in once on each machine with
`codex login` (own OpenAI login and usage allowance, see [Codex](#codex)).

**Install the plugins now** instead of waiting for the service:
`claude-plugins-sync`.

**Maintenance:**

```sh
claude plugin marketplace update        # refresh all marketplace catalogs
claude plugin update <plugin>@<mkt>     # update one plugin (restart needed)
claude plugin details <plugin>@<mkt>    # what it ships + context-token cost
claude auto-mode config                 # the auto mode rules in use
```

`claude auto-mode critique` asks a model for feedback on the `autoMode` rules.

## If something goes wrong

| You see                                                                                                          | Probable cause                                                                               | What to do                                                                                                              |
| ---------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| `claude-code: .../.claude/settings.json is not valid JSON, left unchanged` (`journalctl -u home-manager-flodet`) | the file was broken by hand or by a crash                                                    | fix the JSON (or move the file away), switch again                                                                      |
| `These steps FAILED (the rest was done; the service retries):` (in the journal, or the terminal)                 | no network, or a renamed or wrong plugin or marketplace name                                 | read the listed step; fix the name in `default.nix` and switch, or wait for the network                                 |
| `systemctl --user --failed` lists `claude-plugins-sync`                                                          | 10 failed starts within an hour (about 10 minutes offline); it stays failed until next login | fix the cause, then run `claude-plugins-sync` by hand                                                                   |
| `graphify SKILL.md still mentions Graphify Cloud after strip`                                                    | upstream changed the "Graphify Cloud (hosted)" section                                       | adjust the `sed` that cuts it out in `default.nix`, check the new `SKILL.md`                                            |
| Evaluation fails: `codex: key ... hits N bullets of personal.md's ...` or `codex: cut for ...`                   | `personal.md` changed under the Codex rules picker                                           | update `pick` or `cut` in `codex/agents-md.nix` ([Codex](#codex))                                                       |
| An exec error from a downloaded binary (Playwright's Chromium, impeccable's engine)                              | nix-ld lacks a library                                                                       | `ldd <binary> \| grep "not found"`, add it to `programs.nix-ld.libraries` in `hosts/_shared/components/claude-code.nix` |
| `Usage: claude-codex-review <review prompt>`                                                                     | not exactly one argument                                                                     | pass the whole prompt as one quoted argument                                                                            |
| A project enables a plugin and Claude Code names `claude plugin install <plugin> --scope project`                | the plugin is not installed on this machine                                                  | add it to `optInPlugins` in `default.nix`, switch                                                                       |
| `rm -rf <absolute path>` is denied                                                                               | `Bash(rm -rf /*)` and its siblings match every absolute path                                 | `find <dir> -mindepth 1 -delete`                                                                                        |

## Which tool for which job

Several plugins can do the same thing. Use this one, ignore the others:

| Job                                    | Use                                                                                                            | Not                              |
| -------------------------------------- | -------------------------------------------------------------------------------------------------------------- | -------------------------------- |
| Deliver a goal end to end, unattended  | `/factory <goal>`, only when you ask for it by name (see [Factory](#factory))                                  | —                                |
| Settle a goal's open decisions with me | `/grill-me`, or "grill" / "plan it with me" in `/factory` (only when you ask; offered when decisions are open) | superpowers `brainstorming`      |
| Record a decision                      | ADR by hand, format in `personal.md`                                                                           | —                                |
| Understand an unfamiliar or large repo | `/graphify .`, then ask                                                                                        | —                                |
| Plan and implement                     | Claude works directly, plan mode when you want a plan first; `/factory` only when you ask                      | superpowers (off, ADR 0012)      |
| Tests first, bug hunts, before a claim | own `test-first`, `debugging`, `verify` skills                                                                 | superpowers' TDD, debugging      |
| Library/API docs                       | built-in web search/fetch ("check the current docs of X")                                                      | —                                |
| UI                                     | `/impeccable:impeccable` (craft, polish, audit, critique; enable per project), check it with Playwright MCP    | —                                |
| Review a factory item                  | the factory's `reviewer` (+ `ux-reviewer` for UI)                                                              | anything else                    |
| Review before commit                   | `/ponytail-review`                                                                                             | `/simplify` (hidden from Claude) |
| Deep review of a branch                | built-in `/code-review`, `/security-review` (you run them; hidden from Claude)                                 | —                                |
| Independent second model               | `/consult-codex`                                                                                               | —                                |
| Whole repo health                      | `/ponytail-audit`                                                                                              | —                                |
| Talk/demo deck                         | `/frontend-slides:frontend-slides`                                                                             | —                                |

A goal or a fix: just ask. Claude works directly and runs `/ponytail-review`
before a non-trivial commit. The factory runs only on `/factory <goal>` or
"use the factory". A second agent that works without Claude Code, on our own
Qwen server: opencode ([opencode.md](opencode.md)).

### Local first

Claude itself and things installed on this machine; nothing that needs
another online service, account or subscription at runtime (downloads at
install time are fine).

- No plugin or MCP server that sends data to a third-party service (Context7
  was dropped for that reason).
- The claude.ai connectors are off in Claude Code
  (`ENABLE_CLAUDEAI_MCP_SERVERS=false`).
- Syncing skills and plugins from the claude.ai account is off
  (`syncClaudeAiSkills`, `syncClaudeAiPlugins`: false). It brought ~45
  skills, among them finance, productivity and the docx/pptx/xlsx/pdf skills.
- Exception you accept knowingly: impeccable's new-design flow fetches visual
  directions from impeccable.style (see
  [impeccable](#impeccable-impeccableimpeccable)).

Not added on purpose: GitHub MCP and `gh` (local git only); more review
toolkits (the `code-review`, `pr-review-toolkit` and `feature-dev` plugins
duplicate the above); Linear/Notion/Figma/Sentry (add one when you use that
service: each is a `…@claude-plugins-official` line); and language servers
globally (projects enable them, see
[Language servers](#language-servers-opt-in-per-project)).

## Adding or removing a plugin

First the rules for adding one and its measured cost (`agents-context`):
[docs/agents.md](agents.md).

1. Edit the `marketplaces`, `plugins`, `optInPlugins`, `pluginConfigs` or
   `mcpServers` lists in `home/flodet/_shared/components/claude-code/default.nix`.
   - A marketplace name must match `name` in the repo's
     `.claude-plugin/marketplace.json`. Its `rev` is the full commit id to
     hold it at.
   - Prefer a plugin from `claude-plugins-official` when one exists (no extra
     marketplace).
   - If its hooks or scripts call a tool, add that tool to `home.packages`.
2. Switch. The sync service installs it.
3. Add a section to [Installed plugins](#installed-plugins) below, and a row
   to the table above if it does a job.

**Update a pinned marketplace** (ponytail, impeccable, frontend-slides): read
what changed upstream since `rev`, set `rev` to the new commit and switch; the
sync adds it again at that commit. A plugin already installed from a newer
commit stays as it is (`claude plugin install` does not go back): uninstall
it, then run `claude-plugins-sync`.

**Remove:** delete it from the lists. Activation replaces `enabledPlugins` and
`extraKnownMarketplaces`, so it is disabled at the next switch. Its files stay
in `~/.claude/plugins/` unless you also list it in `removedPlugins` (and its
marketplace in `removedMarketplaces`); the sync then uninstalls them where
still present. MCP servers and graphify are not removed by a switch:
`claude mcp remove -s user <name>`, `graphify uninstall`.

Trying a plugin with `/plugin install` is fine, but it is disabled again at
the next switch; add it to the Nix lists to keep it.

Sensitive plugin options (e.g. ponytail's `webhookToken`) are kept in the
system keychain by Claude Code; never put them into `pluginConfigs`.

### NixOS pitfalls

- Anything that downloads prebuilt Linux binaries (`npx playwright install`,
  uv-managed Pythons, prebuilt wheels) only runs through nix-ld. Add missing
  libraries to `programs.nix-ld.libraries` in the system component;
  `ldd <binary> | grep "not found"` shows what is missing.
- Prefer a nixpkgs package over an `npx …@latest` MCP server when one exists,
  as done for Playwright.

Plugins run hooks and scripts on this machine as `flodet`; only add
marketplaces from sources you trust.

## How it works

### Files

- `hosts/_shared/components/claude-code.nix` (system): installs
  `claude-code`, and adds to `programs.nix-ld` the libraries that the Chromium
  downloaded by npm-installed Playwright needs.
- `home/flodet/_shared/components/claude-code/default.nix` (user): what is
  installed, plus the runtime tools: `node`/`npx` (ponytail hooks,
  frontend-slides PDF export), Python with `python-pptx` (frontend-slides PPTX
  import), `uv` (graphify), `nixd`, `ccusage`, `ast-grep` and `ux-drive`.
  `jq` comes from `hosts/_shared/components/cli-defaults.nix`. `gh` stays
  installed for you; `personal.md` keeps Claude on local git.
- The dev shell also has `claude-code` and `codex`, but not the plugins.

### Activation: Nix-owned settings

Activation (first boot after an install and every switch) merges the
Nix-owned settings into `~/.claude/settings.json` with `jq`:
`home/flodet/_shared/components/claude-code/settings.json` plus the declared
`extraKnownMarketplaces`, `enabledPlugins`, `pluginConfigs`, `statusLine` and
an empty `hooks`.

- Nix owns those keys. Changing them in Claude Code (`/model`,
  `/permissions`, ...) works until the next switch, then the repo wins. Keys
  not declared there stay Claude's.
- Arrays are replaced as a whole, so a `permissions.allow` rule added by hand
  is dropped at the next switch.
- Every Nix-owned object key (`permissions`, `env`, `hooks`, `worktree`,
  `skillOverrides`, ...) is deleted before the merge, so an entry removed in
  Nix goes away too (a skill toggled in `/skills` is reset). `ownedObjectKeys`
  in `default.nix` derives that list from the managed settings (every
  top-level key whose value is an object); an assert fails the evaluation if
  it lacks `permissions` or `worktree`.
- If `~/.claude/settings.json` is not valid JSON, the merge leaves it
  unchanged and says so. The result is written with mode 600.

What `settings.json` sets:

- Model `claude-opus-5-5` (Opus 5.5), advisor `fable` (the newest Fable this
  Claude Code knows), effort `high`, theme `dark`, `switchModelsOnFlag: false`.
  Opus effort is pinned to `high` in `modelSettings` too, because `/effort`
  stores a per-model value that would otherwise outlive a switch.
- `tui: fullscreen` and `viewMode: focus` (the compact view, which needs the
  fullscreen renderer).
- `autoMode.environment` and `autoMode.allow`: both start with `"$defaults"`,
  so the built-in entries stay. `allow` adds one exception: the factory may
  `reset --keep` its own just-made merge on local `main` after a red Gate, so
  an unattended run isn't blocked there (check: [Common tasks](#common-tasks)).
- `worktree.baseRef: head`: see [Factory](#factory).
- Permissions, `env`, `skillOverrides`: below.

### Session behavior

- `remoteControlAtStartup`: every session can be remote controlled through
  Anthropic's servers. `agentPushNotifEnabled`: Claude may push a mobile
  notification while Remote Control is connected.
- `autoContinueAtUsageLimit: true`: when a claude.ai subscription limit pauses
  an open interactive session, it waits for the reset and continues the
  interrupted task. It does not continue if the machine slept through the
  reset for about 30 minutes, after three continuations, or after the session
  exits. Claude cannot see the remaining quota itself; Claude Code owns that
  and shows the reset time.
- `autoCompactWindow: 250000`: compact at 250k tokens instead of near the 1M
  window, so a long session doesn't resend ~1M tokens per turn.
- `attribution: false`: no trailers or claude.ai session links in local
  history; Claude's commits already carry the `Merge Goblin` author.
- Telemetry: `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`, `DISABLE_TELEMETRY`
  and `DO_NOT_TRACK` skip Claude Code's feature-flag fetch (no
  `/skill-doctor`, `/import`, and Remote Control only with conditions), so
  neither `env` nor `privacy.nix` sets them. Only `DISABLE_ERROR_REPORTING` is
  set; the nixpkgs wrapper disables the autoupdater. See
  [privacy.md](privacy.md).
- `env` is Nix-owned as a whole, so a variable removed here is removed from
  `~/.claude/settings.json` too.
- No desktop notifications: `hooks` is Nix-owned and empty, so the activation
  removes any `Notification` hook (the `notify-send` one was removed
  2026-12-06 at the user's request).

### Rules files

- **Personal instructions** (`personal.md` in the module, linked to
  `~/.claude/rules/personal.md`, read in every session; a rules file because
  graphify writes into `~/.claude/CLAUDE.md`): who I am, answer language,
  stack (every project has a flake dev shell with its language servers and a
  `.nvim.lua` for editor settings, [neovim.md](neovim.md); tools and libraries
  with license or copyright limits are avoided where reasonable, else marked
  and reported), local first, what Claude decides and what it asks,
  knowledge (project, personal vault), code, done. Its "Code" section asks
  for small modules behind descriptive interfaces, so an agent reads the
  interface and judges integration without the body. Edit the file in the
  repo and switch; keep it short, it costs tokens in every session.
- **Machine** (`machine.md`, `~/.claude/rules/machine.md`; also in
  `~/.codex/AGENTS.md` and opencode's `AGENTS.md`): NixOS declared by this
  flake, nothing imperative, one-off tools through `nix run`, impermanence,
  sandboxed builds, nix-ld, jails.
- **Jail hint** (`jail.md`, `~/.claude/rules/jail.md`; the same lines end
  `~/.codex/AGENTS.md`): in every session, worded for `$JAIL`: in a
  repository jail a port or a folder outside the repository goes into
  `.jail`, checked with `jail config`, approved by you on a host terminal
  ([jail.md](jail.md)).
- The rules, agents, skills and `settings.json` name no programming language
  or language tool: a project names its own. `claude-generic-test` (in
  `checks.scripts`) fails on one, with `checks.opencode`'s word list.
- `/memory` shows which files are loaded.

### Skills reserved for you

`skillOverrides` (values `on`, `name-only`, `user-invocable-only`, `off`)
sets these to `user-invocable-only`: hidden from Claude, still yours as
`/name`.

- `graphify`.
- The bundled `simplify`, `code-review` and `security-review`
  (`/ponytail-review` is Claude's review path).
- `schedule` (cloud agents, not local).
- `claude-in-chrome` (Playwright MCP drives browsers).

Claude Code 2.1.329 ignores overrides of plugin skills, qualified or bare
(tested, [agents.md](agents.md) "Switches"), so superpowers is off as a whole
(ADR 0012).

### Permissions

- Interactive sessions start in auto mode: Claude Code drops the blanket
  `Bash` allow and its classifier decides on each shell command (tuned by
  `autoMode`). `Bash` applies again in manual mode (Shift+Tab) and in
  `claude -p`.
- Allowed in general: `Edit`, `Write`, `NotebookEdit`, `WebFetch`,
  `WebSearch`, the artifact tools (`mcp__claude-artifacts`),
  `claude-codex-review`, and the Playwright MCP tools that only drive or read
  the browser (`mcp__playwright__browser_navigate`, `..._click`,
  `..._snapshot`, ...).
- Not on the allow list (the prompt or the auto mode classifier decides):
  `browser_run_code_unsafe` and `browser_evaluate` (run arbitrary code),
  `browser_file_upload` and `browser_drop` (both send local files to a page).
- This repository's own `.claude/settings.json` adds `nix eval .#*` and
  `git check-ignore`. `nix eval .#*` is narrower than `nix eval *`, which
  covered `--impure --expr` reading any file. It is no sandbox: `--apply`
  still runs an expression, and `nix eval --raw .#x` is no longer covered.
- In every mode there is a long deny list (secrets and sops files, gpg/ykman,
  privilege escalation, disk tools, pushes and `gh`, `nixos-rebuild`/`nh`,
  edits of `~/.claude/settings.json`, rules, skills and agents) and
  `disableBypassPermissionsMode`.
- The Bash denies match the command text, so `cat <secret>` is denied but
  another spelling of the same read is not.
- The `Read(...)` and `Edit(...)` denies cover the file tools and the file
  commands Claude Code recognizes inside a Bash command (`cat`, `head`,
  `tail`, `sed` and `<` against `Read`; `tee`, `>` and `>>` against `Edit`).
  They do not cover a command that reads without naming the file, or a
  script that opens it itself.
- A path from the filesystem root needs two slashes
  (`Read(//run/secrets/**)`): with one, a rule in the user settings is
  relative to `~/.claude`. A rule without a slash (`Read(**/.env)`) only
  covers the session's working directory, not a worktree outside it, hence
  `Read(//**/.env)`.
- `Bash(rm -rf /*)` and its siblings also match every
  `rm -rf <absolute path>` (the fix is in the failure table).

### Identity

- Every Claude session (not only the factory) commits as
  `Merge Goblin <develop@flodet.me>`, unsigned. `env` in `settings.json` sets
  `GIT_AUTHOR_*`/`GIT_COMMITTER_*` and, through `GIT_CONFIG_COUNT`,
  `commit.gpgsign=false` and `tag.gpgsign=false`, which beat every git config
  file. Your own shell keeps your signed identity; Claude's commits are told
  apart by author (`git log --author='Merge Goblin'`).
- command-and-control's `agent-*` worktrees (`.bare/worktrees/agent-*`)
  commit as `Claude agent <noreply@anthropic.com>`, unsigned, for anything
  run there without Claude's `env`. It is an `includeIf` with inline contents
  in `components/git/default.nix`, so its file is in the Nix store and git
  reads no config from inside the repository the agent can write to.
- Keep `~/.gitconfig`: it is the writable place for `git config --global`
  (`~/.config/git/config` is a read-only store link). After `nh os switch`
  its old `includeIf` pointing at `.bare/claude-agent.gitconfig` is
  redundant; removing that section (and then that file in the bare
  directory) is optional. Running jails pick up the new git config after a
  restart.

### Status line

`claude-statusline` in the module: model, folder and git branch, context
used, session cost, ponytail badge. Watch the context number: around 60-70 %
is a good moment for `/compact` or `/clear`.

### `claude-plugins-sync`

- It downloads and installs everything: marketplaces and plugins
  (`claude plugin …`), the user-scope MCP servers
  (`claude mcp add-json -s user`), and graphify
  (`uv tool install graphifyy==<graphifyVersion>`, then
  `graphify install --platform claude`). Every step is idempotent. A failed
  step does not stop the others; the failures are listed at the end and the
  exit code is 1.
- It also turns off opt-in plugins that an install turned on, and seeds an
  empty `~/.claude/ponytail-statusline.sh` (see
  [ponytail](#ponytail-ponytailponytail)).
- It and every session fetch plugins over HTTPS
  (`CLAUDE_CODE_PLUGIN_PREFER_HTTPS=1`, also in `settings.json` `env`).
  Otherwise Claude Code first probes `ssh git@github.com`, and the YubiKey in
  gpg-agent asks for its PIN at every login.
- It runs automatically as the systemd user service `claude-plugins-sync`: at
  login, and on a switch whenever the declared lists change. It retries every
  60 s and gives up after 10 starts within an hour (about 10 minutes offline;
  a broken plugin name must not retry forever). Then it stays failed
  (`systemctl --user --failed`) until the next login: run
  `claude-plugins-sync` by hand, which does the same. Logs:
  `journalctl --user -u claude-plugins-sync`.

### Pinning

Plugin code lives in `~/.claude/plugins/` and is downloaded from GitHub, not
pinned by `flake.lock`.

- The third-party marketplaces (`marketplaces` in `default.nix`: ponytail,
  impeccable, frontend-slides) are held at a full commit id (`rev`, the
  marketplace source's `ref`). Refreshes and auto-updates do not move them,
  and their plugins come from the same repository, so a new upstream commit
  reaches this machine only through a change here (update: see
  [Adding or removing a plugin](#adding-or-removing-a-plugin)).
- The official marketplace (`claude-plugins-official`) is not pinned: a fresh
  install gets each of its plugins' current version.
- Playwright MCP comes from nixpkgs, and graphify is pinned
  (`graphifyVersion` in `default.nix`).

## Codex

`/consult-codex` lets Claude ask Codex for a focused second opinion while
Claude stays responsible for the goal and all changes. Claude asks when it
would materially help (or when you ask), not for every task. If Codex has no
usage left, is not logged in, or fails, Claude stops or retries only as the
skill says, goes on alone when reasonable, and reports that the second
opinion could not be obtained.

- **Installed** by the Claude Code home module on `desktop` and `laptop`:
  `codex` (`codex/wrapper.nix`, around the nixpkgs `codex`) and the
  `claude-codex-review` wrapper. The dev shell has the same `codex` wrapper.
- **`claude-codex-review`** runs `codex exec` with a read-only sandbox and no
  approval prompts; it cannot edit the checkout. It takes the prompt as one
  argument after `--`, so no argument can become a Codex option.
- **Data:** prompts and reviewed code are sent to OpenAI for model
  processing. This is authorized for personal coding work, with secrets and
  credentials excluded. Codex has its own OpenAI login and usage allowance.
- **`~/.codex/config.toml`**: GPT-5.6 Terra at high reasoning effort,
  workspace writes with approvals on request, no network for shell commands,
  cached web search, non-login shells, and environment variables named like
  secrets filtered out. The footer shows the model, reasoning effort,
  remaining context, branch and current directory. The activation merges
  only these owned settings and keeps Codex's local project-trust entries and
  its login. To change the defaults, edit the files in
  `home/flodet/_shared/components/claude-code/codex/` (`config.toml` the
  owned settings, `merge-config.py` the merge).
- **`~/.codex/AGENTS.md`** is generated (`codex/agents-md.nix`) from Codex's
  own rules (`codex/rules.md`), a terse pick of `personal.md` (Language,
  Stack, Deciding, Knowledge, Code, Done, Data; Claude-only bullets left out),
  and `machine.md` and `jail.md` verbatim, so a change there reaches Codex. A
  rule key that no longer matches `personal.md` fails the evaluation
  ([agents.md](agents.md#codex)). Project `AGENTS.md` files remain the source
  of project-specific rules.
- **In a jail**, `codex` adds `--profile jail`, which reads
  `~/.codex/jail.config.toml` (`codex/jail.config.toml`: no Codex sandbox or
  approvals, the jail is the boundary; [jail.md](jail.md)).

## Factory

`/factory <goal>` in a project: you state the goal, Claude owns the rest and
merges verified code into the local `main` (never pushes). It runs only when
you ask for it by name (`personal.md`, "Deciding"); otherwise Claude works
directly. `continue the factory` resumes, `factory status` summarizes.

Files: `components/claude-code/skills/factory/SKILL.md` (the orchestrator)
and `agents/implementer.md`, `agents/reviewer.md`, `agents/ux-reviewer.md`,
linked into `~/.claude/` by home-manager; the ownership rules are in
`personal.md` ("Deciding"). The agents run on the session's model
(`model: inherit`); `model: sonnet` in an agent's frontmatter is the cheaper
lever for well-specified items. opencode's factory skill, agents and rules
are generated from these same files
([opencode.md](opencode.md#agents-and-skills)): edit them here, never a copy.

### Per project

- It keeps a `## Factory` section in `CLAUDE.md`: a fast Check per item, the
  full Gate, the goals file, decisions reserved for a human, project skills
  and when they run, and for a project with a UI an optional `UI:` line (what
  the UI is, how to start it, the driver). And `docs/goals.md`: goals,
  acceptance criteria, items. Both are committed on `main` as soon as they
  are written.
- A project's `.claude/agents/implementer.md`, `reviewer.md` or
  `ux-reviewer.md` replaces the global one (project agents beat user agents
  by name). Project skills can't replace `factory` (personal skills win), so
  the `Skills:` line says which project skills run on which items.
- A project's own CLAUDE.md rules that reserve a decision for a person win:
  those items stop at ready-to-merge.

### One item

One item at a time; two are built in parallel only when they touch disjoint
directories. Merges and Gates always run one at a time.

1. A worktree from the current `main` under the repo's git dir
   (`factory/<item>`) and an `implementer` subagent.
2. The orchestrator runs the Check again.
3. A `reviewer` subagent sees the diff and the criteria, not the
   implementer's story.
4. Rebase, then `merge --no-ff` in the checkout of `main`. A merge that fails
   is never reset: a conflict is aborted and goes back to the implementer; a
   checkout that is in the way stops the run.
5. The Gate on `main`. Red: `reset --keep` to that merge's first parent. A
   reset that fails or leaves `main` dirty stops the run. (A revert would
   make the re-merge drop the item.)

Checks and Gates run in the background with logs under
`<git dir>/factory/logs/` (a foreground call dies at 10 minutes). The factory
stops when `main`'s checkout is dirty.

`worktree.baseRef` is `head` in `settings.json`: Claude Code's own worktrees
(`--worktree`, `EnterWorktree`, subagent `isolation: worktree`) branch from
the local HEAD. The default, `fresh`, branches from
`origin/<default branch>`, which is old in a repo that is never pushed (seen
2026-11-25 in command-and-control: 493 commits behind). The factory still
makes its own worktrees: it needs the branch name and path to resume.

### UI items

For any kind of UI (web, TUI or CLI, desktop, mobile, embedded):

- Their Accept lines name each screen, its states (empty, loading, error) and
  sizes. The project's `UI:` line (or the brief) says what the UI is, how to
  start it and reach each screen, and which driver to use; the orchestrator
  passes it to both agents.
- The implementer builds the states, checks them and leaves captures in
  `<git dir>/factory/logs/<item>-ux/`.
- Next to `reviewer` (which reads the UI code like any other), a read-only
  `ux-reviewer` runs one platform-neutral check list on each changed screen
  and state: states, sizes (the smallest supported and a common one), light
  and dark, text scaling, keyboard (reach, order, visible focus, no trap,
  discoverable shortcuts), names and roles for assistive tech, contrast (WCAG
  2.2 AA), clipping, errors (what, why, next step), feedback on work over
  1 s, cancel. Each check gets its evidence (a capture, a snippet, tree or
  `run` output), `not checked: <why>` or `n/a`.
- Impeccable's audit runs where a project enables it. Its blocking findings
  go back like `reviewer`'s; the final report lists the captures and the
  `not checked:` list.

The drivers are interchangeable means to those checks, mapped per check in a
table in `agents/ux-reviewer.md`:

- **Web: Playwright MCP.** 375 and 1280 px, `browser_emulate_media`, the
  accessibility snapshot; contrast, overflow and focus computed in the page
  with `browser_evaluate`, which the permission prompt or auto mode
  classifier decides on (denied, those are reported as `not checked`, not as
  findings). Never two agents that use Playwright at once (one browser per
  session). Playwright writes only inside the session's project directory:
  screenshots there; its own snapshots, logs and unnamed screenshots in
  `.playwright-mcp/` (a relative filename resolves against the project root,
  so the agent saves there and copies). The global git ignore
  (`.playwright-mcp/`) keeps that out of `git status`, in a jail too: its
  home links home-manager's `~/.config/git/ignore`. Proven only by manual
  smokes: G-18 U1's (a page with planted faults, and the page fixed) of the
  agent's earlier, web-only text, U4's of the current body on the faulty
  page, and G-21 W1's of the current body on both pages (faulty:
  `verdict: fix`, fixed: `verdict: merge`). No automated test.
- **A TUI or CLI: `ux-drive term`** (`pkgs/ux-drive`, on the workstations'
  PATH; `ux-drive --help`). tmux without a window, one server per session on
  its own socket under `$XDG_RUNTIME_DIR/ux-drive/` with `-f /dev/null` (your
  tmux and its config stay untouched). Captures of the screen as plain text
  and with the colour escapes are the screenshots. `ux-reviewer` checks
  80x24, 60x20 and 160x48 and a resize, light and dark palettes
  (`COLORFGBG`, and colours that vanish on one of them or carry meaning
  alone, read from the escapes), `NO_COLOR` and piped output
  (`ux-drive term run`), `--help`, errors (what, why, next step, on stderr,
  exit not 0), Ctrl-C (exit, no stack trace, terminal restored) and feedback
  on work over 1 s. Test: `pkgs/ux-drive/test.nix` (in
  `checks.<system>.scripts`).
- **A Linux desktop app: `ux-drive desktop`.** Its own headless `cage`
  (wlroots headless backend, pixman) under
  `$XDG_RUNTIME_DIR/ux-drive/desktop-NAME/`, with its own session bus
  (nothing activated: no portals, gvfs, dconf or systemd), AT-SPI bus and
  registry, and private XDG config, data and cache dirs, so your GNOME
  session never sees it; `stop` kills the whole process group.
  `start -s WxH --scale N --dark --large-text`: the size and scale through
  `wlr-randr`, dark through GTK's `settings.ini` and `ADW_DEBUG_COLOR_SCHEME`,
  large text (1.5x) through `gtk-xft-dpi` and `GDK_DPI_SCALE`. `keys` types
  through `wtype`, `screenshot` is `grim`, `a11y` dumps the AT-SPI tree
  (role, JSON-quoted name, states, bounds; `clipped` past the window,
  `offscreen` when also outside an ancestor's box; the contrast of text
  measured in a screenshot), `focus` walks Tab and records the focused
  element and a screenshot per step. `ux-reviewer` checks 1280x800, 400x300
  and 2x, light and dark, large text, names and roles, the focus order and
  its visibility, clipping and contrast. Test: the NixOS VM test
  `checks.<system>.ux-drive-desktop` (a GTK 4 window with an unnamed icon
  button, a button out of the Tab order and unwrapped text, and the same
  window fixed; `pkgs/ux-drive/desktop-test/test.sh` also runs on a
  workstation). Only GTK 4 on Wayland and through Xwayland is proven by these
  tests; GTK 3, libadwaita, Qt, Avalonia and Electron are best effort
  (`ux-reviewer` reports their dark, large text and accessibility results as
  `not checked` unless the captures show them).
- **Anything else** (Windows, macOS, mobile, embedded, a VM): what the
  project's `UI:` line names (e.g. `winvm uitest`, WinAppDriver in a Windows
  VM, or an emulator), used as the project documents it; nix-config has no
  driver or test for these.
- **No driver:** `ux-reviewer` reviews the implementer's captures and steps
  and the code; a check passes only on a capture that shows it, the rest are
  `not checked`, a changed screen without a capture is blocking. No test.

### Planning stage

Section 2 of the skill, optional. On "grill", "grill-me" or "plan it with
me" the factory runs `skills/grill-me/SKILL.md`, adapted from Matt Pocock's
`grill-me`/`grilling` (MIT, pinned commit and `LICENSE` next to it).

- It lays out the open decisions as a design tree and asks them in rounds of
  numbered questions with a recommended answer; subagents look up facts. It
  goes on until nothing is open and you confirm. The answers go into the
  goal's entry as `Decisions:` instead of Assumptions.
- Two readings that lead to different products are still asked, as one round
  in that format (only what they decide waits). Other open product or
  hard-to-reverse decisions get the stage offered in one line while the
  factory goes on with the smallest reading.
- Outside the factory: `/grill-me` or plain words ("grill me", "plan it with
  me": `personal.md` names the file to read). The skill has
  `disable-model-invocation: true`: no listing line in any session,
  `/grill-me` for you, and the factory reads it by path.
- Codex gets no copy: Codex has a skills directory (`~/.codex/skills`), but
  this repo deploys no Codex skill and uses Codex only as a read-only
  reviewer.

### Instead of superpowers

The factory replaces superpowers' `brainstorming`, `writing-plans`,
`using-git-worktrees`, `subagent-driven-development` and
`finishing-a-development-branch` (they ask the user, offer PRs, or merge at
the end by menu). The agents use the own `test-first`, `debugging` and
`verify` skills (`claude-code/skills/`, adapted from superpowers, MIT;
ADR 0012). Superpowers is off unless a project turns it on.

## Token usage

Already set up: prompt caching and auto-compact (Claude Code defaults), MCP
tool schemas load only when a tool is needed (tool search), and only a few
plugins, because every installed skill and agent adds its description to each
session (ECC alone was several thousand tokens). Before adding a plugin,
check `claude plugin details <plugin>@<mkt>` for its context cost.

Measure first: `/skill-doctor` shows each skill's context cost and how often
it is used; the Skills row of `/context` shows the listing's size. The
listing gets 1% of the context window. When it overflows, Claude Code drops
the descriptions of the least-used skills, and Claude then picks skills at
random. The fix is fewer skills, not a bigger budget
(`skillListingBudgetFraction`): 2026-11-25 went from about 105 listed skills
to about 40.

Habits that save the most without hurting results:

- `/clear` when you start an unrelated task; `/compact <what to keep>` in a
  long one instead of waiting for auto-compact.
- `/context` shows what fills the window, `/cost` what a session used.
- Name files (`@path/file`) instead of "find where we do X".
- Wide searches over many files: let Claude use a subagent (Explore); only
  its conclusion comes back into the main context.
- Plan mode (Shift+Tab) for bigger changes: a wrong plan is cheaper to fix
  than wrong code.
- Keep project `CLAUDE.md` files short and factual: they are read every
  session.

## Token tools

Two CLIs in `home.packages` of the Claude Code component, both from nixpkgs:

- **ccusage**: reports Claude Code (and Codex) token use and cost from the
  local session logs in `~/.claude/projects`: `ccusage daily`,
  `ccusage session`, `ccusage blocks` (5-hour billing windows). The binary
  embeds a price snapshot and the LiteLLM price list URL (verified with
  `strings`). A `ccusage daily` made no network call under `strace`, but when
  it fetches is not checked. Use `-O` (`--offline`) to stay on the cached
  prices.
- **ast-grep**: structural search and rewrite on the syntax tree
  (`ast-grep run -p 'foo($A)' -l rust`). Plain `grep`/`rg` stay fine for
  text.

The rtk trial (a PreToolUse hook rewriting Bash commands through `rtk`) ended
on 2026-11-27: a replay of 400 real commands rewrote 1% of them and saved 380
tokens in total. Git history has the hook, its guard and its test.

## Installed plugins

### ponytail (`ponytail@ponytail`)

Source: <https://github.com/DietrichGebert/ponytail> · docs: its `README.md`.

"Lazy senior dev" mode: an always-on skill that pushes for the smallest
change that fully solves the task (reuse existing code → stdlib → platform
feature → installed dependency → only then new code), while never cutting
validation, error handling, security or accessibility. It leaves a small test
for risky logic and ends replies with what was skipped.

| Command                              | Use                                                                                |
| ------------------------------------ | ---------------------------------------------------------------------------------- |
| `/ponytail [lite\|full\|ultra\|off]` | Set the intensity (default `full`) or turn it off                                  |
| `/ponytail band [on\|off]`           | Show/hide the cost/tokens/tests band above the prompt                              |
| `/ponytail band import`              | Import past sessions into the local board                                          |
| `/ponytail-review [target]`          | Review a change (`uncommitted`, `staged`, `branch`, PR link) incl. code it touches |
| `/ponytail-audit`                    | Ranked whole-repo audit: bugs, security, load, untested risky code, bloat          |
| `/ponytail-debt`                     | Collect `shortcut:` comments into a debt ledger                                    |
| `/ponytail-gain`, `/ponytail-help`   | Benchmark numbers, quick reference                                                 |

Best use:

- Leave it on `full` for everyday work; use `lite` when you want more
  scaffolding/explanation, `off` for exploratory or teaching sessions.
- Run `/ponytail-review` before committing, `/ponytail-audit` when picking up
  an unfamiliar repo.
- Run `/ponytail-debt` now and then so `shortcut:` comments don't rot.

Setup here:

- The board data stays local in `~/.config/ponytail/band/` (`ledger = true`);
  no webhook is configured (`sendNames = false`).
- Its ruleset is injected into subagents only for `implementer`
  (`PONYTAIL_SUBAGENT_MATCHER=^implementer$` in `env`): Explore, Plan and the
  reviewer don't pay ~700 tokens for rules about writing code.
- Its status line badge comes from `~/.claude/ponytail-statusline.sh`, which
  ponytail refreshes at session start but only creates when no status line is
  set; `claude-plugins-sync` seeds an empty one.

### superpowers (`superpowers@claude-plugins-official`, opt-in)

Source: <https://github.com/obra/superpowers> · docs: its `README.md`.

Off by default since G-21 C1 (ADR 0012); a project turns it on in its
`.claude/settings.json`; the factory replaces it
([Instead of superpowers](#instead-of-superpowers)).

What it brings when on: 15 process skills (`writing-plans`,
`subagent-driven-development` / `executing-plans`, `test-driven-development`,
`systematic-debugging`, `verification-before-completion`,
`requesting-code-review`, `using-git-worktrees`,
`finishing-a-development-branch`, `brainstorming`, `writing-skills` and a few
more). A SessionStart hook injects `using-superpowers` (~3.4 KB) on startup,
`/clear` and compaction; it tells Claude to check for a fitting skill before
every task.

Best use:

- The factory's implementer preloads the own `test-first` and `verify`, not
  superpowers'.
- The official marketplace auto-updates by default and pins superpowers to a
  commit, so it moves on its own; the third-party ones (ponytail, impeccable)
  don't.
- `brainstorming` asks you questions before building; `personal.md` says a
  goal you state is already agreed, so it runs only when you ask.
- `finishing-a-development-branch` offers a PR; with local git the answer is
  always the local merge.

### frontend-slides (`frontend-slides@frontend-slides`)

Source: <https://github.com/zarazhangrui/frontend-slides> · docs: its
`README.md`, `STYLE_PRESETS.md`.

Builds single-file, animated HTML slide decks (no build step), or converts a
`.pptx` into one.

- `/frontend-slides:frontend-slides`, then e.g. "a 10-minute talk about
  impermanence on NixOS". It asks about content, shows 3 style previews,
  builds the deck and opens it in the browser.
- "Convert talk.pptx to a web slideshow" extracts text, images and notes
  (needs `python-pptx`, provided).
- PDF export: ask for it. The bundled `export-pdf.sh` `npm install`s
  Playwright into a temp dir and screenshots each slide (needs `node` and the
  nix-ld libraries, provided). Animations are not kept in the PDF.

Best use: name a style preset (see `STYLE_PRESETS.md`) or give a reference
look up front to skip a round of previews; keep one message per slide in the
brief.

### graphify (uv tool + `~/.claude/skills/graphify`)

Source: <https://github.com/safishamsi/graphify> · docs:
<https://docs.graphify.com>.

Not a plugin: a Python CLI (`graphifyy` on PyPI, binary `graphify` in
`~/.local/bin`) that installs its own skill. It turns a folder (code, docs,
papers, images) into a knowledge graph: `graphify-out/graph.json`,
`graph.html` (interactive) and `GRAPH_REPORT.md`. Code is parsed
deterministically (tree-sitter, no LLM); docs and images are read by Claude
subagents.

- `/graphify .` builds the graph for the current repo; `/graphify --update`
  after changes. `graphify update .` refreshes only the code part, without
  Claude.
- `graphify query "…"`, `graphify path "A" "B"`, `graphify explain "X"`
  answer questions from the graph.
- `graphify claude install` (per repo, optional) adds a CLAUDE.md section and
  a PreToolUse hook so Claude reads `GRAPH_REPORT.md` before architecture
  questions; `graphify claude uninstall` reverts it.
- `graphify install` also adds a short pointer to `~/.claude/CLAUDE.md`.
- Pinned to `graphifyVersion` in `default.nix`: unpinned it moved from
  0.9.103 to 0.9.120 on its own when a new Python rebuilt the uv venv, and its
  skill is a prompt that runs in every project. Since 0.9.107 the skill has a
  "Graphify Cloud (hosted)" section that makes Claude suggest the hosted
  service; the sync script cuts it out after `graphify install` (so each sync
  logs a `SKILL.md.bak`). To update: raise the pin, switch, read the new
  `~/.claude/skills/graphify/SKILL.md`.

Best use: on a large or unfamiliar repo, build the graph once, then ask
architecture questions against it instead of letting Claude grep everything.
Add `graphify-out/` to `.gitignore` unless you want it committed.

### Playwright MCP (user-scope MCP server `playwright`)

Source: nixpkgs `playwright-mcp` (Microsoft's `@playwright/mcp`, with
nixpkgs' browsers). Registered via `claude mcp add-json -s user`, not the
official `playwright` plugin, whose `npx @playwright/mcp@latest` downloads
browsers NixOS can't run.

It gives Claude a real browser: navigate, click, fill forms, screenshots,
console and network logs. Ask e.g. "open localhost:3000 and check the login
form works". Check it's connected with `/mcp`. Its browsing tools run without
a prompt; running code in the page and uploading files are not on the allow
list, so the prompt or auto mode classifier decides (see
[Permissions](#permissions)).

### Language servers (opt-in per project)

Language-server plugins from Anthropic's official marketplace give Claude
compiler diagnostics after each edit and exact go-to-definition/references
instead of grepping: fewer wrong edits and fewer tokens.

- nix-config names no language (G-20,
  [ADR 0010](adr/0010-language-tooling-in-projects.md)) with one exception:
  `rust-analyzer-lsp`, `typescript-lsp` and `csharp-lsp` are in
  `optInPlugins`, installed but off, because a project can enable only an
  installed plugin (below). Their servers are not in `home.packages`.
- A project that wants one enables it in its committed
  `.claude/settings.json`, and its dev shell brings the server binary and the
  toolchain (start Claude inside it, direnv). The templates
  (`~/Projects/templates`) do both. The setting is the one in
  [Common tasks](#common-tasks), with
  `rust-analyzer-lsp@claude-plugins-official` for example.
- For another language, add its `…-lsp@claude-plugins-official` plugin to
  `optInPlugins`; the project brings the server.

How it behaves:

- Project settings win over `~/.claude/settings.json` in both directions.
  Checked with Claude Code 2.1.329: `claude plugin list --json` in such a
  project shows a user-disabled plugin `projectEnabled` with the note
  "project settings enable it, which overrides your user setting", and a
  user-enabled one set to `false` as disabled. That was in a folder never
  trusted, so whether an interactive session waits for the folder's trust
  dialog is not checked.
- The plugins' servers are bare command names in their `plugin.json`
  (`"command": "rust-analyzer"`), found on the `PATH` Claude started with.
- The plugin must be installed on the machine. One that is enabled but not
  installed doesn't load, and Claude Code says so and names
  `claude plugin install <plugin> --scope project` (its message in 2.1.329,
  not run here).
- Nix installs plugins for every project through `plugins` or, off unless a
  project enables them, `optInPlugins` (as `impeccable`). So a cloned
  repository's `enabledPlugins` can turn such a plugin on too, with its hooks
  (impeccable's download its engine): read a foreign project's
  `.claude/settings.json` first.
- Prefer `claude-plugins-official`, which is built in; a plugin from another
  marketplace would also need it in the project's `extraKnownMarketplaces`
  (not checked what that prompts). Nothing on the Nix side blocks this:
  activation owns only the user file's keys.

### impeccable (`impeccable@impeccable`)

Source: <https://github.com/pbakaus/impeccable> · docs:
<https://impeccable.style>.

The successor of Anthropic's `frontend-design`: one skill,
`/impeccable <command>` (`craft`, `polish`, `audit`, `critique`, `harden`,
`adapt`, ...), a deterministic anti-pattern detector and 5 design agents. Its
hooks run on SessionStart, after every Edit/Write and at every turn end (a
30 s "design deep pass"), so it is installed but **off by default**
(`optInPlugins` in `default.nix`). Turn it on in a UI project's
`.claude/settings.json` ([Common tasks](#common-tasks)); project settings win.

- The engine is a binary the launcher downloads into `~/.impeccable/`
  (checked against shipped checksums) and runs through nix-ld. After the
  switch check it once: `/impeccable audit` on a web file. An exec error
  means nix-ld lacks a library (`hosts/_shared/components/claude-code.nix`).
- Online parts: anonymous telemetry, off with `npx impeccable telemetry off`
  once, or `"telemetry": false` in a project's `.impeccable/config.json` (not
  `DO_NOT_TRACK`: that also skips Claude Code's feature flags). The
  new-design flow (`concept-seed`) fetches visual directions from
  impeccable.style; polish, audit, critique and the detector work offline.
- Live mode's Apply would start `claude` with bypassed permissions;
  `IMPECCABLE_LIVE_COPY_AGENT=off` in `env` disables it.

### Removed plugins

- **agent-skills** (`agent-skills@addy-agent-skills`) and **frontend-design**,
  removed 2026-11-25. agent-skills: 25 skills built around slash commands you
  drive by hand (`/spec`, `/planning`, `/build`); superpowers (now off,
  ADR 0012) covers the same process for an autonomous loop with fewer skills.
  frontend-design: replaced by its successor impeccable. To restore, add the
  line back to `plugins` (and the `addy-agent-skills` marketplace) in
  `default.nix`.
- **mattpocock-skills** (`mattpocock-skills@claude-plugins-official`), removed
  2026-11-25: 14 skills, most of them duplicates (TDD, review, diagnosis,
  spec) whose descriptions cost tokens in every session and made the choice
  between near-identical skills random. `grilling` was the reason it was
  here; goals now go to `/factory`. To restore, add the line back to
  `plugins` in `default.nix`.
- **ECC** (`ecc@ecc`), installed until 2026-11: it duplicated everything
  above (~300 skills, ~70 agents, its own reviews, TDD, planning) and ran
  Node hooks on every tool call (a "fact-forcing gate" blocked the first Bash
  command of each session; a second browser MCP, `chrome-devtools`, next to
  Playwright). Uninstalled on 2026-11-10
  (`claude plugin uninstall ecc@ecc`, `claude plugin marketplace remove ecc`).
- **claude-obsidian** (`claude-obsidian@agricidaniel-claude-obsidian`): in
  `removedPlugins` and `removedMarketplaces`, so the sync uninstalls it where
  it is still present.

## References

- Plugins: <https://code.claude.com/docs/en/plugins>
- Skills: <https://code.claude.com/docs/en/skills>
- Settings (`enabledPlugins`, `extraKnownMarketplaces`):
  <https://code.claude.com/docs/en/settings>
