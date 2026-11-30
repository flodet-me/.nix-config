# ux-drive's terminal driver and the desktop driver's argument checks and
# AT-SPI reader at build time (part of checks.<system>.scripts):
# a small bash TUI driven through every verb, and a CLI run piped and in a tty.
# Every check runs; the failures are listed at the end.
{
  runCommand,
  python3,
  tmux,
  ux-drive,
}:
runCommand "ux-drive-test"
  {
    nativeBuildInputs = [
      python3 # a11y-test.py: the desktop reader against fake accessibles
      tmux # the server's pid, to see that stop ended it
      ux-drive
    ];
  }
  ''
    export HOME=$TMPDIR/home XDG_RUNTIME_DIR=$TMPDIR/run
    mkdir -p "$HOME" "$XDG_RUNTIME_DIR"
    cd "$TMPDIR"
    failed=()
    check() { # DESCRIPTION COMMAND...
      local d=$1
      shift
      if "$@" >"$TMPDIR/out" 2>&1; then echo "ok    $d"; else
        echo "FAIL  $d"
        sed 's/^/      | /' "$TMPDIR/out" | tail -n 30
        failed+=("$d")
      fi
    }
    has() { # REGEX COMMAND...: the command succeeds and a line of its output matches
      local out
      out=$("''${@:2}" 2>&1) || { echo "$out"; return 1; }
      grep -qE -- "$1" <<<"$out" || { echo "$out"; echo "(no line matches $1)"; return 1; }
    }
    fails() { # EXIT REGEX COMMAND...: exits with EXIT and a line of its output matches
      local rc=0 out
      out=$("''${@:3}" 2>&1) || rc=$?
      echo "$out"
      [ "$rc" = "$1" ] || { echo "(exit $rc, not $1)"; return 1; }
      grep -qE -- "$2" <<<"$out" || { echo "(no line matches $2)"; return 1; }
    }
    u() { ux-drive "$@"; }

    # The TUI: its size and env, a red READY, the last key; redraws on resize.
    cat >tui <<'EOF'
    #!/usr/bin/env bash
    draw() { printf '\033[H\033[2J'; echo "size $(stty size)"; echo "env NO_COLOR=''${NO_COLOR-} TERM=$TERM"; printf '\033[31mREADY\033[0m \033[38;5;196mA\033[38;2;1;2;3mB\033[44mC\033[0m\n'; echo "got: ''${key-}"; }
    trap draw WINCH
    trap 'echo bye; exit 130' INT
    draw
    while :; do IFS= read -r -n1 -t 0.2 key && draw; done
    EOF
    # The CLI: where stdout goes, a line on stderr, exit 3.
    cat >cli <<'EOF'
    #!/usr/bin/env bash
    if [ -t 1 ]; then echo "tty $(stty size)"; elif [ -p /dev/stdout ]; then echo pipe fifo; else echo pipe file; fi
    echo "oops ''${NO_COLOR-}" >&2
    exit 3
    EOF
    chmod +x tui cli
    patchShebangs tui cli

    check "--help prints the usage" has '^usage: ux-drive term start' u --help
    check "no arguments: usage on stderr, exit 2" fails 2 '^usage:' u
    check "an unknown kind names the known ones" fails 2 "unknown kind 'gui'.*term" u gui start x
    check "an unknown verb" fails 2 "unknown verb 'frob'" u term frob
    check "--help names the desktop kind" has '^ +ux-drive desktop start NAME' u --help
    check "desktop: an unknown verb" fails 2 "unknown verb 'frob'" u desktop frob
    check "desktop: a name with a slash is refused" fails 2 'NAME' u desktop start a/b -- true
    check "desktop: a bad size is refused" fails 2 'WxH' u desktop start d -s 640 -- true
    check "desktop: a scale that is not 1-4 is refused" fails 2 'scale' u desktop start d --scale 1.5 -- true
    check "desktop: no command" fails 2 'COMMAND' u desktop start d
    check "desktop: a11y of no session" fails 1 "no session 'd'" u desktop a11y d tree.txt
    check "desktop: focus needs a step count" fails 2 'STEPS' u desktop focus d x dir
    check "desktop: a session directory too long for a socket is refused" fails 1 'too long' \
      env XDG_RUNTIME_DIR=$TMPDIR/$(printf 'x%.0s' {1..90}) ux-drive desktop start d -- true
    check "desktop: the AT-SPI reader (fake accessibles)" python3 ${./a11y-test.py} ${./a11y.py}
    check "a name with a slash is refused" fails 2 'NAME' u term start a/b -- ./tui
    check "a bad size is refused" fails 2 'COLSxROWS' u term start t -s 80 -- ./tui

    check "start 80x24" u term start t -e NO_COLOR=1 -- ./tui
    check "start twice with one name fails" fails 1 "already running" u term start t -- ./tui
    check "wait until the screen matches" u term wait t '^READY'
    check "the size is 80x24" has '^size 24 80' u term capture t cap
    check "-e sets the env, TERM defaults to xterm-256color" grep -q 'env NO_COLOR=1 TERM=xterm-256color' cap.txt
    check "the plain capture has no escapes" bash -c "grep -q READY cap.txt && ! grep -q $'\e' cap.txt"
    check "the escape capture keeps the red" grep -qF $'\e[31mREADY' cap.ansi
    check "and 256 colours, truecolor, backgrounds" grep -qF $'\e[38;5;196mA\e[38;2;1;2;3mB\e[44mC' cap.ansi
    check "wait times out on a pattern that never shows" fails 1 'not on the screen after 1 s' u term wait t NEVER 1
    check "wait waits at least SECONDS (not to the next whole second)" bash -c 'for _ in 1 2 3; do s=$EPOCHREALTIME; ux-drive term wait t NEVER 1 2>/dev/null; e=$EPOCHREALTIME; [ $(( ''${e/./} - ''${s/./} )) -ge 1000000 ] || exit 1; done'
    check "wait takes decimal SECONDS" fails 1 'after 0.3 s' u term wait t NEVER 0.3
    check "wait refuses SECONDS that are not a number" fails 2 "SECONDS must be a number.*'abc'" u term wait t x abc
    check "status refuses SECONDS that are not a number" fails 2 "SECONDS must be a number.*'1s'" u term status t 1s
    check "a bad regex is named once" fails 2 'REGEX is not a valid' u term wait t '(' 1
    check "keys" u term keys t x
    check "the key reached the program" u term wait t '^got: x'
    check "keys -l with a trailing ;" u term keys t -l 'y;'
    check "the ; reached the program" u term wait t '^got: ;'
    check "a key that is only ;" bash -c "ux-drive term keys t z && ux-drive term wait t '^got: z' && ux-drive term keys t ';' && ux-drive term wait t '^got: ;'"
    check "-l 'a;' then Enter: both literal, no tmux command Enter" u term keys t -l 'a;' Enter
    check "the literal Enter reached the program" u term wait t '^got: r'
    check "resize to 60x20" u term resize t 60x20
    check "the program redrew at 60x20" u term wait t '^size 20 60'
    check "the capture is the screen now, not old frames" bash -c "ux-drive term capture t narrow >/dev/null && ! grep -q 'size 24 80' narrow.txt"
    check "status of a running command" fails 1 '^running$' u term status t 0
    check "Ctrl-C" u term keys t C-c
    check "status after Ctrl-C is 130" has '^130$' u term status t 5
    check "the screen after the exit is still readable" has 'bye$' u term capture t after
    check "the server pid" bash -c 'tmux -S "$XDG_RUNTIME_DIR/ux-drive/t.sock" -f /dev/null display-message -p "#{pid}" >server.pid && [ -s server.pid ]'
    check "stop" u term stop t
    check "status after stop: no such session" fails 1 "no session 't'" u term status t
    check "the tmux server is gone" bash -c '! kill -0 "$(cat server.pid)"'
    check "start again right after stop (no server race)" \
      bash -c 'for _ in 1 2 3 4 5; do ux-drive term start r -- sleep 9 && ux-drive term stop r || exit 1; done'
    check "a command killed by a signal" bash -c 'ux-drive term start k -- sh -c "kill -TERM \$\$" && ux-drive term status k 5 | grep -qx 143; rc=$?; ux-drive term stop k; exit $rc'

    check "the first line survives the exit note" bash -c 'ux-drive term start l -s 40x4 -- sh -c "echo l1; echo l2" && ux-drive term status l 5 && ux-drive term capture l l >/dev/null; rc=$?; ux-drive term stop l; [ $rc = 0 ] && grep -qx l1 l.txt'
    check "status names a TUI that left the alternate screen on" bash -c 'ux-drive term start a -- sh -c "printf \"\\033[?1049hX\"; exit 1" && ux-drive term status a 5 >a.out; ux-drive term stop a; grep -qx 1 a.out && grep -q "alternate screen" a.out'
    check "a restoring TUI: no alternate screen note" bash -c 'ux-drive term start b -- sh -c "printf \"\\033[?1049hX\\033[?1049l\"; exit 0" && ux-drive term status b 5 >b.out; ux-drive term stop b; [ "$(cat b.out)" = 0 ]'

    check "a start argument ending in ; is an argument" bash -c 'ux-drive term start f -- sh -c "echo \"\$@\"" sh "{}" ";" && ux-drive term status f 5 && ux-drive term capture f f >/dev/null; rc=$?; ux-drive term stop f; [ $rc = 0 ] && grep -qx "{} ;" f.txt'
    check "stop kills a command that ignores SIGHUP" bash -c 'ux-drive term start h -- sh -c "trap \"\" HUP; echo \$\$ >hup.pid; exec sleep 60" && for _ in $(seq 50); do [ -s hup.pid ] && break; sleep 0.1; done && ux-drive term stop h && sleep 0.3 && ! kill -0 "$(cat hup.pid)"'
    check "no XDG_RUNTIME_DIR: a private socket dir under TMUX_TMPDIR" bash -c 'mkdir -p tt && env -u XDG_RUNTIME_DIR TMUX_TMPDIR=$PWD/tt ux-drive term start p -- sleep 9 && env -u XDG_RUNTIME_DIR TMUX_TMPDIR=$PWD/tt ux-drive term stop p && [ "$(stat -c %a tt/ux-drive-$UID)" = 700 ]'
    check "a socket dir open to others is refused" bash -c 'mkdir -p -m 755 to/ux-drive-$UID && ! env -u XDG_RUNTIME_DIR TMUX_TMPDIR=$PWD/to ux-drive term start p -- sleep 9 2>to.err && grep -q "mode 700" to.err'

    check "run piped" has '^status 3' u term run piped -e NO_COLOR=1 -- ./cli
    check "piped: stdout is a real pipe" grep -qx 'pipe fifo' piped/stdout
    check "piped: stderr apart" grep -qx 'oops 1' piped/stderr
    check "piped: status file" grep -qx 3 piped/status
    check "run in a tty" has '^status 3' u term run tty --tty -s 60x20 -- ./cli
    check "tty: stdout is a 60x20 tty" grep -q '^tty 20 60' tty/stdout
    check "tty: stderr apart" grep -qx 'oops ' tty/stderr
    check "run without a command" fails 2 'COMMAND' u term run x

    if [ "''${#failed[@]}" -gt 0 ]; then
      echo "''${#failed[@]} check(s) failed:" >&2
      printf '  %s\n' "''${failed[@]}" >&2
      exit 1
    fi
    touch $out
  ''
