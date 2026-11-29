# shellcheck shell=bash
# usage: foreign-configs.sh DIR: writes formatter config files into DIR (above
# the tree, which checks.formatting puts in DIR/src) and into DIR/home (HOME,
# XDG_CONFIG_HOME=DIR/home/.config). Each would change the formatting if a
# formatter read it; treefmt.toml's flags make them ignore all of them.
set -euo pipefail
d=$1
mkdir -p "$d/home/.config/ruff" "$d/home/.config/stylua" "$d/home/.config/taplo"
prettierrc='{"tabWidth": 8, "printWidth": 30, "proseWrap": "always", "singleQuote": true, "bracketSpacing": false}'
taplo=$'[formatting]\nindent_string = "\\t"\narray_auto_expand = false\narray_auto_collapse = true\ncolumn_width = 20\nalign_entries = true\n'
stylua=$'syntax = "Lua51"\ncall_parentheses = "None"\ncollapse_simple_statement = "Always"\n[sort_requires]\nenabled = true\n'
ruff=$'line-length = 20\n[format]\nquote-style = "single"\nindent-style = "tab"\n'
for c in "$d" "$d/home"; do
  echo "$prettierrc" >"$c/.prettierrc"
  printf %s "$taplo" >"$c/.taplo.toml"
  printf %s "$taplo" >"$c/taplo.toml"
  printf %s "$stylua" >"$c/stylua.toml"
  printf %s "$stylua" >"$c/.stylua.toml"
  printf %s "$ruff" >"$c/ruff.toml"
  echo 'enable=all' >"$c/.shellcheckrc"
  printf '[*]\nindent_style = tab\nindent_size = 8\nmax_line_length = 30\n' >"$c/.editorconfig"
done
printf %s "$stylua" >"$d/home/.config/stylua/stylua.toml"
printf %s "$stylua" >"$d/home/.config/stylua.toml"
printf %s "$ruff" >"$d/home/.config/ruff/ruff.toml"
printf %s "$taplo" >"$d/home/.config/taplo/taplo.toml"
echo 'enable=all' >"$d/home/.config/shellcheckrc"
