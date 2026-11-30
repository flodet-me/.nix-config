# The two GTK 4 windows of ux-drive's desktop test, as `ux-desk-bad` and
# `ux-desk-good` (wrapped like any GTK app: typelibs, schemas, icons).
{
  stdenvNoCC,
  python3,
  gtk4,
  adwaita-icon-theme,
  gobject-introspection,
  wrapGAppsHook4,
}:
let
  python = python3.withPackages (ps: [ ps.pygobject3 ]);
in
stdenvNoCC.mkDerivation {
  name = "ux-drive-desktop-test-apps";
  src = ./.;
  nativeBuildInputs = [
    gobject-introspection
    wrapGAppsHook4
  ];
  buildInputs = [
    gtk4
    adwaita-icon-theme
  ];
  installPhase = ''
    mkdir -p $out/bin
    for app in bad good; do
      { echo "#!${python.interpreter}"; cat $app.py; } >$out/bin/ux-desk-$app
      chmod +x $out/bin/ux-desk-$app
    done
  '';
}
