usage() {
  echo "usage: jail-git-sandbox git-upload-pack|git-receive-pack PATH, or git-lfs-pre-push PATH MIRROR" >&2
  exit 2
}
[ $# -eq 2 ] || { [ $# -eq 3 ] && [ "$1" = git-lfs-pre-push ]; } || usage
case $1 in
  git-upload-pack) bind=--ro-bind-fd ;;
  git-receive-pack | git-lfs-pre-push) bind=--bind-fd ;;
  *)
    echo "jail-git-sandbox: unknown command $1" >&2
    exit 2
    ;;
esac
exec 3<"$2"
[ "$(readlink /proc/self/fd/3)" = "$2" ] || {
  echo "jail-git-sandbox: $2 is not a plain directory path" >&2
  exit 1
}
extra=()
[ -z "${GIT_PROTOCOL:-}" ] || extra=(--setenv GIT_PROTOCOL "$GIT_PROTOCOL")
cmd=(git "${1#git-}" "$2")
if [ $# -eq 3 ]; then
  # git-lfs's upload to the local remote PATH (its file:// transfer, run through
  # sh), from the mirror, read-only: no hard link from the remote into it
  { exec 4<"$3/." && [ "$(readlink /proc/self/fd/4)" = "$3" ] && mkdir -p "$3/lfs/tmp"; } || {
    echo "jail-git-sandbox: $3 is not a plain directory path" >&2
    exit 1
  }
  extra+=(--ro-bind-fd 4 "$3" --tmpfs "$3/lfs/tmp" --setenv GIT_DIR "$3" --setenv PATH @git@/bin:@gitLfs@/bin:@bash@/bin)
  cmd=(git lfs pre-push origin "$2")
fi
exec bwrap --unshare-all --die-with-parent --new-session --clearenv \
  --ro-bind /nix /nix --ro-bind-try /bin /bin --ro-bind-try /usr /usr \
  --proc /proc --dev /dev --tmpfs /tmp "$bind" 3 "$2" \
  --setenv PATH @git@/bin --setenv HOME /tmp --setenv GIT_CONFIG_NOSYSTEM 1 \
  "${extra[@]}" -- "${cmd[@]}"
