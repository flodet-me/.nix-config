## Procedure: test first

Use it for every new behavior and every bug fix. One behavior at a time.

1. Write the behavior as one sentence: "When X, then Y."
2. Find how the project runs its tests: its `CLAUDE.md`, `AGENTS.md`, docs or dev shell name the command. Use that
   command. Do not invent one.
3. Write one test for that behavior. The test calls the real code. Use a fake only for what cannot run here (a
   network service, hardware).
4. Run only that test.
5. Read the failure. It must fail because the behavior is missing: an assertion fails, or the code it calls does not
   exist yet.
   - The test passes: it does not test the new behavior. Change the test. Go to step 4.
   - It fails for another reason (a typo, a wrong path, a missing fixture): fix the test. Go to step 4.
6. Write the smallest code that makes this test pass. No extra options. No code for later.
7. Run the test again. It must pass. It fails: fix the code, not the test, and repeat step 7. Still failing after 2
   fixes: follow the debugging procedure.
8. Run the whole test suite or the Check. Everything must pass. Another test fails: follow the debugging procedure.
9. Clean up names and duplication. Run the suite again. It must still pass.
10. Commit. Next behavior: go to step 1.

Stop and report when the test does not fail for the right reason after 3 tries, or when the behavior cannot be tested
here. Say why, and how you checked it instead.

Put one line per behavior inside your report; these lines count toward its line limit:

```
test: <file> <test name> | red: <the failure you saw> | green: <the pass line>
```

Example:

```
test: tests/parse_test rejects_empty_input | red: expected an error, got none | green: 1 passed, 0 failed
```
