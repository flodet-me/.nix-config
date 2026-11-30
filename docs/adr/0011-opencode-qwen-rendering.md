# 0011: One set of agent facts, rendered per harness; opencode gets a step-by-step variant

Date: 2026-11-30. Status: accepted, implemented (G-21 Q1,
[opencode.md](../opencode.md#agents-and-skills)). Supersedes the "one shared
text" part of [ADR 0009](0009-opencode-second-harness.md). Decided by: agent.

## Context

ADR 0009 gave opencode Claude Code's rules, agents and factory skill as one
shared text plus a note that cancelled what does not exist there (Codex, the
brain, superpowers, impeccable, the `run` skill). opencode runs a self-hosted
Qwen3.8-27B. G-21 asks for the three harnesses to be "similar but not
identical", with Qwen getting more detailed instructions, and for the shared
texts to name no programming language (a project names its own). A 27B model
follows explicit, linear steps more reliably than prose that it has to
reconcile with a note telling it to ignore parts of it, and every byte it
reads costs context it needs for the work.

## Options

Rendering:

1. **Keep one text and a negating note** (ADR 0009): no drift, but the model
   reads instructions it must then ignore, and the language names stay.
2. **Hand-written opencode copies**: free to differ, but they drift from
   Claude Code's files with every change.
3. **Render the shared files per harness** with an explicit, checked rule
   list: blocks dropped or replaced by a key, phrases rewritten, procedures
   appended; every key must still match its source or the evaluation fails.

Factory shape for a 27B orchestrator:

1. **Claude's flow as is**: parallel items on disjoint directories, reviewer
   and ux-reviewer at once.
2. **A linear variant**: one item and one subagent at a time, a numbered
   checklist per section with the exact commands and explicit stop points,
   appended to the same skill text.
3. **A rewritten skill** for opencode: clearest for the model, but a second
   factory that drifts.

## Decision

Rendering option 3 (`home/flodet/_shared/components/opencode/from-claude.nix`):
the source is read as Markdown blocks (a bullet, numbered item or paragraph
with its wrapped lines joined, so a key does not depend on line wrapping);
`blocks` drops or replaces a block by a key it contains, `mapping` rewrites a
name or phrase. Claude-only blocks and phrases are removed, not negated; the
note keeps only what still applies (opencode's tool names) and appears once,
at the end of `AGENTS.md`, which every session and subagent gets. The two
bullets that named languages and their tools were first replaced by a
generic version here; since G-20 P3b `personal.md` itself says it (the
project's own toolchain, dev shell and commands). Procedures in
`opencode/qwen/` (test first, debugging, verify before reporting) replace the
superpowers skills Claude Code's agents preload; they are numbered,
imperative, with stop conditions and an exact report format, appended to the
implementer (all three), the reviewer (verify) and the factory skill
(verify).

Factory option 2: the parallel-items sentence is removed and ux-reviewer runs
after the reviewer; `qwen/factory.md` adds a numbered checklist that walks
sections 1 to 7 and names when to stop and report. It points at the skill's
own sections and commands rather than restating section 6's merge and undo
logic, and each heading or command it quotes in backticks, and each limit it
restates, must occur in the rendered skill (or in a short list of opencode's
own names), or the evaluation fails.

Generic: the texts name no programming language or language tool; a project
names its own. Two things in ux-reviewer are driver facts, not a project's
language, and stay: its `js` snippets, which run in the browser through
Playwright's `browser_evaluate` (the language check skips exactly those
fenced blocks), and the UI toolkits its Drivers name (GTK, Qt, Electron,
...), which describe what `ux-drive` supports.

Context: the provider model's `limit.context` is one binding, `context` in
`opencode/default.nix`, set to 65536 tokens with `output` 16000 (opencode
compacts at 65536 - 16000, so a full reply still fits). The model's real
serving context is not sourced (262144 is only the maximum in an
unverified vLLM recipe, and the server does not exist yet); 65536 is a
conservative assumption, and the server's `--max-model-len` must be at least
that. `checks.opencode` keeps the rules plus the largest agent plus the
factory skill (bytes / 3 as tokens, conservative) within a fifth of it.

## Consequences

- Claude Code and Codex keep their terse texts; opencode's texts are derived
  from the same files, so a fact changes in one place. Codex's (G-21 X1) is
  derived too: `codex/agents-md.nix` picks bullets from `personal.md` by
  section and key with the same Markdown block reader
  (`claude-code/markdown-blocks.nix`), cuts its Claude-only phrases, and
  appends `machine.md` and `jail.md` verbatim; a key that no longer matches
  fails the evaluation, as here.
- A rule whose key no longer matches (another goal rewrapped or rewrote a
  sentence in `personal.md`, an agent or the factory skill) fails the
  evaluation by design: whoever changes a shared source updates its rule in
  `from-claude.nix` in the same change.
- `checks.opencode` fails on a Claude-only name (Codex, superpowers,
  obsidian, impeccable, brain, the `run` skill, ...) or a language name in
  the generated texts, on a procedure missing from or misplaced in an agent,
  and on the size budget.
- The generated text has its wrapped lines joined (one line per bullet or
  paragraph); this is for a model, not for people.
- Whether Qwen follows the procedures better than the prose is not tested:
  there is no Qwen server yet, the check is structural.
- A project's own `.claude` agents and skills are still Claude Code's text:
  the opencode agent reads them as they are (ADR 0009).
