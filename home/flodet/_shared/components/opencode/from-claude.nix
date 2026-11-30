# opencode's agents, factory skill and global rules, generated from Claude
# Code's files (../claude-code), so the two harnesses share one text
# (docs/opencode.md, "Agents and skills"). The frontmatter is rebuilt in
# opencode's V2 format; the body is kept, with Claude Code's tool names
# replaced (`replace`) and a note on how the rest reads in opencode (`note`).
{ lib, model }:
let
  claude = ../claude-code;

  # Claude Code name -> opencode, in every generated text. checks.opencode
  # fails on a Claude Code tool name left in the output; a name no source
  # contains any more fails the evaluation (`unused`).
  mapping = {
    "`run_in_background`" = "`background: true` (shell tool)";
    "SendMessage" = "the `subagent` tool with its `sessionID`";
    "die at 10 minutes" = "die at their timeout (2 minutes)";
    ".claude/agents/" = ".opencode/agents/";
    ".claude/skills/" = ".opencode/skills/";
  };
  replace = lib.replaceStrings (lib.attrNames mapping) (lib.attrValues mapping);
  sources = lib.concatMapStrings builtins.readFile (
    [
      (claude + "/personal.md")
      (claude + "/skills/factory/SKILL.md")
    ]
    ++ map (a: claude + "/agents/${a}.md") agentNames
  );
  unused = lib.filter (from: !lib.hasInfix from sources) (lib.attrNames mapping);
  agentNames = [
    "implementer"
    "reviewer"
    "ux-reviewer"
  ];

  note = ''
    ## In opencode

    This text is shared with Claude Code; in opencode it reads as follows.

    - Bash is the `shell` tool. A command that can take longer than 2 minutes (a Check, a Gate, a build) runs with
      `background: true`: you are notified when it ends, so do not poll it.
    - Spawning an agent by name (`implementer`, `reviewer`, `ux-reviewer`) is the `subagent` tool with `agent` set to
      that name and the whole brief in `prompt`. It runs in the background and reports each time it goes idle; a
      follow-up to it is the `subagent` tool again with its `sessionID`. A subagent cannot spawn subagents.
    - Skills are loaded with the `skill` tool (`factory`). Claude Code's plugins and their skills and commands do not
      exist here (superpowers, `/consult-codex`, `/claude-obsidian:*`, `/impeccable:*`, the `run` skill): follow the
      rule's intent without them and say in your report what was skipped.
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
          kv = builtins.match "([A-Za-z]+): ?(.*)" line;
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
        # a maintainer's one-line HTML comment is not for the model
        body = lib.concatStringsSep "\n" (
          lib.filter (l: !(lib.hasPrefix "<!--" l && lib.hasSuffix "-->" l)) (lib.drop (end + 2) lines)
        );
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
        "skills" # superpowers' skills: no such skills in opencode (`note`)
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

        ${note}
        ${replace src.body}'';

  skill =
    name:
    let
      file = claude + "/skills/${name}/SKILL.md";
      src = split file;
      header = lib.head (lib.splitString "\n---\n" (builtins.readFile file));
    in
    ''
      ${replace header}
      ---

      ${note}
      ${replace src.body}'';
in
assert lib.assertMsg (
  unused == [ ]
) "opencode: mapping for ${toString unused}, which no Claude Code file contains";
{
  agents = lib.genAttrs agentNames agent;
  # consult-codex is Claude Code's only (Codex is authorized for Claude)
  skills = lib.genAttrs [ "factory" ] skill;
  # personal, this machine, what to do in a repository jail (Claude Code's rules)
  rules =
    replace (builtins.readFile (claude + "/personal.md"))
    + "\n"
    + replace (builtins.readFile (claude + "/machine.md"))
    + "\n"
    + replace (builtins.readFile (claude + "/jail.md"))
    + "\n"
    + note;
}
