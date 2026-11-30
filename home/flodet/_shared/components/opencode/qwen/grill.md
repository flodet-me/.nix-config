## Procedure: grilling, step by step

Ask questions only in step 3 and step 5. Never ask the user for a fact you can look up.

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
