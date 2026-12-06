# Codex's ~/.codex/AGENTS.md, generated: Codex's own rules (./rules.md), a
# terse selection of the personal rules (../personal.md), and the shared facts
# (../machine.md, ../jail.md) verbatim; one set of facts, rendered per harness
# (ADR 0011, docs/agents.md "### Codex").
# Input: `lib`. Output: the text.
# personal.md is read as Markdown blocks (../markdown-blocks.nix, as opencode
# reads it). `pick` names a section and either `all` its bullets or keys, each
# of which must occur in exactly one bullet of that section; `cut` rewrites a
# Claude-only phrase in the picked bullets. A section, key or phrase that no
# longer matches fails the evaluation: a changed personal.md is noticed.
{ lib }:
let
  joined = import ../markdown-blocks.nix { inherit lib; };
  personal = joined (builtins.readFile ../personal.md);

  all = null;
  # sections in personal.md's order; Local first is Codex's own (./rules.md),
  # Stack's nix-ld bullet is machine.md's
  pick = [
    {
      section = "Language";
      keys = all;
    }
    {
      section = "Stack";
      keys = [ "never globally" ];
    }
    {
      # the lead, Codex consultation and the factory are Claude Code's
      section = "Deciding";
      keys = [
        "Hard-to-reverse choices"
        "Ask me only about"
      ];
    }
    {
      # the brain's vault and the personal vault are Claude Code's
      section = "Knowledge";
      keys = [
        "holds everything about itself"
        "describes itself"
        "~/brain/inbox"
      ];
    }
    {
      section = "Code";
      keys = all;
    }
    {
      section = "Done";
      keys = all;
    }
    {
      section = "Data";
      keys = all;
    }
  ];
  # terse: what Codex, the user or the project already states goes
  cut = {
    "Inside a goal you decide: design, dependencies, refactors, schema and API changes, merging into local main. " =
      "";
    " Editor settings, servers and format on save go into a committed `.nvim.lua` (`~/.nix-config/docs/neovim.md`)." =
      "";
    " The interface is enough to use the module and to judge how it integrates; its body should rarely be worth reading. Read a module's interface first, its body only when you change it or the interface leaves a question open, and then fix the interface." =
      " Read a module's interface first.";
    " other than the authorized Codex consultation for personal coding" = "";
    " Auto memory only for what the repo can't hold; a standing project rule goes into the project's CLAUDE.md instead." =
      " A standing project rule goes into the project's CLAUDE.md or AGENTS.md.";
    "To add to the brain, write" =
      "To add to the brain (`~/brain`, what is true on any project), write";
    " Never call `/claude-obsidian:save` or `wiki-ingest` yourself." = "";
  };

  bullets =
    name:
    let
      from = lib.lists.findFirstIndex (l: l == "## ${name}") null personal;
      rest = lib.drop (from + 1) personal;
      to = lib.lists.findFirstIndex (lib.hasPrefix "#") (lib.length rest) rest;
      lines = lib.filter (l: l != "") (lib.take to rest);
      # wrapped lines are joined, so anything else (a paragraph, a nested
      # bullet) would be dropped unseen
      other = lib.filter (l: !lib.hasPrefix "- " l) lines;
      found = lib.subtractLists other lines;
    in
    if from == null then
      throw "codex: personal.md has no section `## ${name}`"
    else if other != [ ] then
      throw "codex: personal.md's `## ${name}` has lines that are not bullets: ${toString other}"
    else if found == [ ] then
      throw "codex: personal.md's `## ${name}` has no bullets"
    else
      found;
  one =
    name: key:
    let
      hits = lib.filter (lib.hasInfix key) (bullets name);
    in
    if lib.length hits != 1 then
      throw "codex: key `${key}` hits ${toString (lib.length hits)} bullets of personal.md's `## ${name}`, not one"
    else
      lib.head hits;
  picked = map (p: {
    inherit (p) section;
    lines = if p.keys == all then bullets p.section else map (one p.section) p.keys;
  }) pick;
  text = lib.concatMapStrings (p: "\n## ${p.section}\n\n${lib.concatLines p.lines}") picked;
  unused = lib.filter (k: !lib.hasInfix k text) (lib.attrNames cut);
in
assert lib.assertMsg (
  unused == [ ]
) "codex: cut for ${toString unused}, which the picked personal rules no longer contain";
builtins.readFile ./rules.md
+ lib.replaceStrings (lib.attrNames cut) (lib.attrValues cut) text
+ "\n"
+ builtins.readFile ../machine.md
+ "\n"
+ builtins.readFile ../jail.md
