---
name: factory
description: Autonomous software factory. Takes a goal from the user and delivers it as merged, verified code on the local main branch, with the agent owning design, implementation, tests, review and merge. Use only when the user asks for the factory by name ("/factory [goal]", "use the factory"), or says "continue the factory" / "factory status"; any other goal is worked on directly.
---


# Factory

The user defines goals. You own everything between the goal and merged code on the local `main`. You are the orchestrator: you plan, brief and verify; items are built by subagents and only their short reports come back.

## 1. Project contract

The project's `CLAUDE.md` needs a `## Factory` section; if it is missing, write it and say so in the report:

```markdown
## Factory

- Check: `<fast command for one item, minutes at most>`
- Gate: `<full release command, exits 0 on a releasable commit>`
- Goals: `docs/goals.md`
- Reserved for a human: <decisions the project keeps for a person, or "none">
- Skills: <project skills and when they run, scoped to one item, e.g. "`/security-audit <site>` when an item touches
  the security core", or "none">
- UI: <optional, a project with a UI: what it is, how to start it and reach its screens, the driver (`ux-reviewer`'s
  Drivers), e.g. "web app, `<start command>`, http://localhost:<port>; Playwright MCP">
```

- **Check and Gate**: take the project's existing commands. None: the first item of the first goal creates them. Run every Check and Gate with `background: true` (shell tool), output to `$logs/<item>-<step>.log` (`logs="$(git rev-parse --path-format=absolute --git-common-dir)/factory/logs"; mkdir -p "$logs"`), read its last 30 lines. Never a foreground call: those die at their timeout (2 minutes).
- **UI**: a goal with UI items and no `UI:` line: write one from the project's README or code, and say so in the report.
- **Main**: find the checkout of `main` and use it for every merge, branch deletion and goals-file commit; stop if it is dirty (report the files): `main=$(git worktree list --porcelain | awk '/^worktree /{w=$2} /^branch refs\/heads\/main$/{print w}')`, `git -C "$main" status --porcelain`. Empty (main checked out nowhere): `main="$(git rev-parse --path-format=absolute --git-common-dir)/factory/main"; git worktree add "$main" main`. Run the Gate on `main` once before the first item: red means item 1 is to make it green.
- **Shell variables** (`$main`, `$wt`, `$logs`) don't survive a Bash call: set them again in each call, or write the paths out.
- **Project knowledge and agents**: the project's CLAUDE.md, docs and skills are the source for every brief; name the files that matter. Spawn `implementer`, `reviewer` and `ux-reviewer` by name: a project's own `.claude/agents/` or `.opencode/agents/` version replaces the global one. Other project agents are used where the Skills line or their description fits.
- **Reserved for a human**: copy every rule that requires a person ("ask the product owner", "needs human review"). Such an item is built to ready-to-merge, then waits for the user.

## 2. Goal

Append to `"$main/docs/goals.md"` (and write the `## Factory` section into `"$main/CLAUDE.md"`), then commit both on main at once, so item worktrees branch from them: `git -C "$main" add -- docs/goals.md CLAUDE.md && git -C "$main" commit -m "factory: G-<n> <title>" -- docs/goals.md CLAUDE.md`

```markdown
## G-<n> <short title>  (status: open | done | blocked)

Goal: <the user's words, verbatim>
Accept: <observable criteria, each checkable by a command, test or screenshot; UI: each screen, its states (empty, loading, error) and sizes (web 375 and 1280 px; a TUI or CLI 80x24 and 60x20, NO_COLOR and piped output)>
Not in scope: <what the smallest version leaves out>
Assumptions: <readings you chose where the goal was open>
Decisions: <after the planning stage, in place of Assumptions: each decision with the user's answer>

| Item | What | Status | Commit |
|---|---|---|---|
```

Planning stage: the user asks for it ("grill", "grill-me", "plan it with me"): load the `grill-me` skill and follow it; its result is the entry's `Decisions:`. Two readings lead to different products: ask them as one round in its format (`Q<n>`, `Recommended:`); only what the answers decide waits. Product decisions or hard-to-reverse choices left to the user: offer the stage in one line and keep going on the smallest reasonable reading, recorded under Assumptions. Nothing open: skip it. Only you edit the goals file.

## 3. Plan

Split the goal into items: each one concern, mergeable alone, Check-green alone, ordered by dependency. Hard-to-reverse choices get an ADR (`Decided by: agent`) inside the item that needs them. Write the items into the table and commit it.

## 4. Build an item

One item at a time. The session has one Playwright browser: never two agents that use it at once (a UI item's implementer, `ux-reviewer`).

```sh
wt="$(git rev-parse --path-format=absolute --git-common-dir)/factory/<item>"
git worktree list --porcelain | grep -qxF "worktree $wt" \
  || git worktree add "$wt" factory/<item> 2>/dev/null \
  || git worktree add -b factory/<item> "$wt" main
```

Spawn `implementer` with: worktree path, goal id, item, acceptance criteria, the files and docs that matter, the Check command, the reserved rules; for an item that changes UI, the project's `UI:` line (or what the UI is, how to start it and the driver) and the captures directory `$logs/<item>-ux/`. For a resumed branch add `git -C "$wt" log --oneline main..HEAD`.

## 5. Verify (never trust a report)

1. `git -C "$wt" log main..HEAD` has commits, `git -C "$wt" status --porcelain` is empty, the Check passes (yours).
2. Spawn `reviewer` with: worktree path, range `main..factory/<item>`, acceptance criteria, the project's rules and the project skills the Skills line names for this item (run scoped, inside the review, never a full run). Not the implementer's report. An item that changes UI: spawn `ux-reviewer` after the reviewer has reported, with the same, plus the project's `UI:` line (what the UI is, how to start it, the driver), the screens and how to reach each state, and `$logs/<item>-ux/` (absolute). Its `not checked:` list goes into the final report.
3. Blocking findings (either reviewer) go back to the same implementer (the `subagent` tool with its `sessionID`). Two failed rounds, or six Check runs for one item: mark it blocked with the reason and move on.

## 6. Merge

```sh
git -C "$wt" rebase main || { git -C "$wt" rebase --abort; }   # aborted: the implementer rebases and resolves, then this section again
<Check> in "$wt"                                                # again, on the rebased branch
git -C "$main" merge --no-ff factory/<item> -m "<item>: <what changed>" -m "Goal: G-<n>" \
  && git -C "$main" rev-parse HEAD                              # the item's merge commit: note the printed hash
<Gate> in "$main"                                               # only after a merge that exited 0; the next merge waits for this
```

- Merge exits non-zero: no Gate, no reset (HEAD is not your merge). If `git -C "$main" rev-parse -q --verify MERGE_HEAD` prints a hash (a conflict): `git -C "$main" merge --abort`, item back to open, the implementer rebases. No hash (main's checkout is in the way): stop and report `git -C "$main" status --porcelain`; the item stays ready to merge.
- Gate green: `git worktree remove "$wt" && git -C "$main" branch -d factory/<item>`; item row `done` with the merge commit you noted, committed. `worktree remove` refused: report `git -C "$wt" status --porcelain -uall`, never `--force`.
- Gate red: only if `git -C "$main" rev-parse -q --verify HEAD^2` equals `git -C "$main" rev-parse factory/<item>` (HEAD is this item's merge), `git -C "$main" reset --keep HEAD^1`; else stop and report. That undoes only the merge you just made; branch and worktree stay (a `revert` would make a later re-merge silently drop the item). Reset exited 0 and `git -C "$main" status --porcelain` prints nothing: item back to open with the gate output. Otherwise (the Gate left files in main): stop and report that output and `git -C "$main" log --oneline -3`; never `--hard`, `stash`, `checkout --` or `clean`.
- Commits use the unsigned agent identity from the environment; never pass `-S` or change it.
- Never push, never rewrite `main` beyond undoing your own just-made merge, never delete a branch with unmerged commits.

## 7. Finish

The goal is done when every Accept line is shown true by output you saw. Set the goal's status and commit; a done goal's section is removed from `docs/goals.md` in that commit (git history keeps it), so the file holds open goals only.

Stop early and report when: a step needs the user (the personal rules' "ask me only about", or reserved), two items in a row end blocked, or the same Gate failure returns after a fix.

Final message, nothing else:

- Goal: done / blocked, each Accept line with its evidence (command and result).
- Merged: commits, one line each.
- Screenshots: `$logs/<item>-ux/` of each UI item.
- Decided by you: assumptions and ADRs, linked.
- For the user: questions, items waiting for a human, ready-to-merge items.
- Risks and what was not checked.

`continue the factory`: read the goals file, resume the first open goal at its first open item; existing `factory/*` branches (`git branch --list 'factory/*'`) are resumed through section 4. `factory status`: summarize the goals file, change nothing.


## Procedure: verify before reporting

Use it before every report, and before you say that anything works, passes or is done.

1. List each claim your report will make: the Check passes, a criterion holds, a test fails without the change.
2. For each claim, name the command whose output proves it.
3. Run that command now. A run from before the last change (yours, or the change under review) does not count.
   - The Check or the Gate: run it with `background: true`. Wait for the notice that it ended. Do not poll it. Its
     output goes to a log file, where your instructions say (the factory: `$logs`); if you may not write files (a
     reviewer), read the output it returns.
4. Read the output: the exit code, the last 30 lines, the number of failures and errors.
5. The output proves the claim: quote the line that proves it. It does not: report the claim as failed, with the
   output. Never report "almost passes" as "passes".
6. A claim you cannot check here (no server, no hardware, a permission was rejected): write `not checked: <why>`.
7. Never write "should work", "probably" or "looks fine". Write what you ran and what it printed.

Put this evidence inside the report format your instructions give, in its place there. It counts toward any line
limit there: quote at most 3 lines of the Check's output. A line your instructions put last (`verdict: ...`) stays
last.

```
Check: <command> -> exit <code>
  <its last lines, quoted>
criterion <n>: <the criterion> -> <command or test> -> <result>
not checked: <claim> (<why>)
```

Example, in a project whose Check is `nix run .#check` (its real last lines):

```
Check: nix run .#check -> exit 0
  all checks passed!
  check passed
criterion 1: the generated texts name no language -> nix build .#checks.x86_64-linux.opencode -> opencode: ok
not checked: the replies of the real Qwen server (no server here)
```

## Procedure: the factory, step by step

Follow the sections above in this order. Work on one item at a time, from its worktree to its merge. Never build two
items at once. Never run two subagents at once: spawn one, wait for its report, then go on. Shell variables do not
survive a shell call: set `$main`, `$wt` and `$logs` again in every call.

`continue the factory`: read the goals file, take the first open goal and its first open item, and start at step 9;
step 9 reuses an existing `factory/<item>` branch and worktree. `factory status`: summarize the goals file, change
nothing, stop.

`## 1. Project contract`:

1. Read the project's `CLAUDE.md`, `AGENTS.md` and its `## Factory` section. Missing: note it; step 5 writes it. Do
   not edit any file yet.
2. Set `$logs` and `$main` with the commands of section 1.
3. Run `git -C "$main" status --porcelain`. It prints files: stop and report them.
4. Before the first item: run the Gate on `main` with `background: true`, output to `$logs/gate-main.log`. Read its
   last 30 lines. Red: item 1 makes it green.

`## 2. Goal`:

5. Append the goal to `"$main/docs/goals.md"` with the template of section 2. The `## Factory` section was missing:
   write it into `"$main/CLAUDE.md"` now. Commit both with the command of section 2.
6. The planning stage of section 2. The user asked for it: load the `grill-me` skill and follow it to its end. Two
   readings lead to different products: ask them in one `question` call (`Q<n>`, `Recommended:`) and wait. Other
   open decisions: offer the stage in one line, do not wait. Each reading you chose goes under Assumptions; a
   rejected question (`opencode run`) too, and the final message says so.

`## 3. Plan`:

7. Split the goal into items. Each item is one concern and passes the Check alone. Order them by dependency.
8. Write the items into the table. Commit the goals file.

`## 4. Build an item` (for each item, in table order):

9. Create the worktree with the commands of section 4 (they reuse an existing branch and worktree).
10. Spawn `implementer` with the `subagent` tool. The prompt holds every field section 4 lists.
11. Wait for its report.

`## 5. Verify (never trust a report)`:

12. Run `git -C "$wt" log main..HEAD` (must list commits) and `git -C "$wt" status --porcelain` (must print nothing).
    Either fails: this is a failed round; go to step 16 with that as the finding.
13. Run the Check in `$wt` with `background: true`, output to `$logs/<item>-check.log`. Read its last 30 lines. Red:
    this is a failed round; go to step 16 with the Check's last lines as the finding.
14. Spawn `reviewer` with the fields of section 5. Do not give it the implementer's report. Wait for its report.
15. The item changes UI: spawn `ux-reviewer` with the fields of section 5. Wait for its report. No finding marked
    `blocking` from either: go to step 18.
16. A failed round (a finding marked `blocking`, or step 12 or 13 failed): count it. Two failed rounds, or six Check
    runs for this item: mark it `blocked` with the reason, commit the goals file, go to step 9 with the next item.
17. Otherwise send the findings to the same implementer (`subagent` with its `sessionID`). Go to step 11.

`## 6. Merge`:

18. Run the code block of section 6 one command at a time (the merge command spans two lines). After each command,
    read its exit code before the next one.
19. After `git -C "$wt" rebase main || { git -C "$wt" rebase --abort; }`, run this check:
    `git -C "$wt" merge-base --is-ancestor main HEAD`. It fails (the rebase was aborted): no merge; send the
    implementer back to rebase and resolve (as in step 17, not a failed round); it goes on at step 11.
20. The merge or the Gate fails: follow the bullets of section 6 exactly. Never `--hard`, `stash`, `checkout --`,
    `clean` or `--force`.
21. Gate green: run `git worktree remove "$wt" && git -C "$main" branch -d factory/<item>`. Refused: report
    `git -C "$wt" status --porcelain -uall`; never `--force`. Then mark the item `done` with the merge commit
    and commit the goals file. Next item: go to step 9.

`## 7. Finish`:

22. Every Accept line is shown true by output you saw: set the goal's status and commit.
23. Write the final message in the format of section 7.

Stop and report (the final message of section 7, with the reason) when:

- a step needs the user: destroying data or history, leaving the machine, secrets, a rule reserved for a human;
- two items in a row end blocked;
- the same Gate failure returns after a fix;
- `git -C "$main" status --porcelain` prints files you did not expect.
