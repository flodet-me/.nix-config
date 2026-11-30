---
name: verify
description: Use before any report or claim that something works, passes or is done - run the command that proves it now and quote its output.
---

<!-- adapted from github.com/obra/superpowers@22f0b463e7a5e579904dd6211a520321035526f7 (verification-before-completion), MIT, Copyright (c) 2025 Jesse Vincent: LICENSE -->

# Verify before reporting

No claim without fresh evidence.

1. List each claim the report makes (the Check passes, a criterion holds, a test fails without the change) and the
   command that proves it.
2. Run it now, in full: a run from before the last change does not count. Long ones in the background, output to a
   log.
3. Read the exit code, the failure count and the last lines. The output proves the claim: quote it. It does not:
   report the claim as failed, with the output; "almost passes" is not "passes".
4. A claim you cannot check here: `not checked: <why>`. An agent's or a reviewer's "done" is a claim too: check the
   diff yourself.

Never "should work", "probably", "looks fine": say what you ran and what it printed.
