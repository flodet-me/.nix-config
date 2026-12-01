---
name: consult-codex
description: Ask Codex for an independent read-only review while Claude remains responsible for the goal, implementation, verification, and final decision. Use for a second opinion on complex or risky changes, or when the user asks for Codex.
---

# Consult Codex

Codex is a read-only consultant (personal rules, "Deciding"); you keep the plan, the changes, the tests, what its
findings mean and the final answer.

1. **When.** Complex Nix behavior, security-sensitive changes, or the user asks; not routine edits.
2. **Prompt.** Call `claude-codex-review` with one focused prompt: the goal, the acceptance criteria that matter, the
   files or diff to inspect, and "follow the repo's `AGENTS.md` and `CLAUDE.md`; do not inspect secret files or
   credentials". Keep it small enough for Codex's context.
3. **What leaves the machine.** The prompt and the code it reads go to OpenAI; the user has authorized that for
   personal coding, so don't ask again. Never put secrets, credentials or unrelated private information in it, and
   honor a project's own restriction on external processing.
4. **Limits.** Codex runs in a read-only sandbox without approval prompts: no edits, no state-changing commands, no
   other network services, no delegation. A review it cannot finish within that: report the limit, never loosen
   the sandbox.
5. **Failures**, by cause:
   - Not logged in: stop and tell the user to run `codex login`. Never inspect, request or change credentials.
   - Usage exhausted, rate-limited, no allowance, or the model unavailable to that sign-in: no retry and no other
     API key, account or model. Go on without Codex; if the second opinion mattered, tell the user what stays
     unchecked.
   - A transient service or network failure: retry once.
   - The prompt exceeds the context: cut it to the relevant criteria and files, retry once.
   - Still failing: go on without Codex and say so.
6. **Findings.** Return the actionable ones with file and line. Check each against the code and the project's rules
   before changing anything; drop unsupported or irrelevant ones and explain open disagreements to the user.

Never claim Codex reviewed anything unless its call completed and returned a review.
