# ux-drive <kind> <verb> ...: drive a UI without a window (pkgs/ux-drive/default.nix).
# term: one tmux server per session on its own socket, `-f /dev/null`, so the
# user's tmux server and config are never touched; stop waits for the server
# to be gone, so the same name can start again at once.

usage() {
  cat <<'EOF'
usage: ux-drive term start NAME [-s COLSxROWS] [-e VAR=VALUE]... -- COMMAND [ARG]...
         run COMMAND in a new terminal (80x24, TERM=xterm-256color unless -e TERM=...)
       ux-drive term keys NAME KEY...
         tmux key names (Enter, Escape, Tab, Up, C-c, F1, ...); after -l every argument is literal
         text, so send Enter in its own keys call
       ux-drive term wait NAME REGEX [SECONDS]
         until a line of the screen matches the extended REGEX (at least SECONDS, 10; 0.5 works);
         fails with the screen
       ux-drive term capture NAME FILE
         the screen: FILE.txt plain (also printed), FILE.ansi with the colour escapes
       ux-drive term resize NAME COLSxROWS
       ux-drive term status NAME [SECONDS]
         the command's exit status once it ended (waits at least 5 s; 128+N after signal N), and a
         line if it left the alternate screen on; prints "running" and exits 1 while it runs
       ux-drive term stop NAME
         kills the command's process group and the session's tmux server
       ux-drive term run DIR [--tty] [-s COLSxROWS] [-e VAR=VALUE]... -- COMMAND [ARG]...
         run COMMAND to its end (60 s at most), stdin /dev/null, stdout a real pipe (--tty: a
         terminal, lines end in \r\n); writes DIR/stdout, DIR/stderr (always a file), DIR/status
Kinds: term (a TUI or CLI in tmux). Linux desktop and Windows come later.
EOF
}
die() { # EXIT MESSAGE
  echo "ux-drive: $2" >&2
  exit "$1"
}
bad() { die 2 "$1 (ux-drive --help)"; }

case ${1-} in
  -h | --help | help)
    usage
    exit 0
    ;;
  term) shift ;;
  '')
    usage >&2
    exit 2
    ;;
  *) bad "unknown kind '$1': only 'term' so far" ;;
esac
verb=${1-}
[ $# -gt 0 ] && shift

# private: the sockets give control of the sessions
if [ -n "${XDG_RUNTIME_DIR-}" ]; then sockdir=$XDG_RUNTIME_DIR/ux-drive; else sockdir=${TMUX_TMPDIR:-/tmp}/ux-drive-$UID; fi
name() { # NAME: checked, then the session's tmux
  [[ ${1-} =~ ^[A-Za-z0-9_-]{1,40}$ ]] || bad "NAME must be 1-40 letters, digits, - or _: '${1-}'"
  session=$1
  sock=$sockdir/$1.sock
}
tm() { tmux -S "$sock" -f /dev/null "$@"; }
exists() { tm has-session -t "$session" 2>/dev/null; }
need() { exists || die 1 "no session '$session' (ux-drive term start $session ...)"; }
size() { # COLSxROWS -> cols rows
  [[ $1 =~ ^([0-9]{1,3})x([0-9]{1,3})$ ]] || bad "size must be COLSxROWS, like 80x24: '$1'"
  cols=${BASH_REMATCH[1]} rows=${BASH_REMATCH[2]}
}
# [-s COLSxROWS] [-e VAR=VALUE]... [--tty] -- COMMAND...: sets cols rows envs tty cmd
options() {
  cols=80 rows=24 tty=false envs=(TERM=xterm-256color)
  while [ $# -gt 0 ]; do
    case $1 in
      -s)
        size "${2-}"
        shift 2
        ;;
      -e)
        [[ ${2-} == [A-Za-z_]*=* ]] || bad "-e needs VAR=VALUE: '${2-}'"
        envs+=("$2")
        shift 2
        ;;
      --tty)
        tty=true
        shift
        ;;
      --)
        shift
        break
        ;;
      *) bad "unexpected '$1' before -- COMMAND" ;;
    esac
  done
  [ $# -gt 0 ] || bad "missing -- COMMAND"
  cmd=("$@")
}
# [-e]: the screen now; after the exit one line more: tmux's "Pane is dead" note scrolled it up
screen() {
  local from=0
  [ "$(tm display-message -p -t "$session" '#{pane_dead}')" != 1 ] || from=-1
  tm capture-pane -p "$@" -S "$from" -t "$session"
}
now() { echo "${EPOCHREALTIME//[!0-9]/}"; } # microseconds
# SECONDS (whole or decimal) -> until, in microseconds from now
deadline() {
  [[ $1 =~ ^([0-9]{1,5})(\.([0-9]{1,6}))?$ ]] || bad "SECONDS must be a number like 10 or 0.5: '$1'"
  local frac=${BASH_REMATCH[3]}000000
  until=$(($(now) + 10#${BASH_REMATCH[1]} * 1000000 + 10#${frac:0:6}))
}
# tmux takes an argument ending in ";" as a command separator: escape it as "\;"
esc() {
  escaped=()
  local a
  for a in "$@"; do
    [[ $a != *';' ]] || a=${a%;}'\;'
    escaped+=("$a")
  done
}

case $verb in
  start)
    name "${1-}"
    shift
    options "$@"
    ! exists || die 1 "session '$session' is already running (ux-drive term stop $session)"
    mkdir -m 700 "$sockdir" 2>/dev/null || [ -d "$sockdir" ] || die 1 "cannot create the socket directory $sockdir"
    [ -O "$sockdir" ] && [ "$(stat -c %a "$sockdir")" = 700 ] ||
      die 1 "the socket directory $sockdir must be yours with mode 700 (remove it or fix it)"
    esc "$PWD" env -u TMUX -u TMUX_PANE "${envs[@]}" "${cmd[@]}"
    # remain-on-exit: the screen and the exit status stay readable after the end
    tm start-server \; set-option -g remain-on-exit on \; set-option -g history-limit 10000 \; \
      new-session -d -s "$session" -x "$cols" -y "$rows" -c "${escaped[@]:0:1}" -- "${escaped[@]:1}"
    ;;
  keys)
    name "${1-}"
    [ $# -gt 1 ] || bad "keys needs NAME KEY..."
    need
    esc "${@:2}"
    tm send-keys -t "$session" "${escaped[@]}"
    ;;
  wait)
    name "${1-}"
    [ -n "${2-}" ] || bad "wait needs NAME REGEX [SECONDS]"
    rc=0
    grep -qE -- "$2" </dev/null 2>/dev/null || rc=$?
    [ "$rc" != 2 ] || bad "REGEX is not a valid extended regular expression: '$2'"
    deadline "${3:-10}"
    need
    while :; do
      screen | grep -qE -- "$2" && exit 0
      [ "$(now)" -lt "$until" ] || break
      sleep 0.1
    done
    screen >&2
    die 1 "'$2' is not on the screen after ${3:-10} s (the screen is above)"
    ;;
  capture)
    name "${1-}"
    [ -n "${2-}" ] || bad "capture needs NAME FILE"
    need
    screen >"$2.txt"
    screen -e >"$2.ansi"
    cat "$2.txt"
    ;;
  resize)
    name "${1-}"
    size "${2-}"
    need
    tm resize-window -t "$session" -x "$cols" -y "$rows"
    ;;
  status)
    name "${1-}"
    deadline "${2:-5}"
    need
    while [ "$(tm display-message -p -t "$session" '#{pane_dead}')" != 1 ]; do
      if [ "$(now)" -ge "$until" ]; then
        echo running
        exit 1
      fi
      sleep 0.1
    done
    IFS=: read -r code sig alt < <(tm display-message -p -t "$session" '#{pane_dead_status}:#{pane_dead_signal}:#{alternate_on}')
    if [ -n "$sig" ]; then echo $((128 + sig)); else echo "$code"; fi
    [ "$alt" != 1 ] || echo "alternate screen still on: the terminal was not restored"
    ;;
  stop)
    name "${1-}"
    need
    # kill-server only hangs up: a command that ignores SIGHUP would outlive it
    IFS=: read -r dead pid < <(tm display-message -p -t "$session" '#{pane_dead}:#{pane_pid}')
    if [ "$dead" != 1 ]; then kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true; fi
    tm kill-server
    for _ in $(seq 50); do
      tm list-sessions >/dev/null 2>&1 || {
        rm -f "$sock"
        exit 0
      }
      sleep 0.1
    done
    die 1 "the tmux server on $sock did not exit within 5 s"
    ;;
  run)
    dir=${1-}
    [ -n "$dir" ] && [ "$dir" != -- ] || bad "run needs DIR [--tty] ... -- COMMAND"
    shift
    options "$@"
    mkdir -p "$dir"
    code=0
    if $tty; then
      # script(1): stdin and stdout on a terminal of the given size, stderr to a file
      printf -v line '%q ' "${cmd[@]}"
      printf -v setup 'stty cols %d rows %d; export %s; exec timeout --foreground 60 %s 2>%q' \
        "$cols" "$rows" "$(printf '%q ' "${envs[@]}")" "$line" "$dir/stderr"
      SHELL=$BASH script -q -e -c "$setup" /dev/null </dev/null >"$dir/stdout" || code=$?
      echo "$code" >"$dir/status"
    else
      # a real pipe (some programs check for a FIFO, not only for "not a tty")
      {
        env "${envs[@]}" timeout --foreground 60 "${cmd[@]}" </dev/null 2>"$dir/stderr" || code=$?
        echo "$code" >"$dir/status"
      } | cat >"$dir/stdout"
      code=$(<"$dir/status")
    fi
    note=
    [ "$code" != 124 ] || note=" (timed out after 60 s)"
    echo "status $code$note; stdout $(wc -c <"$dir/stdout") bytes, stderr $(wc -c <"$dir/stderr") bytes in $dir"
    ;;
  '') bad "missing verb after 'term'" ;;
  *) bad "unknown verb '$verb'" ;;
esac
