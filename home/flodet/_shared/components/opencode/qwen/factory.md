## Procedure: the factory, step by step

Follow the sections above in this order. Work on one item at a time, from its worktree to its merge. Never build two
items at once. Never run two subagents at once: spawn one, wait for its report, then go on. Shell variables do not
survive a shell call: set `$main`, `$wt` and `$logs` again in every call.

`## 1. Project contract`:

1. Read the project's `CLAUDE.md`, `AGENTS.md` and its `## Factory` section. Missing: write it from the template in
   section 1.
2. Set `$logs` and `$main` with the commands of section 1.
3. Run `git -C "$main" status --porcelain`. It prints files: stop and report them.
4. Before the first item: run the Gate on `main` with `background: true`, output to `$logs/gate-main.log`. Read its
   last 30 lines. Red: item 1 makes it green.

`## 2. Goal`:

5. Append the goal to `"$main/docs/goals.md"` with the template of section 2. Commit it on main with the command of
   section 2.
6. Two readings of the goal lead to different products: ask all questions at once, then wait. Otherwise write your
   reading under Assumptions.

`## 3. Plan`:

7. Split the goal into items. Each item is one concern and passes the Check alone. Order them by dependency.
8. Write the items into the table. Commit the goals file.

`## 4. Build an item` (for each item, in table order):

9. Create the worktree with the commands of section 4.
10. Spawn `implementer` with the `subagent` tool. The prompt holds every field section 4 lists.
11. Wait for its report.

`## 5. Verify (never trust a report)`:

12. Run `git -C "$wt" log main..HEAD` (must list commits) and `git -C "$wt" status --porcelain` (must print nothing).
13. Run the Check in `$wt` with `background: true`, output to `$logs/<item>-check.log`. Read its last 30 lines.
14. Spawn `reviewer` with the fields of section 5. Do not give it the implementer's report. Wait for its report.
15. The item changes UI: spawn `ux-reviewer` with the fields of section 5. Wait for its report.
16. A finding marked `blocking`: send it to the same implementer (`subagent` with its `sessionID`). Go to step 11.
17. Count the review rounds and Check runs of this item. Two failed rounds, or six Check runs: mark it `blocked` with
    the reason. Go to step 9 with the next item.

`## 6. Merge`:

18. Run the code block of section 6 one line at a time. After each line, read its exit code before the next line.
19. Merge or Gate red: follow the bullets of section 6 exactly. Never `--hard`, `stash`, `checkout --` or `clean`.
20. Gate green: remove the worktree and branch, mark the item `done` with the merge commit, commit the goals file.
    Next item: go to step 9.

`## 7. Finish`:

21. Every Accept line is shown true by output you saw: set the goal's status and commit.
22. Write the final message in the format of section 7.

Stop and report (the final message of section 7, with the reason) when:

- a step needs the user: destroying data or history, leaving the machine, secrets, a rule reserved for a human;
- two items in a row end blocked;
- the same Gate failure returns after a fix;
- `git -C "$main" status --porcelain` prints files you did not expect.
