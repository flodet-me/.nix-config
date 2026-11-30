---
name: test-first
description: Use for every new behavior and bug fix, before writing the code - one failing test, watched failing for the right reason, then the smallest code that passes.
---

<!-- adapted from github.com/obra/superpowers@22f0b463e7a5e579904dd6211a520321035526f7 (test-driven-development), MIT, Copyright (c) 2025 Jesse Vincent: LICENSE -->

# Test first

No production code without a test that failed first. One behavior at a time:

1. **Red.** Write one test for the behavior, named after it, calling the real code (a fake only for what cannot run
   here). Run it with the project's own test command (its `CLAUDE.md`, `AGENTS.md`, docs or dev shell name it).
2. **Watch it fail for the right reason:** the behavior is missing, not a typo or a broken fixture. It passes: it
   tests nothing new; change the test. Name the production change that would make it fail.
3. **Green.** The smallest code that passes it; no options or code for later. Still red: fix the code, not the test.
4. **Whole suite** (or the Check): everything passes, output clean. Another test fails: fix it now, or name it in
   your report.
5. **Refactor** names and duplication, still green. Commit. Next behavior.

Code written before its test: delete it and start from the test. A bug fix starts with a test that reproduces the bug.
Configuration and generated files need no unit test; check them by evaluating or building them.

The test cannot fail for the right reason after three tries, or the behavior cannot be tested here: stop and say why
and how you checked it instead.
