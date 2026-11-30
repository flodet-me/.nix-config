# opencode's agents, factory skill and global rules, generated from Claude
# Code's files (../claude-code): one set of facts, rendered for a 27B model
# (docs/opencode.md, "Agents and skills"; ADR 0011).
# Inputs: `lib`; `model`, the opencode model id the agents run on.
# Output: { agents.<name> = text; skills.<name> = text; rules = text; }, the
# Markdown files for ~/.config/opencode (agents/, skills/, AGENTS.md).
# The frontmatter is rebuilt in opencode's V2 format; the body is read as
# Markdown blocks (a bullet, numbered item or paragraph with its wrapped lines
# joined), blocks that exist only for Claude Code are dropped or rewritten
# (`blocks`), Claude Code's names and phrases replaced (`mapping`), and
# step-by-step procedures (./qwen) appended. Every key must match its source,
# or the evaluation fails: a changed source is noticed, never silently passed.
{ lib, model }:
let
  claude = ../claude-code;

  # Claude Code name or phrase -> opencode, in every generated text (after
  # `blocks`, on joined lines). checks.opencode fails on a Claude Code tool
  # name, plugin or language name left in the output.
  mapping = {
    "`run_in_background`" = "`background: true` (shell tool)";
    "SendMessage" = "the `subagent` tool with its `sessionID`";
    "die at 10 minutes" = "die at their timeout (2 minutes)";
    # a project's .claude files are read by hand (`note`), .opencode's load
    ".claude/agents/`" = ".claude/agents/` or `.opencode/agents/`";
    ".claude/skills/`" = ".claude/skills/` or `.opencode/skills/`";
    # Codex, the brain (claude-obsidian), superpowers, impeccable and the
    # `run` skill exist only in Claude Code: their phrases go
    " The user has authorized Claude to consult Codex using the user's OpenAI subscription; this does not require another confirmation." =
      "";
    "external actions other than the authorized Codex consultation for personal coding" =
      "external actions";
    " (\"grill me\", \"plan it with me\": follow `~/.claude/skills/grill-me/SKILL.md`, not superpowers' `brainstorming`)" =
      " (the `grill-me` skill)";
    # grill-me is Claude Code's user-only skill, read by path; opencode loads it
    "read `~/.claude/skills/grill-me/SKILL.md` and follow it" =
      "load the `grill-me` skill and follow it";
    "up with subagents (`Explore` for code)" = "up yourself (read files, run read-only commands)";
    "Auto memory only for what the repo can't hold; a standing project rule goes into the project's CLAUDE.md instead." =
      "A standing project rule goes into the project's CLAUDE.md.";
    "open questions, brain drafts, risks" = "open questions, risks";
    "If the goal smells like a known problem class, `/claude-obsidian:wiki-query quick: <question>` (the brain's hot.md is already in context). " =
      "";
    ", relevant brain lessons" = "";
    ", brain drafts to ingest" = "";
    "(Not the subagent `isolation` option: the factory needs its own branch name and path to resume.) " =
      "";
    "README, `run` skill or code" = "README or code";
    "the `run` skill or Playwright MCP" = "Playwright MCP";
    "Playwright, the `run` skill, or what" = "Playwright, or what";
    "; in a project that enables impeccable, UI work goes through `/impeccable:impeccable` (keep `\"telemetry\": false` in its `.impeccable/config.json`)" =
      "";
    " and runs impeccable's audit" = "";
    "the Check command, the project's reserved rules and relevant lessons" =
      "the Check command and the project's reserved rules"; # brain lessons
    "5. Stop everything you started" = "4. Stop everything you started"; # step 4 was impeccable's
    "with `superpowers:systematic-debugging`" = "with the debugging procedure below";
    # the factory one item and one subagent at a time (ADR 0011)
    " Two may be built in parallel only when they touch disjoint directories; merges and Gates still run one at a time." =
      "";
    "spawn `ux-reviewer` at the same time with the same" =
      "spawn `ux-reviewer` after the reviewer has reported, with the same";
  };
  replace = lib.replaceStrings (lib.attrNames mapping) (lib.attrValues mapping);

  # A block that contains the key -> null (dropped) or this block instead.
  blocks = {
    "/consult-codex" = null;
    "claude-obsidian vault" = null;
    "~/brain/inbox" = null;
    "superpowers skills, don't invoke them" = null;
    "/impeccable:impeccable audit" = null;
  };

  # Markdown -> lines: a bullet, numbered item or paragraph becomes one line
  # (its wrapped lines joined), so a key matches however the source wraps;
  # blank lines, headings, table rows, quotes, fenced or indented code stay
  # as they are; HTML comments (notes for maintainers) are dropped.
  joined =
    text:
    (lib.foldl'
      (
        acc: line:
        let
          fence = builtins.match " *```.*" line != null;
          start = builtins.match " *([-*]|[0-9]+\\.) .*" line != null;
          comment = acc.comment || (!acc.fenced && lib.hasPrefix "<!--" (lib.trim line));
          verbatim =
            acc.fenced
            || fence
            || line == ""
            || builtins.match " *(#|\\||>).*" line != null
            || (!acc.open && !start && lib.hasPrefix "    " line);
        in
        if comment then
          acc
          // {
            comment = !lib.hasInfix "-->" line;
            open = false;
          }
        else
          {
            comment = false;
            fenced = if fence then !acc.fenced else acc.fenced;
            open = !verbatim;
            lines =
              if acc.open && !verbatim && !start then
                lib.init acc.lines ++ [ "${lib.last acc.lines} ${lib.trim line}" ]
              else
                acc.lines ++ [ line ];
          }
      )
      {
        comment = false;
        fenced = false;
        open = false;
        lines = [ ];
      }
      (lib.splitString "\n" text)
    ).lines;
  # `blocks` applied (a line that two keys hit is an error), no two blank
  # lines in a row
  kept =
    text:
    lib.foldl'
      (acc: line: if line == "" && acc != [ ] && lib.last acc == "" then acc else acc ++ [ line ])
      [ ]
      (
        lib.concatMap (
          line:
          let
            hit = lib.filter (k: lib.hasInfix k line) (lib.attrNames blocks);
          in
          if hit == [ ] then
            [ line ]
          else if lib.length hit > 1 then
            throw "opencode: blocks keys ${toString hit} all hit one block: ${line}"
          else if blocks.${lib.head hit} == null then
            [ ]
          else
            [ blocks.${lib.head hit} ]
        ) (joined text)
      );
  # no trailing spaces (a phrase that `mapping` removes can leave one)
  rstrip = line: lib.head (builtins.match "(.*[^ ]|) *" line);
  render =
    text:
    lib.concatMapStringsSep "\n" rstrip (
      lib.splitString "\n" (replace (lib.concatStringsSep "\n" (kept text)))
    );

  files = [
    (claude + "/personal.md")
    (claude + "/machine.md")
    (claude + "/jail.md")
    (claude + "/skills/factory/SKILL.md")
    (claude + "/skills/grill-me/SKILL.md")
  ]
  ++ map (a: claude + "/agents/${a}.md") agentNames;
  unusedBlocks = lib.filter (
    k: !lib.any (f: lib.any (lib.hasInfix k) (joined (builtins.readFile f))) files
  ) (lib.attrNames blocks);
  unused = lib.filter (
    from: !lib.any (f: lib.hasInfix from (lib.concatStringsSep "\n" (kept (builtins.readFile f)))) files
  ) (lib.attrNames mapping);
  agentNames = [
    "implementer"
    "reviewer"
    "ux-reviewer"
  ];

  # Step-by-step procedures in place of the superpowers skills Claude Code's
  # agents preload, and the factory's linear checklist (ADR 0011).
  procedures = {
    implementer = [
      "test-first"
      "debugging"
      "verify"
    ];
    reviewer = [ "verify" ];
    ux-reviewer = [ ];
    factory = [
      "verify"
      "factory"
    ];
    grill-me = [ "grill" ];
  };
  supplement =
    name: lib.concatMapStrings (p: "\n" + builtins.readFile (./qwen + "/${p}.md")) procedures.${name};

  # Only at the end of AGENTS.md, which every session and subagent gets.
  note = ''
    ## In opencode

    What the names in these rules mean here:

    - Bash is the `shell` tool. A command that can take longer than 2 minutes (a Check, a Gate, a build) runs with
      `background: true`: you are notified when it ends, so do not poll it.
    - Spawning an agent by name (`implementer`, `reviewer`, `ux-reviewer`) is the `subagent` tool with `agent` set to
      that name and the whole brief in `prompt`. It runs in the background and reports each time it goes idle; a
      follow-up to it is the `subagent` tool again with its `sessionID`. A subagent cannot spawn subagents.
    - Skills are loaded with the `skill` tool (`factory`, `grill-me`).
    - Playwright MCP tools (`browser_resize`, `browser_take_screenshot`, ...) are called through the `execute` tool
      (Code Mode), by the exact path its tool catalog shows.
    - A project's `CLAUDE.md` (its rules, its `## Factory` section) applies here too: read it, opencode loads only
      `AGENTS.md` by itself. Likewise the agents and skills in a project's `.claude` directory (an agent of the same
      name there replaces the global one; the Skills line of `## Factory` may name a skill there) are not loaded:
      read such a file and follow it, and give a subagent the text of its override in its prompt.
    - In `opencode run` nobody can answer a question or a permission that asks: it is rejected. Continue without it
      and report it.
  '';

  # "---\n<frontmatter>\n---\n<body>" -> { fields; body; }; fields: `key: value`
  # lines, `  - item` lines make the key above them a list.
  split =
    file:
    let
      lines = lib.splitString "\n" (builtins.readFile file);
      end = lib.lists.findFirstIndex (l: l == "---") null (lib.tail lines);
      field =
        acc: line:
        let
          kv = builtins.match "([A-Za-z-]+): ?(.*)" line;
          item = builtins.match "  - (.*)" line;
          prev = acc.fields.${acc.key} or "";
        in
        if kv != null then
          {
            key = builtins.elemAt kv 0;
            fields = acc.fields // {
              ${builtins.elemAt kv 0} = builtins.elemAt kv 1;
            };
          }
        else if item != null then
          acc
          // {
            fields = acc.fields // {
              ${acc.key} = (if lib.isList prev then prev else [ ]) ++ [ (builtins.elemAt item 0) ];
            };
          }
        else
          throw "opencode: cannot read frontmatter line `${line}` of ${toString file}";
    in
    if lib.head lines != "---" || end == null then
      throw "opencode: ${toString file} has no frontmatter"
    else
      {
        fields =
          (lib.foldl' field {
            key = null;
            fields = { };
          } (lib.sublist 0 end (lib.tail lines))).fields;
        body = lib.concatStringsSep "\n" (lib.drop (end + 2) lines);
      };

  # Claude Code's tool names -> opencode's permission actions
  actions = {
    Edit = "edit";
    Write = "edit";
    NotebookEdit = "edit";
    Bash = "shell";
    WebFetch = "webfetch";
    WebSearch = "websearch";
  };
  agent =
    name:
    let
      src = split (claude + "/agents/${name}.md");
      f = src.fields;
      unknown = lib.subtractLists [
        "name"
        "description"
        "model"
        "maxTurns"
        "disallowedTools"
        "skills" # superpowers' skills: ./qwen procedures instead (`procedures`)
      ] (lib.attrNames f);
      denied = lib.unique (
        map (
          t: actions.${t} or (throw "opencode: agent ${name}: no opencode action for Claude tool ${t}")
        ) (lib.filter (t: t != "") (lib.splitString ", " (f.disallowedTools or "")))
      );
      # opencode appends agent rules after the global ones: only `*` of one
      # action here, never `* *`, which would lift the global asks
      permissions =
        if denied == [ ] then
          [
            {
              action = "edit";
              resource = "*";
              effect = "allow";
            }
          ]
        else
          map (action: {
            inherit action;
            resource = "*";
            effect = "deny";
          }) denied;
      json = builtins.toJSON; # valid YAML, safe for any description
    in
    if unknown != [ ] then
      throw "opencode: agent ${name}: no mapping for frontmatter ${toString unknown}"
    else if (f.name or name) != name then
      throw "opencode: agent ${name}: name ${f.name} is not its file name"
    else if (f.model or "inherit") != "inherit" then
      throw "opencode: agent ${name}: model ${f.model}: only `inherit` maps (to ${model})"
    else
      ''
        ---
        description: ${json (replace f.description)}
        mode: subagent
        model: ${json model}
        ${lib.optionalString (f ? maxTurns) "steps: ${f.maxTurns}"}
        permissions: ${json permissions}
        ---

        ${render src.body}
        ${supplement name}'';

  skill =
    name:
    let
      file = claude + "/skills/${name}/SKILL.md";
      src = split file;
      # disable-model-invocation (Claude Code's user-only grill-me) dropped:
      # opencode's factory loads the skill itself
      header = lib.concatStringsSep "\n" (
        lib.filter (l: !lib.hasPrefix "disable-model-invocation:" l) (
          lib.splitString "\n" (lib.head (lib.splitString "\n---\n" (builtins.readFile file)))
        )
      );
      body = render src.body;
      # a skill's checklist quotes the skill: each `...` it holds (a
      # command, a heading) must still be in the skill's text, unless it is
      # opencode's own
      own = [
        "AGENTS.md"
        "subagent"
        "sessionID"
        "$logs/gate-main.log"
        "$logs/<item>-check.log"
        "git -C \"$wt\" merge-base --is-ancestor main HEAD"
        "blocking" # the reviewers' mark
        "blocked" # an item's status
        "opencode run"
        "question" # opencode's question tool
      ];
      # and the limits it restates, as the skill words them
      restated =
        {
          factory = [
            "last 30 lines"
            "Two failed rounds, or six Check runs"
            "two items in a row end blocked"
            "the same Gate failure returns after a fix"
          ];
        }
        .${name} or [ ];
      checklist = builtins.readFile (
        {
          factory = ./qwen/factory.md;
          grill-me = ./qwen/grill.md;
        }
        .${name}
      );
      # a span wrapped over two lines is one span
      oneLine =
        q:
        lib.concatStringsSep " " (
          lib.filter (w: lib.isString w && w != "") (builtins.split "[[:space:]]+" q)
        );
      quoted = map (m: oneLine (lib.head m)) (
        lib.filter lib.isList (builtins.split "`([^`]+)`" checklist)
      );
      stale =
        lib.filter (q: !lib.hasInfix q body && !lib.elem q own) quoted
        ++ lib.filter (r: !lib.hasInfix r body || !lib.hasInfix r (oneLine checklist)) restated;
    in
    assert lib.assertMsg (stale == [ ])
      "opencode: the qwen checklist of ${name} quotes ${toString stale}, which the skill no longer contains";
    ''
      ${replace header}
      ---

      ${body}
      ${supplement name}'';
in
assert lib.assertMsg (
  unused == [ ]
) "opencode: mapping for ${toString unused}, which no Claude Code file contains";
assert lib.assertMsg (
  unusedBlocks == [ ]
) "opencode: blocks rule for ${toString unusedBlocks}, which no Claude Code file contains";
{
  agents = lib.genAttrs agentNames agent;
  # consult-codex is Claude Code's only (Codex is authorized for Claude)
  skills = lib.genAttrs [
    "factory"
    "grill-me"
  ] skill;
  # personal, this machine, what to do in a repository jail (Claude Code's rules)
  rules =
    lib.concatMapStrings (f: render (builtins.readFile (claude + "/${f}")) + "\n") [
      "personal.md"
      "machine.md"
      "jail.md"
    ]
    + note;
}
