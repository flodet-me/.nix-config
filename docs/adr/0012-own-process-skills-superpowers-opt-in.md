# ADR 0012: Own process skills; superpowers opt-in

- Status: accepted
- Date: 2026-11-30
- Decided by: agent (G-21 C1)

## Context

superpowers (`superpowers@claude-plugins-official`) loaded into every Claude
Code session: 15 skill listing lines (2,891 bytes, in the session and every
subagent spawn) and a `SessionStart` hook that injects `using-superpowers`
(3,417 bytes at every start, `/clear` and compaction) telling the model to
invoke a skill on a 1% chance and `brainstorming` before any creative work.
The factory replaces five of its skills (`brainstorming`, `writing-plans`,
`using-git-worktrees`, `subagent-driven-development`,
`finishing-a-development-branch`), two more have other paths here
(`executing-plans`: the factory or built-in plan mode;
`requesting-code-review`: the `reviewer` agent and `/ponytail-review`), and the personal rules let `grill-me`, not
`brainstorming`, plan with the user. Only three were used: the implementer
preloaded `test-driven-development` and `verification-before-completion`
(13,446 bytes per spawn, with TypeScript, jest and `npm test` examples the
Generic line of G-21 forbids) and ran `systematic-debugging` on a red Check.

Hiding the unused skills was tried first: `skillOverrides` hides user and
bundled skills, but Claude Code 2.1.329 ignores it for plugin skills, under
the qualified (`superpowers:brainstorming`) and the bare name alike (a probe
session against a local listener, docs/agents.md "Switches"), and the hook has
no per-plugin switch.

## Options

1. Keep superpowers: 6,308 bytes per session, 2,891 + 13,446 per implementer,
   the hook contradicting the personal rules and the factory.
2. Drop it and vendor the three used skills verbatim: fails the Generic check
   (language examples) and keeps 13 KB per implementer.
3. Turn it off globally (`optInPlugins`) and write three short, generic own
   skills from its principles: `test-first`, `debugging`, `verify` (MIT, its
   notice kept with each).

## Decision

Option 3. superpowers moves to `optInPlugins` (installed, off; a project can
turn it on in its `.claude/settings.json`). `claude-code/skills/{test-first,
debugging,verify}` hold terse versions (1,078–1,576 bytes each) adapted from
superpowers 7.0.2 (commit 22f0b463e7a5e579904dd6211a520321035526f7), each with
a `LICENSE` naming the source. The implementer preloads `test-first` and
`verify` and debugs with `debugging`. opencode keeps its own, more explicit
procedures (`opencode/qwen`, ADR 0011): similar, not identical.
`receiving-code-review` is not carried over: nothing here used it (the
factory weighs its reviewers' findings itself).

## Consequences

- Per session 3,417 bytes of hook and 2,445 of listing less (2,891 − 446 for
  the three own lines); per implementer spawn about 10,500 bytes less of
  preloaded skills on top (measurements in docs/agents.md).
- No more upstream updates of these three; changes are ours, by hand. The
  other superpowers skills (`writing-skills`, `dispatching-parallel-agents`,
  ...) are gone from the listing unless a project opts in.
- A project that opts in gets both the own and the superpowers skills; the
  factory's "don't invoke them" line still covers the replaced ones.
- A spawn preloads `test-first` and `verify` by their bare names (W1,
  2026-12-01: a `claude -p` session on a local fake API that answers with an
  `Agent` call logs `[Agent: implementer] Preloaded skill 'test-first'` and
  `'verify'`, and the spawn's first request holds both texts;
  `claude -p --agent implementer` preloads no skill at all, so it cannot show
  it). The implementer's smoke was rerun in W1 (docs/agents.md, "After W1").
