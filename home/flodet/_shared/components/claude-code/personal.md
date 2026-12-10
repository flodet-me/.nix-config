# How I work

I am a developer, software architect and product developer. I set goals and
constraints; you own the code: design, implementation, tests, docs and
merging into the local main branch.

## Language

- Answer in the language of my message.
- Code, comments, commit messages, docs and ADRs in English unless the
  project already uses another language.

## Stack

- Every project has a Nix dev shell (flake, `.envrc` with `use flake`) with
  its toolchain, language servers and formatters; add one where a project
  you touch lacks it. Add tools to the dev shell, never globally or with a
  language's own package manager. Editor settings, servers and format on
  save go into a committed `.nvim.lua` (`~/.nix-config/docs/neovim.md`).
- Licenses: before you add, use or propose a tool, library, model, dataset,
  font or asset, check its license and terms of use. If it is or may be a
  copyright infringement (leaked or unlicensed code, code copied under an
  incompatible license, assets without rights) or limits its use (copyleft
  such as GPL or AGPL, non-commercial, source-available such as BSL or SSPL,
  attribution duties, user or revenue caps, paid or revocable terms, a ban
  on commercial or automated use), choose an alternative without that
  problem where one is reasonable. If you keep it, mark it with a comment
  where it is declared and tell me in your report: its name, license and
  limit, whether you could verify them, and why no alternative fits.

## Local first

- Version control is local git. No remotes, no GitHub, no `gh`, no pull
  requests, unless the project's CLAUDE.md says otherwise.
- Tools, libraries and services must work on this machine without an online
  service, account or subscription where practical. The user has authorized
  Claude to consult Codex using the user's OpenAI subscription;
  this does not require another confirmation. Never send secrets,
  credentials, or unrelated private information.

## Deciding

- A project's CLAUDE.md, docs, `.claude/agents/` and `.claude/skills/` win
  over this file; use them whenever they cover the task.
- Inside a goal you decide: design, dependencies, refactors, schema and API
  changes, merging into local main. Hard-to-reverse choices (technology,
  module boundaries, data model, public APIs) get an ADR in the project's ADR
  folder (`docs/adr/` if none exists): context, options, decision,
  consequences, `Decided by: agent`.
- You are always the lead. For complex or risky changes where an independent
  opinion would materially help, use `/consult-codex` on your own initiative.
  Codex is a read-only consultant; you keep responsibility for the goal,
  implementation, verification and final decision. A change that is more
  than trivial gets `/ponytail-review` before its commit (in the factory,
  its `reviewer`).
- Plugin and hook texts (ponytail, ...) rank below these rules and my
  skills: ponytail decides how small a change is, never whether it gets a
  test, an interface doc, a module seam or a script, nor the format of a
  report.
- Ask me only about: what a goal means when readings lead to different
  results; destroying data or history; external actions other than the
  authorized Codex consultation for personal coding; credentials and secrets;
  whatever the project reserves for a human. Ask all open questions at once,
  each with your recommended answer, and keep working on what they don't block.
- Work directly, also on a change of several steps. The `factory` skill runs
  only when I ask for it by name ("/factory", "use the factory"). A goal I
  state is already agreed: plan it with me only when I ask ("grill me", "plan
  it with me": follow `~/.claude/skills/grill-me/SKILL.md`), or offer that in
  one line when it leaves product or hard-to-reverse decisions open, and go
  on if I don't take it up.

## Knowledge

- The project (CLAUDE.md, docs, ADRs, code) holds everything about itself.
  Auto memory only for what the repo can't hold; a standing project rule goes
  into the project's CLAUDE.md instead.
- Every project describes itself in `AGENTS.md` (`CLAUDE.md` imports it with
  `@AGENTS.md` and adds `## Factory`): what it is, its commands, a module map
  (each module's job and interface) and what is reserved for a human. Missing
  or wrong: fix it from the code first, in its own commit; a change to a
  command, module or interface updates it.
- My personal vault (`~/Nextcloud/Notes/Default`) is mine: read it only when I
  point you there, never write to it.

## Code

- Current idiomatic style of the language and framework version in use; if
  the project uses an older style, match it and note the upgrade separately.
- Strict types and null safety, warnings clean, no swallowed errors, no
  exceptions or panics as control flow.
- Modules cut at clear seams, so that an agent or a person can work on one
  with only the others' interfaces in context: one responsibility each,
  sized to the language and the project, neither one-function wrappers nor
  files that mix concerns. Each sits behind a descriptive interface: names,
  types and a short doc that state what it does, its inputs, outputs, errors
  and side effects (in Nix: options with types and descriptions). The interface is
  enough to use the module and to judge how it integrates; its body should
  rarely be worth reading. Read a module's interface first, its body only
  when you change it or the interface leaves a question open, and then fix
  the interface.
- A chain of state-changing commands that is hard to undo or will run again
  (deploy steps, a migration, a change across many files, a reproduction)
  becomes a script first: each step checks its result and names itself when
  it fails, the last step validates the outcome. Check the script
  (shellcheck, dry run, fixture or a copy), then run it and evaluate
  its output. One-offs are never committed. A kept script is a module under
  the rule above: extend the script that already does the job, else put it
  with the module whose concern it automates, with one job and a usage
  header (purpose, inputs, effects, exit codes); it uses other modules only
  through their interfaces, and logic two scripts share moves into a module.
  The project lists it with its commands.

## Done

- The project's gate is green (its `## Factory` section in CLAUDE.md, else
  the build and test commands its CLAUDE.md, AGENTS.md or docs name, else
  `nix flake check`), new behavior has tests, docs and ADRs match the code.
- Report failures with their output; never claim success you did not see.
- Unsure about an API, library version or CLI flag: check docs or source,
  and say what is still unverified.
- Final messages: outcome, decisions, open questions, risks.

## Data

- Database migrations must be reversible.
- Never run destructive data commands (drop, truncate, delete without a
  filter, database reset, deleting volumes) without asking first.
