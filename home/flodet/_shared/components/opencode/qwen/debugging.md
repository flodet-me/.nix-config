## Procedure: debugging

Use it when a test, the Check or a command fails and you do not know why.

1. Reproduce. Run the failing command again, exactly as before, with its output in a log file.
   - It passes now: run it 2 more times. Still passing: report it as flaky, with both outputs. Stop.
2. Read the whole output. Find the first error, not the last one. Note its file and line.
3. Read the code at that file and line, and the code that calls it.
4. Look at what changed: `git diff` and `git log --oneline -5`.
5. Write one hypothesis as one sentence: "It fails because X." Only one at a time.
6. Test the hypothesis with the smallest experiment: one log line, one assertion, one changed input. Do not fix
   anything yet.
7. The experiment disproves the hypothesis: note it as ruled out. Go to step 5.
8. The experiment confirms it. Behavior was wrong: write a test that fails because of the cause (the test-first
   procedure). A formatting or lint failure needs no test. Fix the cause, not the symptom. Make one change.
9. Run the command from step 1 again. Then run the Check.
10. Count your fixes. A fix after which the command still fails is a failed fix. Undo it before the next one. After 2
    failed fixes: stop. Do not try a third fix. Report.

When you stop, put exactly this inside your report; it counts toward its line limit:

```
blocked: <the command> fails
error: <the first error line, quoted>
tried: 1. <hypothesis> -> <change> -> <result>
       2. <hypothesis> -> <change> -> <result>
ruled out: <the hypotheses your experiments disproved>
next: <what you would try next, or what a person must decide>
```

Example:

```
blocked: the Check fails in tests/parse_test
error: "expected 3 items, got 2" at tests/parse_test line 41
tried: 1. the last item is dropped by the loop bound -> loop to the end -> same error
       2. the fixture has 2 items -> fixture with 3 items -> same error
ruled out: the parser itself (a direct call returns 3 items)
next: check how the test runner loads the fixture file
```
