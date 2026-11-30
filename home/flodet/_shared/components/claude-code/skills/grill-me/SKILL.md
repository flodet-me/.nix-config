---
name: grill-me
description: Interview the user about a goal or plan in rounds of numbered questions, each with a recommended answer, until every open decision is theirs and settled.
disable-model-invocation: true
---

<!-- adapted from github.com/mattpocock/skills@fcf0071560d32913c9d4f820e0d7ca467c881619 (grill-me, grilling), MIT, Copyright (c) 2026 Matt Pocock: LICENSE -->

# Grill me

Interview the user until you both understand the goal the same way. Map its open decisions as a **design tree**:
each decision branches into the decisions that depend on it.

- **Rounds.** The **frontier** is every decision whose prerequisites are settled. Ask the whole frontier in one
  round, then wait for the answers. A question that depends on another one still open belongs to a later round.
  Each answer reshapes the tree: recompute the frontier and ask the next round.
- **Format**, one block per question, numbered across rounds:

  ```
  **Q<n> - <title>**: <the question, with the options if there are some>

  Recommended: <your answer and why, in one line>
  ```

- **Facts are yours, decisions are the user's.** A fact the environment holds (code, files, tools, docs) you look
  up with subagents (`Explore` for code); never ask it. Only questions downstream of a running lookup wait for it.
  Put every decision to the user, even one you would make the same way.
- **Done** when the frontier is empty (every branch visited, nothing silently assumed) and the user confirms you
  share one understanding. Act on it only after that.
- **Keep the result.** From the factory: the decisions, each with the user's answer, go into the goal's entry in
  `docs/goals.md` as a `Decisions:` paragraph in place of Assumptions. Otherwise: summarize the decisions and ask
  where to keep them.
