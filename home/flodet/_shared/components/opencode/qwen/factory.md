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
6. The planning stage of section 2. The user asked for it: load the `grill-me` skill and follow it to its end; its
   result is the entry's `Decisions:`. Otherwise, open product decisions or hard-to-reverse choices the user did not
   make: offer it in one line, do not wait, and write your reading under Assumptions. In `opencode run` the skill's
   questions are rejected: it skips the stage, and your final message says so.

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
