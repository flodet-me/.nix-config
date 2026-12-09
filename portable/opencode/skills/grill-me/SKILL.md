---
name: grill-me
description: Interview the user about a goal or plan in rounds of numbered questions, each with a recommended answer, until every open decision is theirs and settled.
---


# Grill me

Interview the user until you both understand the goal the same way. Map its open decisions as a **design tree**: each decision branches into the decisions that depend on it.

- **Rounds.** The **frontier** is every decision whose prerequisites are settled. Ask the whole frontier in one round, then wait for the answers. A question that depends on another one still open belongs to a later round. Each answer reshapes the tree: recompute the frontier and ask the next round.
- **Format**, one block per question, numbered across rounds:

  ```
  **Q<n> - <title>**: <the question, with the options if there are some>

  Recommended: <your answer and why, in one line>
  ```

- **Facts are yours, decisions are the user's.** A fact the environment holds (code, files, tools, docs) you look up yourself (read files, run read-only commands); never ask it. Only questions downstream of a running lookup wait for it. Put every decision to the user, even one you would make the same way.
- **Done** when the frontier is empty (every branch visited, nothing silently assumed) and the user confirms you share one understanding. Act on it only after that.
- **Keep the result.** From the factory: the decisions, each with the user's answer, go into the goal's entry in `docs/goals.md` as a `Decisions:` paragraph in place of Assumptions. Otherwise: summarize the decisions and ask where to keep them.


## Procedure: grilling, step by step

Ask the user only in steps 3, 5 and 6. Never ask the user for a fact you can look up.

1. List the goal's open decisions: what it does, for whom, its limits, choices that are hard to undo. Write each as
   a question. A fact (what the code, files or tools hold) is not a question: look it up now.
2. A question is ready when every question it depends on has an answer. The ready questions are this round.
3. Ask all ready questions in one `question` tool call, in the format above (`Q<n>`, `Recommended:`), numbered on
   from the last round, and wait for the answers. The call is rejected or cancelled (`opencode run`: nobody can
   answer): go to step 7.
4. Write down each answer. Add the decisions the answers open. Go to step 2.
5. No question left: list every decision with the user's answer and ask the user to confirm it. Changes: go to
   step 2 with them.
6. Confirmed. From the factory: write the list into the goal's entry in `docs/goals.md` as a `Decisions:`
   paragraph, in place of Assumptions, and go on with the factory. Otherwise: show the list and ask where to keep it.
7. Nobody can answer: stop asking, take each recommended answer, write them as Assumptions and report that the
   planning stage was skipped.
