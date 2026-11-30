# `ux-drive`: drives a UI without a window for the `ux-reviewer` agent
# (home/flodet/_shared/components/claude-code/agents/ux-reviewer.md).
# One kind so far, `term` (a TUI or CLI in tmux). Test: ./test.nix
# (checks.<system>.scripts).
{
  writeShellApplication,
  coreutils,
  gnugrep,
  tmux,
  util-linux,
}:
writeShellApplication {
  name = "ux-drive";
  runtimeInputs = [
    coreutils
    tmux
    gnugrep
    util-linux # script: `term run --tty`
  ];
  text = builtins.readFile ./ux-drive.sh;
}
