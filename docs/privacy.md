# Privacy: telemetry

This config sends as little usage data to vendors as it can without breaking
things. Most of it needs nothing from you. Read this page when an app seems
to phone home, or before you add a tool that has telemetry.

## What you do yourself

- **Proprietary apps** have no off switch in config: Discord, Spotify, Steam,
  Android Studio, Ledger Live. Check their in-app privacy settings once.
  At home, moon's DNS lists block part of their trackers.
- **Away from home** moon's DNS does not apply. Mullvad's DNS can block
  trackers too:
  ```sh
  mullvad dns set default --block-ads --block-trackers
  ```
- **VS Code itself** is Microsoft's build. VSCodium (`pkgs.vscodium`) is the
  same editor without the Microsoft parts, but some extensions only work in
  VS Code.
- **Time zone and night light**: location services are off, so set GNOME's
  time zone and night light schedule by hand.
- **A new tool with telemetry**: add its opt-out variable to
  `hosts/_shared/components/privacy.nix`, or its setting to the app's module
  (table below).

## What is turned off

Three layers:

| Layer             | Where                                                                                        | What                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| ----------------- | -------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Opt-out variables | `hosts/_shared/components/privacy.nix` (all hosts)                                           | The specific switches of Claude Code (error reports only), .NET, PowerShell, Azure, vcpkg, Next/Nuxt/Astro/Gatsby/Storybook/Turbo/Angular, Scarf, Hugging Face, HashiCorp, AWS SAM. Set for login sessions and systemd services.                                                                                                                                                                                                                                        |
| App settings      | `firefox.nix` (enforced policies + prefs), `vscode.nix`, `claude-code/settings.json` (`env`) | Firefox: telemetry, studies, crash reports, sponsored content, AI features off, locked. VS Code: telemetry, experiments, online lookups, update checks and AI features off. Claude Code: error reports off. opencode: only the configured Qwen server, no model catalog fetch, sharing or update check ([opencode.md](opencode.md)). pi: only the configured Qwen server, no startup network traffic or telemetry; `/share` by hand uploads a session ([pi.md](pi.md)). |
| Network           | `hosts/moon/dns.nix`                                                                         | Everything using moon as DNS: ads/trackers (StevenBlack, plus its fake-news list) and device/OS telemetry (hagezi "native" lists: Windows/Office, Samsung, LG, Amazon, Apple, Xiaomi, TikTok). Covers what can't be configured: smart TVs, phones, proprietary apps.                                                                                                                                                                                                    |

Also off:

- Location services (geoclue), on all hosts (`privacy.nix`).
- GNOME reports no crashes or usage and uses no external search providers.
  Its remote-desktop sharing, file sharing (WebDAV), DLNA server and file
  content indexing are off (`hosts/_shared/components/gnome.nix`,
  `home/flodet/_shared/desktop-environments/gnome`).

## Kept on purpose

- **Firefox Safe Browsing**: hashed lookups to Google; protects against
  malware sites.
- **Connectivity checks**: NetworkManager's check to `nmcheck.gnome.org`
  (GNOME Foundation) and Firefox's captive-portal check. Both are needed for
  hotel and guest Wi-Fi login pages.
- **Claude Code's usage telemetry, and every tool that honours
  `DO_NOT_TRACK`**: Claude Code's Remote Control stops working when
  `DO_NOT_TRACK`, `DISABLE_TELEMETRY` or
  `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` is set (2.1.318). So none of the
  three is set ([claude-code.md](claude-code.md), "Session behavior").
