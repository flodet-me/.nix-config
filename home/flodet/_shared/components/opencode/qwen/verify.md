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
