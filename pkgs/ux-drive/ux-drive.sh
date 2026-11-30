# ux-drive <kind> <verb> ...: drive a UI without a window (pkgs/ux-drive/default.nix).
# shellcheck disable=SC2154 # the store paths (cage, python, ...) come from default.nix
# term: one tmux server per session on its own socket, `-f /dev/null`, so the
# user's tmux server and config are never touched; stop waits for the server
# to be gone, so the same name can start again at once.
# desktop: a headless cage with its own XDG_RUNTIME_DIR, session bus and
# AT-SPI bus (nothing activated) and private config dirs, in a process group
# of its own; its tools are called by store path (default.nix).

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
       ux-drive desktop start NAME [-s WxH] [--scale N] [--dark] [--large-text] [-e VAR=VALUE]... -- COMMAND [ARG]...
         run COMMAND in a new headless Wayland compositor (cage; X11 apps through its Xwayland) whose
         one window fills W x H logical pixels (1280x800) at scale N (1-4: screenshots are N times
         larger); light unless --dark; --large-text scales text 1.5x (GTK 3, GTK 4, libadwaita)
       ux-drive desktop keys NAME KEY...
         xkb key names (Tab, Return or Enter, Escape, Down, F10, a, ...) with C-, S-, M- for Ctrl,
         Shift, Alt (S-Tab, C-q); after -l every argument is literal text
       ux-drive desktop wait NAME REGEX [SECONDS]
         until a line of the AT-SPI tree matches the extended REGEX (at least SECONDS, 10)
       ux-drive desktop a11y NAME FILE
         the AT-SPI tree into FILE (also printed): role "name" [desc] [states] X,Y WxH in logical
         pixels, "clipped" past the window's edge, the contrast of text elements
       ux-drive desktop focus NAME STEPS DIR
         press Tab STEPS times; DIR/focus.txt gets the focused element after each (also printed),
         DIR/focus-<step>.png the screen
       ux-drive desktop screenshot NAME FILE
         PNG, or PPM if FILE ends in .ppm
       ux-drive desktop resize NAME WxH
       ux-drive desktop status NAME [SECONDS]
         the command's exit status once it ended (waits at least 5 s); "running" and exit 1 before
       ux-drive desktop stop NAME
         kills the session's process group (compositor, buses, app) and removes its directory
Kinds: term (a TUI or CLI in tmux), desktop (a Wayland or X11 app in a headless cage).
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
  term | desktop)
    kind=$1
    shift
    ;;
  '')
    usage >&2
    exit 2
    ;;
  *) bad "unknown kind '$1': term or desktop" ;;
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
# the socket directory: yours, mode 700
private() {
  mkdir -m 700 "$sockdir" 2>/dev/null || [ -d "$sockdir" ] || die 1 "cannot create the socket directory $sockdir"
  [ -O "$sockdir" ] && [ "$(stat -c %a "$sockdir")" = 700 ] ||
    die 1 "the socket directory $sockdir must be yours with mode 700 (remove it or fix it)"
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

if [ "$kind" = desktop ]; then
  dname() { # NAME: checked, then the session's directory (sockets, config, state)
    name "$1"
    dir=$sockdir/desktop-$1
  }
  alive() { [ -s "$dir/pgid" ] && kill -0 -- "-$(<"$dir/pgid")" 2>/dev/null; }
  dneed() { alive || die 1 "no session '$session' (ux-drive desktop start $session ...)"; }
  wl() { XDG_RUNTIME_DIR=$dir WAYLAND_DISPLAY=wayland-0 "$@"; }
  wsize() { # WxH -> w h
    [[ $1 =~ ^([0-9]{2,4})x([0-9]{2,4})$ ]] || bad "size must be WxH in pixels, like 1280x800: '$1'"
    w=${BASH_REMATCH[1]} h=${BASH_REMATCH[2]}
  }
  a11y() { # MODE [ARG]...: a11y.py on the session's AT-SPI bus
    local w h s
    read -r w h s <"$dir/size"
    AT_SPI_BUS_ADDRESS=unix:path=$dir/a11y DBUS_SESSION_BUS_ADDRESS=unix:path=$dir/bus \
      GI_TYPELIB_PATH=$typelibs timeout 30 "$python" "$a11y_py" "$1" "$w" "$h" "${@:2}"
  }
  output() { # the compositor's output at w x h logical pixels and scale s
    local out
    read -r out _ < <(wl "$wlr_randr")
    wl "$wlr_randr" --output "$out" --custom-mode "$((w * s))x$((h * s))" --scale "$s" || {
      echo "ux-drive: wlr-randr could not set the output to $((w * s))x$((h * s)) at scale $s" >&2
      return 1
    }
    echo "$w $h $s" >"$dir/size"
  }
  stop_session() { # the process group, then the directory
    local pg
    if [ -s "$dir/pgid" ]; then
      pg=$(<"$dir/pgid")
      kill -TERM -- "-$pg" 2>/dev/null || true
      for _ in $(seq 50); do
        kill -0 -- "-$pg" 2>/dev/null || break
        sleep 0.1
      done
      kill -KILL -- "-$pg" 2>/dev/null || true
      for _ in $(seq 20); do
        kill -0 -- "-$pg" 2>/dev/null || break
        sleep 0.1
      done
      ! kill -0 -- "-$pg" 2>/dev/null || die 1 "process group $pg did not exit; $dir is left"
    fi
    rm -rf "$dir"
  }

  case $verb in
    start)
      dname "${1-}"
      shift
      w=1280 h=800 s=1 dark=false large=false envs=()
      while [ $# -gt 0 ]; do
        case $1 in
          -s)
            wsize "${2-}"
            shift 2
            ;;
          --scale)
            [[ ${2-} =~ ^[1-4]$ ]] || bad "--scale must be 1, 2, 3 or 4: '${2-}'"
            s=$2
            shift 2
            ;;
          --dark)
            dark=true
            shift
            ;;
          --large-text)
            large=true
            shift
            ;;
          -e)
            [[ ${2-} == [A-Za-z_]*=* ]] || bad "-e needs VAR=VALUE: '${2-}'"
            envs+=("$2")
            shift 2
            ;;
          --)
            shift
            break
            ;;
          *) bad "unexpected '$1' before -- COMMAND" ;;
        esac
      done
      [ $# -gt 0 ] || bad "missing -- COMMAND"
      # a Unix socket path has 108 bytes with its NUL; cage's is $dir/wayland-0.lock
      [ $((${#dir} + 16)) -le 107 ] ||
        die 1 "the session directory $dir is too long for a Wayland socket: a shorter NAME or XDG_RUNTIME_DIR"
      ! alive || die 1 "session '$session' is already running (ux-drive desktop stop $session)"
      private
      rm -rf "$dir"
      mkdir -m 700 "$dir" || die 1 "cannot create the session directory $dir"
      mkdir -p "$dir"/{config/gtk-3.0,config/gtk-4.0,data,state,cache}
      # light or dark: GTK 3 and GTK 4 < 4.20 read prefer-dark, GTK 4.20+ the
      # colour scheme, libadwaita only its own variable; large text: GTK 4's
      # DPI (1.5 x 96 x 1024), GTK 3's scale
      scheme=light
      ! $dark || scheme=dark
      printf '[Settings]\ngtk-application-prefer-dark-theme=%s\n' "$dark" >"$dir/config/gtk-3.0/settings.ini"
      printf '[Settings]\ngtk-application-prefer-dark-theme=%s\ngtk-interface-color-scheme=%s\n' "$dark" "$scheme" \
        >"$dir/config/gtk-4.0/settings.ini"
      ! $large || echo "gtk-xft-dpi=147456" >>"$dir/config/gtk-4.0/settings.ini"
      envs=(ADW_DEBUG_COLOR_SCHEME="prefer-$scheme" "${envs[@]}")
      ! $large || envs=(GDK_DPI_SCALE=1.5 "${envs[@]}")
      echo "$w $h $s" >"$dir/size"
      setsid "$0" desktop _session "$dir" env "${envs[@]}" "$@" </dev/null >"$dir/log" 2>&1 &
      pid=$!
      echo "$pid" >"$dir/pgid" # setsid in a child of this script: the pid is the group
      deadline 15
      until [ -S "$dir/wayland-0" ]; do
        if ! kill -0 "$pid" 2>/dev/null || [ "$(now)" -ge "$until" ]; then
          tail -n 20 "$dir/log" >&2
          stop_session
          die 1 "the compositor did not start (its log is above)"
        fi
        sleep 0.05
      done
      output || {
        stop_session
        exit 1
      }
      touch "$dir/go" # the command starts now, at its size
      ;;
    _session) # DIR COMMAND...: the session's leader, in its own process group
      dir=$1
      shift
      unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET XAUTHORITY GTK_THEME NO_AT_BRIDGE GTK_A11Y
      export XDG_RUNTIME_DIR=$dir XDG_CONFIG_HOME=$dir/config XDG_DATA_HOME=$dir/data \
        XDG_STATE_HOME=$dir/state XDG_CACHE_HOME=$dir/cache \
        DBUS_SESSION_BUS_ADDRESS=unix:path=$dir/bus AT_SPI_BUS_ADDRESS=unix:path=$dir/a11y \
        WLR_BACKENDS=headless WLR_RENDERER=pixman \
        GSETTINGS_BACKEND=keyfile GIO_USE_VFS=local GDK_DEBUG=no-portals GTK_USE_PORTAL=0
      "$dbus_daemon" --nofork --config-file="$session_conf" --address="$DBUS_SESSION_BUS_ADDRESS" &
      "$dbus_daemon" --nofork --config-file="$a11y_conf" --address="$AT_SPI_BUS_ADDRESS" &
      until [ -S "$dir/bus" ] && [ -S "$dir/a11y" ]; do sleep 0.05; done
      # by hand: activated, it would ask for a GNOME session and exit
      "$registryd" &
      exec "$cage" -d -- "$0" desktop _app "$dir" "$@"
      ;;
    _app) # DIR COMMAND...: in cage, once start set the output; records the exit status
      dir=$1
      shift
      until [ -e "$dir/go" ]; do sleep 0.05; done
      rc=0
      "$@" || rc=$?
      echo "$rc" >"$dir/exit"
      ;;
    keys)
      dname "${1-}"
      [ $# -gt 1 ] || bad "keys needs NAME KEY..."
      shift
      dneed
      literal=false
      for k in "$@"; do
        if $literal; then
          printf %s "$k" | wl "$wtype" - || die 1 "wtype could not type '$k'"
          continue
        fi
        if [ "$k" = -l ]; then
          literal=true
          continue
        fi
        down=() up=()
        while [[ $k =~ ^([CSM])-(.+)$ ]]; do
          case ${BASH_REMATCH[1]} in
            C) m=ctrl ;;
            S) m="shift" ;;
            M) m=alt ;;
          esac
          down+=(-M "$m") up+=(-m "$m")
          k=${BASH_REMATCH[2]}
        done
        case $k in
          Enter) k=Return ;;
          BSpace) k=BackSpace ;;
          Space) k=space ;;
        esac
        # xkb's Shift+Tab is ISO_Left_Tab; GTK ignores Shift with Tab itself
        [[ $k = Tab && " ${down[*]} " = *" shift "* ]] && k=ISO_Left_Tab
        wl "$wtype" "${down[@]}" -k "$k" "${up[@]}" ||
          die 1 "wtype could not send '$k' (an xkb key name: Tab, Return, Escape, Down, F10, a, ...)"
      done
      ;;
    wait)
      dname "${1-}"
      [ -n "${2-}" ] || bad "wait needs NAME REGEX [SECONDS]"
      rc=0
      grep -qE -- "$2" </dev/null 2>/dev/null || rc=$?
      [ "$rc" != 2 ] || bad "REGEX is not a valid extended regular expression: '$2'"
      deadline "${3:-10}"
      dneed
      while :; do
        # a failure while the app starts is retried; the last one is reported
        if tree=$(a11y tree 2>"$dir/a11y.err"); then
          grep -qE -- "$2" <<<"$tree" && exit 0
          read_failed=false
        else
          read_failed=true
        fi
        [ "$(now)" -lt "$until" ] || break
        sleep 0.3
      done
      if $read_failed; then
        cat "$dir/a11y.err" >&2
        die 1 "could not read the AT-SPI tree (the reader's error is above)"
      fi
      echo "$tree" >&2
      die 1 "'$2' is not in the tree after ${3:-10} s (the tree is above)"
      ;;
    a11y)
      dname "${1-}"
      [ -n "${2-}" ] || bad "a11y needs NAME FILE"
      dneed
      read -r _ _ s <"$dir/size"
      wl "$grim" -t ppm "$dir/a11y.ppm" || die 1 "grim could not take the screenshot for the contrast"
      a11y tree "$dir/a11y.ppm" "$s" >"$2" || die 1 "could not read the AT-SPI tree"
      cat "$2"
      ;;
    focus)
      dname "${1-}"
      [[ ${2-} =~ ^[0-9]{1,3}$ ]] && [ -n "${3-}" ] || bad "focus needs NAME STEPS DIR (STEPS a number)"
      dneed
      mkdir -p "$3"
      : >"$3/focus.txt"
      for i in $(seq "$2"); do
        wl "$wtype" -k Tab || die 1 "wtype could not press Tab"
        sleep 0.3 # the toolkit moves focus and redraws
        f=$(a11y focused) || die 1 "could not read the focused element at Tab $i (the reader's error is above)"
        echo "$i $f" | tee -a "$3/focus.txt"
        wl "$grim" "$3/focus-$i.png" || die 1 "grim could not take $3/focus-$i.png"
      done
      ;;
    screenshot)
      dname "${1-}"
      [ -n "${2-}" ] || bad "screenshot needs NAME FILE"
      dneed
      t=png
      [[ $2 != *.ppm ]] || t=ppm
      wl "$grim" -t "$t" "$2" || die 1 "grim could not take $2"
      ;;
    resize)
      dname "${1-}"
      wsize "${2-}"
      dneed
      read -r _ _ s <"$dir/size"
      output || exit 1
      ;;
    status)
      dname "${1-}"
      deadline "${2:-5}"
      dneed
      until [ -s "$dir/exit" ]; do
        if [ "$(now)" -ge "$until" ]; then
          echo running
          exit 1
        fi
        sleep 0.1
      done
      cat "$dir/exit"
      ;;
    stop)
      dname "${1-}"
      [ -d "$dir" ] || die 1 "no session '$session' (ux-drive desktop start $session ...)"
      stop_session
      ;;
    '') bad "missing verb after 'desktop'" ;;
    *) bad "unknown verb '$verb'" ;;
  esac
  exit 0
fi
case $verb in
  start)
    name "${1-}"
    shift
    options "$@"
    ! exists || die 1 "session '$session' is already running (ux-drive term stop $session)"
    private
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
