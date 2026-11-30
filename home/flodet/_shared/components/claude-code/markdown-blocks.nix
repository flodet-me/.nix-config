# Markdown -> lines, shared by the generated rules of opencode
# (../opencode/from-claude.nix) and Codex (./codex/agents-md.nix).
# Input: `lib`. Output: a function from Markdown text to its lines, where
# a bullet, numbered item or paragraph becomes one line (its wrapped lines
# joined), so a key matches however the source wraps; blank lines,
# headings, table rows, quotes, fenced or indented code stay as they are;
# HTML comments (notes for maintainers) are dropped.
{ lib }:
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
).lines
