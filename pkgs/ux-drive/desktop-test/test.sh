# shellcheck shell=bash
# ux-drive's desktop driver against a GTK window with planted faults and the
# same window fixed: the faults show in the AT-SPI tree and the focus walk of
# the bad one only; size, 2x scale, dark, large text, keys, status and stop
# work. Runs in the NixOS VM test (../desktop-test.nix) and on a workstation:
#   bash test.sh BAD-APP GOOD-APP OUTDIR     (ux-drive on PATH)
# Every check runs; the failures are listed at the end.
set -u
# shellcheck disable=SC2034 # bad_app: read as ${!bin}
bad_app=$1 good_app=$2 out=$3
mkdir -p "$out"
failed=()
check() { # DESCRIPTION COMMAND...
  local d=$1
  shift
  if "$@" >"$out/last" 2>&1; then echo "ok    $d"; else
    echo "FAIL  $d"
    sed 's/^/      | /' "$out/last" | tail -n 30
    failed+=("$d")
  fi
}
fails() { # EXIT REGEX COMMAND...: exits with EXIT and a line of its output matches
  local rc=0 o
  o=$("${@:3}" 2>&1) || rc=$?
  echo "$o"
  [ "$rc" = "$1" ] || {
    echo "(exit $rc, not $1)"
    return 1
  }
  grep -qE -- "$2" <<<"$o" || {
    echo "(no line matches $2)"
    return 1
  }
}
u() { ux-drive desktop "$@"; }
png_size() { # FILE -> "W H" from the PNG header
  local b
  read -ra b < <(od -An -tu1 -j16 -N8 "$1")
  echo "$(((b[0] << 24) + (b[1] << 16) + (b[2] << 8) + b[3])) $(((b[4] << 24) + (b[5] << 16) + (b[6] << 8) + b[7]))"
}
is_png() { # FILE W H
  [ "$(od -An -c -j1 -N3 "$1" | tr -d ' ')" = PNG ] || {
    echo "$1 is not a PNG"
    return 1
  }
  [ "$(png_size "$1")" = "$2 $3" ] || {
    echo "$1 is $(png_size "$1"), not $2 $3"
    return 1
  }
}
shot() { # NAME FILE W H: a screenshot that is a W x H PNG
  ux-drive desktop screenshot "$1" "$2" && is_png "$2" "$3" "$4"
}
pixel() { # FILE.ppm X Y -> "R G B" (P6, maxval 255)
  local w hdr
  w=$(sed -n 2p "$1" | cut -d' ' -f1)
  hdr=$(head -n 3 "$1" | wc -c)
  od -An -tu1 -j $((hdr + ($3 * w + $2) * 3)) -N3 "$1" | xargs
}
dark() { # FILE.ppm: the window's background (near the right edge, at the middle) is dark
  local r g b
  [ -s "$1" ] || return 2
  painted "$1" || return 2
  read -r r g b < <(pixel "$1" "$(($(sed -n 2p "$1" | cut -d' ' -f1) - 4))" 100)
  echo "background $r $g $b"
  [ $((r + g + b)) -lt 300 ]
}
painted() { # FILE.ppm: more than one colour (not an unpainted frame)
  local n
  n=$(tail -c +$(($(head -n 3 "$1" | wc -c) + 1)) "$1" | od -An -tx1 -v -w3 | sort -u | head -n 2 | wc -l)
  [ "$n" -ge 2 ] || {
    echo "$1 has one colour: nothing painted"
    return 1
  }
}
light() {
  local rc=0
  dark "$@" || rc=$?
  [ "$rc" = 1 ]
}
height() { # TREE REGEX: the height of the first line matching REGEX ("... X,Y WxH")
  grep -m1 -E -- "$2" "$1" | grep -oE '[0-9]+,[0-9]+ [0-9]+x[0-9]+' | sed 's/.*x//'
}
taller() { # TREE-A TREE-B REGEX: the element is 1.3 to 2 times as tall in B (1.5x text)
  local a b
  a=$(height "$1" "$3") b=$(height "$2" "$3")
  echo "height $a -> $b"
  [ -n "$a" ] && [ -n "$b" ] && [ $((b * 10)) -ge $((a * 13)) ] && [ $((b * 10)) -le $((a * 20)) ]
}
gone() { # NAME PGID: no process of the session's group and no session directory
  ! pgrep -g "$2" >/dev/null && [ ! -e "$dir_root/desktop-$1" ]
}
if [ -n "${XDG_RUNTIME_DIR-}" ]; then dir_root=$XDG_RUNTIME_DIR/ux-drive; else dir_root=${TMUX_TMPDIR:-/tmp}/ux-drive-$UID; fi

# Both windows at 640x400: the tree, a screenshot, the focus walk.
for app in bad good; do
  bin=${app}_app
  check "$app: start 640x400" u start "$app" -s 640x400 -- "${!bin}"
  check "$app: wait for the window in the AT-SPI tree" u wait "$app" 'button "Empty Trash"' 30
  check "$app: a11y" u a11y "$app" "$out/$app-tree.txt"
  check "$app: screenshot is a 640x400 PNG" shot "$app" "$out/$app.png" 640 400
  check "$app: focus walk, 5 Tabs" u focus "$app" 5 "$out/$app-focus"
  check "$app: a PNG per focus step" is_png "$out/$app-focus/focus-5.png" 640 400
done
check "bad: an icon button without a name" grep -qE '^ *button "" ' "$out/bad-tree.txt"
check "good: every button has a name" bash -c "grep -q 'Empty Trash' $out/good-tree.txt && ! grep -qE '^ *button \"\" ' $out/good-tree.txt"
check "bad: Cancel cannot take focus" bash -c "grep -E '^ *button \"Cancel\" ' $out/bad-tree.txt | grep -v focusable"
check "good: Cancel can take focus" bash -c "grep -E '^ *button \"Cancel\" ' $out/good-tree.txt | grep -q focusable"
check "bad: the walk never reaches Cancel" bash -c "grep -q 'button \"Empty Trash\"' $out/bad-focus/focus.txt && ! grep -q 'Cancel' $out/bad-focus/focus.txt"
check "good: the walk reaches every button" bash -c "for b in Refresh Cancel 'Empty Trash'; do grep -q \"button \\\"\$b\\\"\" $out/good-focus/focus.txt || exit 1; done"
check "good: the label's contrast is measured and at least 4.5:1" bash -c "grep -E '^ *label \"Empty the trash' $out/good-tree.txt | grep -oE 'contrast [0-9.]+:1' | awk '{ v = \$2 + 0 } END { exit !(v >= 4.5) }'"
check "keys C-q quits the app" u keys good C-q
check "status after C-q is 0" bash -c "ux-drive desktop status good 10 | grep -qx 0"
pg=$(cat "$dir_root/desktop-good/pgid" 2>/dev/null)
check "stop good" u stop good
check "stop leaves no process and no session directory" gone good "${pg:-0}"
check "stop bad" u stop bad

# A small window at 2x scale: the bad label is clipped, the good one wraps.
for app in bad good; do
  bin=${app}_app
  check "$app: start 300x260 at 2x" u start "$app" -s 300x260 --scale 2 -- "${!bin}"
  check "$app: small: wait" u wait "$app" 'button "Empty Trash"' 30
  check "$app: small: a11y" u a11y "$app" "$out/$app-small-tree.txt"
  check "$app: small: the screenshot is 600x520 (2x)" shot "$app" "$out/$app-small.png" 600 520
  check "$app: stop" u stop "$app"
done
check "bad: small: the label is clipped" grep -qE '^ *label "Empty the trash.*clipped' "$out/bad-small-tree.txt"
check "good: small: nothing is clipped" bash -c "grep -q 'Empty Trash' $out/good-small-tree.txt && ! grep -q clipped $out/good-small-tree.txt"

# Light, dark, large text, resize on the good window.
check "light: start" u start light -- "$good_app"
check "light: wait" u wait light 'button "Empty Trash"' 30
check "light: a11y" u a11y light "$out/light-tree.txt"
check "light: screenshot as PPM" u screenshot light "$out/light.ppm"
check "light: the background is light" light "$out/light.ppm"
check "resize to 500x300" u resize light 500x300
check "the screenshot after resize is 500x300" shot light "$out/resized.png" 500 300
check "light: stop" u stop light
check "dark: start" u start dark --dark -- "$good_app"
check "dark: wait" u wait dark 'button "Empty Trash"' 30
check "dark: screenshot as PPM" u screenshot dark "$out/dark.ppm"
check "dark: the background is dark" dark "$out/dark.ppm"
check "dark: stop" u stop dark
check "large text: start" u start large --large-text -- "$good_app"
check "large text: wait" u wait large 'button "Empty Trash"' 30
check "large text: a11y" u a11y large "$out/large-tree.txt"
check "large text: the label is 1.3 to 2 times as tall" taller "$out/light-tree.txt" "$out/large-tree.txt" '^ *label "Empty the trash'
check "large text: stop" u stop large

# The command's exit status, errors.
exits3() {
  local rc=0
  u start s -- sh -c "sleep 1; exit 3" || return 1
  u status s 10 | grep -qx 3 || rc=$?
  u stop s
  return $rc
}
running() {
  local rc=0
  u start r -- sleep 30 || return 1
  u status r 0 | grep -qx running || rc=$?
  u stop r
  return $rc
}
twice() {
  local rc=0
  u start t -- sleep 30 || return 1
  fails 1 "already running" u start t -- sleep 30 || rc=$?
  u stop t
  return $rc
}
times_out() {
  local rc=0
  u start w -- "$good_app" || return 1
  fails 1 "not in the tree after 2 s" u wait w NEVER 2 | grep -q "Empty Trash" || rc=$?
  u stop w
  return $rc
}
back_tab() { # S-Tab moves focus back: from Empty Trash to Cancel
  local rc=1
  u start k -- "$good_app" || return 1
  # Whether GTK focuses Refresh by itself when the window comes up depends on timing,
  # so Tab until Empty Trash has the focus. keys returns before the app has moved it: wait.
  if u wait k 'button "Empty Trash"' 30 >/dev/null; then
    for _ in 1 2 3; do
      u keys k Tab && u wait k 'button "Empty Trash" \[focusable focused' 2 2>/dev/null && rc=0 && break
    done
  fi
  [ $rc = 0 ] && u keys k S-Tab && u wait k 'button "Cancel" \[focusable focused' || rc=1
  u stop k
  return $rc
}
check "keys S-Tab moves focus back" back_tab
reader_fails() { # the reader cannot reach the AT-SPI bus: focus and wait say so
  local rc=0 d=$dir_root/desktop-f
  u start f -- "$good_app" || return 1
  u wait f 'button "Empty Trash"' 30 >/dev/null || rc=1
  pkill -g "$(<"$d/pgid")" -f "address=unix:path=$d/a11y" || rc=1 # the session's a11y bus only
  fails 1 "could not read the focused element at Tab 1" u focus f 2 "$out/f-focus" || rc=1
  fails 1 "could not read the AT-SPI tree" u wait f NEVER 2 || rc=1
  u stop f
  return $rc
}
x11_stop() { # GTK 4 on Xwayland: its tree; stop leaves no process, session dir, X socket or lock
  local rc=0 pg before x s
  before=$(ls /tmp/.X11-unix 2>/dev/null)
  u start x -e GDK_BACKEND=x11 -- "$good_app" || return 1
  u wait x 'button "Empty Trash"' 30 >/dev/null || rc=1
  pg=$(<"$dir_root/desktop-x/pgid")
  pgrep -g "$pg" -x Xwayland >/dev/null || {
    echo "no Xwayland in the session"
    rc=1
  }
  pgrep -g "$pg" -f "$good_app" >/dev/null || {
    echo "the app is not running"
    rc=1
  }
  x=$(comm -13 <(echo "$before") <(ls /tmp/.X11-unix))
  [ -n "$x" ] || {
    echo "no new X socket"
    rc=1
  }
  u stop x || rc=1
  gone x "$pg" || {
    echo "a process or the session directory is left"
    rc=1
  }
  for s in $x; do
    [ ! -e "/tmp/.X11-unix/$s" ] && [ ! -e "/tmp/.$s-lock" ] || {
      echo "/tmp/.X11-unix/$s or /tmp/.$s-lock is left"
      rc=1
    }
  done
  return $rc
}
check "a failed reader: focus and wait say so" reader_fails
check "GTK 4 on Xwayland: the tree; stop leaves nothing" x11_stop
check "status of a command that exits 3" exits3
check "status of a running command" running
check "start twice with one name fails" twice
check "a11y of no session" fails 1 "no session 'none'" u a11y none "$out/none.txt"
check "wait times out with the tree" times_out

if [ "${#failed[@]}" -gt 0 ]; then
  echo "${#failed[@]} check(s) failed:" >&2
  printf '  %s\n' "${failed[@]}" >&2
  exit 1
fi
echo "all desktop checks passed"
