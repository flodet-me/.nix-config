---
name: debugging
description: Use when a test, the Check or a command fails, or the user reports wrong behavior, and the cause is not known - find the root cause before changing anything.
---

<!-- adapted from github.com/obra/superpowers@22f0b463e7a5e579904dd6211a520321035526f7 (systematic-debugging), MIT, Copyright (c) 2025 Jesse Vincent: LICENSE -->

# Debugging

No fix without the root cause.

1. **Reproduce** exactly, output to a log. It passes now: run it twice more; still passing, report it as flaky.
2. **Read the first error**, not the last, and the code at its file and line and its callers. Look at what changed
   (`git diff`, `git log`). Find similar code that works and list every difference from the broken one.
3. **One hypothesis** in one sentence ("it fails because X"), tested by the smallest experiment (a log line, an
   assertion, one changed input) before any fix. Disproved: note it, next hypothesis.
4. **Confirmed:** a test that fails because of the cause (`test-first`), then one change that fixes the cause, not
   the symptom. Rerun the command, then the Check.
5. A fix after which it still fails is undone before the next. **After two failed fixes, stop**: the design or your
   picture of it is wrong. Report the command, the first error line, each hypothesis with its change and result, what
   is ruled out and what you would try next.
