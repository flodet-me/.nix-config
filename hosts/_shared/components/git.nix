# git and git-lfs for every user, root and system services on the
# workstations: /etc/gitconfig has the LFS filter, so a clone gets the
# content and a commit stores a pointer also without home-manager's config
# (root, services, a jail's HOME). The filter, LFS's hooks and its file://
# transfer call `git-lfs` by name: a service that works on LFS repositories
# needs git-lfs on its PATH (`path = [ pkgs.git pkgs.git-lfs ]`).
{
  programs.git = {
    enable = true;
    lfs.enable = true;
  };
}
