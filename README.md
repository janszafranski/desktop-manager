# Desktop Manager

Small app to load/restore saved **themes** for **KDE** and **SDDM**, with
**rices** for **Hyprland** (Caelestia, end4), plus a few **standalone apps** to
make your Linux experience easier — a self-contained snapshot of this machine's
look & configuration, with scripts to reproduce it on a fresh **CachyOS / Arch**
install.

<p align="center"><img src="assets/desktop-manager-gui.png" alt="Desktop Manager GUI — theme cards and standalone apps" width="620"></p>

Base setup captured: KDE Plasma 6 (Wayland) with the **Nordic / Nordic-bluish**
theme, **Krohnkite** tiling, **Alacritty** (Nord), **Fish** + Zsh (CachyOS
configs), **Micro** (Catppuccin), and the GTK/Qt theming to match.

## Standalone apps

<table>
  <tr>
    <td align="center" valign="top" width="33%">
      <a href="profiles/shakefree-mouse"><img src="profiles/shakefree-mouse/assets/screenshot.png" alt="Shakefree Mouse" height="240"></a><br>
      <b><a href="https://github.com/janszafranski/shakefree-mouse">Shakefree Mouse</a></b><br>
      <sub>tremor-smoothing filter + tray · own repo / AUR</sub>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="profiles/openclaw-flyout"><img src="profiles/openclaw-flyout/assets/screenshot.png" alt="OpenClaw flyout" height="240"></a><br>
      <b><a href="profiles/openclaw-flyout">OpenClaw flyout</a></b><br>
      <sub>AI assistant side panel</sub>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="profiles/keybinds"><img src="profiles/keybinds/assets/screenshot.png" alt="Keybinds cheat-sheet" height="240"></a><br>
      <b><a href="profiles/keybinds">Keybinds</a></b><br>
      <sub>on-screen shortcut cheat-sheet</sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="33%">
      <a href="profiles/omarchy-launcher"><img src="profiles/omarchy-launcher/assets/screenshot.png" alt="omarchy-launcher" height="240"></a><br>
      <b><a href="profiles/omarchy-launcher">App launcher</a></b><br>
      <sub>Omarchy-style categorised launcher · Super+Space</sub>
    </td>
    <td align="center" valign="top" width="33%">
      <a href="profiles/omarchy-desktop-icons"><img src="profiles/omarchy-desktop-icons/docs/screenshot.png" alt="Desktop icons" height="240"></a><br>
      <b><a href="profiles/omarchy-desktop-icons">Desktop icons</a></b><br>
      <sub>app icons on the wallpaper, double-click to open</sub>
    </td>
  </tr>
</table>

Every one of these installs from the GUI's **Apps** list, independently of the
theme cards above; the small single-purpose tools sit behind **Apps → Utilities**
— see [Apps and the app groups](#apps-and-the-app-groups). *Mic Fixer*
(microphone tester, also by Coding Colin) ships the same way and lives in
[`profiles/mic-fixer`](profiles/mic-fixer).

## just a... HANDFUL of apps

Simple applications for people who don't want to learn a great but complex app —
the **ARTcraft** ones, say — and would rather use something that works the way
everything else already does. Familiar menus, a toolbar, a page in front of you:
open it and get on with the job. No subscription, no account, no cloud, no
tutorial. They save ordinary files to ordinary folders on your own disk.

Not a replacement for the big suites and not trying to be. If you need what
ARTcraft can do, use ARTcraft. This is for the far more common job that any of
those could do and none of them makes quick.

<p align="center"><a href="profiles/webcreator"><img src="profiles/webcreator/assets/screenshot.png" alt="just a... WEBcreator — menu bar, toolbar, tool palette, canvas and the Site tree" width="760"></a></p>

| App | What it is |
| --- | --- |
| **[just a... WEBcreator](profiles/webcreator)** | Design a website by laying pages out — drag text, pictures, buttons and menus where you want them, share the header on a master page, preview in your browser, publish plain HTML to a folder you can upload anywhere. Starts from any of **92 templates**. Saves `.webc`. Also opens a Serif **WebPlus** `.wpp` site, read-only on your original. Needs `pyside6`. |

Install from the GUI — **Apps → just a… HANDFUL of apps → Install** — or run
`profiles/webcreator/install.sh` directly. More apps will join the section; it
is a handful, not a suite, and each one stands on its own.

These apps are developed in their own public repository,
**[just a... COLLECTION of apps](https://github.com/janszafranski/just-a-collection-of-apps)**
([site](https://janszafranski.github.io/just-a-collection-of-apps/)), which is
also where each one checks for its own updates. The copies under `profiles/` are
kept in step so this GUI can install them; edit them there, not here.

## Layout

```
system-replica/
├── scripts/
│   ├── manifest.sh   # single source of truth: what gets backed up / restored
│   ├── collect.sh    # system  -> repo  (re-run to refresh this snapshot)
│   ├── install.sh    # repo    -> system (deploy onto a fresh machine)
│   ├── restore-backup.sh  # undo an install.sh `files` deploy
│   └── fix-my-bar.sh      # "my bar disappeared": diagnose it, put it back
│                          # (standalone: send the one file, no repo needed)
├── packages/
│   ├── pacman-native.txt         # explicit repo packages
│   ├── aur.txt                   # AUR / foreign packages
│   └── user-services-enabled.txt # enabled systemd --user units
└── files/            # the actual bundled config + themes
    ├── home/         -> $HOME            (.bashrc, .zshrc, .gtkrc-2.0, …)
    ├── config/       -> ~/.config        (fish, alacritty, micro, KDE rc files…)
    ├── local-share/  -> ~/.local/share   (Nordic icon themes, color-schemes,
    │                                       aurorae, kwin scripts, wallpapers)
    ├── icons/        -> ~/.icons         (Nordic-cursors)
    ├── bin/          -> ~/bin            (small helper scripts)
    └── system/       -> /                (SDDM login screen: /etc/sddm.conf.d
                                           + /usr/share/sddm/themes/<active>)
```

The Nordic GTK/icon/cursor themes, the Plasma *look-and-feel*, the Aurorae
window decoration, and the Krohnkite / UltrawideWindows KWin scripts are **not
in any package repo** on this system, so they are bundled here directly.

## Restore on a fresh install

```bash
git clone https://github.com/janszafranski/desktop-manager.git ~/system-replica
cd ~/system-replica

./scripts/install.sh --dry-run   # preview everything, change nothing
./scripts/install.sh             # packages + files + sddm + services
```

Individual stages can be run on their own: `files` (user config/themes, no
sudo), `packages`, `services`, and `sddm`. The **`sddm`** stage deploys the
login screen — the `/etc/sddm.conf.d` drop-ins plus the currently-active theme
directory under `/usr/share/sddm/themes/` — so it needs sudo. It does **not**
restart `sddm.service` (that would end your session); the new look shows up at
the next login screen. Re-run `./scripts/collect.sh sddm` any time you change
your login screen to refresh the bundled copy, then re-deploy it.

### GUI (KDE / any desktop)

Prefer clicking? `scripts/gui.sh` opens a graphical picker: choose a desktop
configuration and which stages to run (with a Dry-run option), then it launches
the work in a terminal window (so `sudo` prompts and live output work).

```bash
./scripts/gui.sh                 # run the picker now
./scripts/install-launcher.sh    # add "Desktop Manager" to your app menu
```

It uses the best available toolkit, in order:

1. **GTK** (`gui_gtk.py`, via `python-gobject`) — a titled window with an intro,
   a preview thumbnail and a grid of configuration cards. Preferred.
2. **yad** — single window with the preview image + checkboxes.
3. **kdialog / zenity** — plain checklist, no image.

The preview image comes from `preview.png` in the repo root (a desktop
screenshot); it's scaled to fit the dialog (full desktop, not cropped) and a
larger copy backs the click-to-enlarge popup. Replace that file to change it.

#### Apps and the app groups

Under the theme cards, the GTK front-end carries an **Apps** frame: one row per
bundled standalone app, each with its own **Install** button that runs just that
app's `profiles/<name>/install.sh` (ticking **Dry run** prints the command
instead of running it). The row list is the `APPS` array in
`scripts/gui_gtk.py`.

An app tagged with a `"group"` is *not* shown inline. Instead one row stands for
the whole group at the bottom of the frame, and its **Open** button pops a
separate flyout window — same row style, same Install buttons — so apps can be
added indefinitely without the main window growing. Two groups so far:

**`"group": "handful"` — just a… HANDFUL of apps**, the section described
[above](#just-a-handful-of-apps): simple applications for people who don't want
to learn a complex one. Its heading and the sentence under it are
`HANDFUL_TITLE` / `HANDFUL_DESC` in `scripts/gui_gtk.py`.

| App | What it is |
| --- | --- |
| [just a... WEBcreator](profiles/webcreator) | lay out a website, publish plain HTML; opens Serif WebPlus `.wpp` |

**`"group": "utilities"` — Utilities**, small single-purpose tools:

| Utility | What it is |
| --- | --- |
| [Shakefree Mouse](profiles/shakefree-mouse) | hand-tremor mouse filter · `Super+Shift+M` |
| [Keyboard shortcuts](profiles/keybinds) | on-screen keybinding cheat-sheet · `Super+/` |
| [Mic Fixer](profiles/mic-fixer) | pick a mic, record a clip, get a plain verdict |
| [Desktop icons](profiles/omarchy-desktop-icons) | app icons on the wallpaper, double-click to open |

To add one: drop a `profiles/<name>/` directory with an `install.sh`, then append
an entry to `APPS` with the `"group"` it belongs in. Leave `group` off and it
becomes a top-level Apps row instead. Adding any row makes the list taller, so
re-run `scripts/tests/gui-layout-test.sh` afterwards — it measures the height
the list now needs and fails if `APPS_VIEWPORT_H` is below it.

> **TODO — float the GUI window on tiling setups (UNRESOLVED).** On KDE +
> Krohnkite the window still tiles. Tried, none of which worked on Wayland:
> a `DIALOG` type hint; a stable `system-replica` WM_CLASS; adding
> `Desktop Manager` to Krohnkite's `floatingTitle`; adding `system-replica`
> to Krohnkite's `ignoreClass` (its exact `resourceClass`, confirmed via a
> KWin script) — even after a full Krohnkite unload/reload, not just
> `qdbus … reconfigure`. Konsole floats fine via `ignoreTitle`, so the
> mechanism works but not for this window. Next idea: a dedicated KWin window
> rule (force-float + size + center), or capture what differs at map-time.

Or run a single stage:

```bash
./scripts/install.sh packages    # sudo pacman + yay/paru from packages/*.txt
./scripts/install.sh files       # deploy configs & themes
./scripts/install.sh services    # enable systemd --user units
```

## Running on another machine (e.g. BigLinux)

The app itself is portable — it's just this repo plus Python's GTK bindings.
BigLinux is Manjaro/Arch-based, so the same `pacman` and SDDM layout apply.

```bash
sudo pacman -S --needed python-gobject gtk3 git   # GUI deps (yad/kdialog/zenity also work)
git clone https://github.com/janszafranski/desktop-manager.git ~/desktop-manager
~/desktop-manager/scripts/install-launcher.sh      # adds "Desktop Manager" to the app menu
# …or just run it directly:
~/desktop-manager/scripts/gui.sh
```

The clone carries everything, including the bundled SDDM themes. What's safe to
apply elsewhere, though, is narrower than on the machine this was captured from:

- **Portable:** the **SDDM** stage and the **login-theme profiles** (e.g. Hello
  Kitty). BigLinux also uses SDDM, with the same `/usr/share/sddm/themes/` and
  `/etc/sddm.conf.d/` layout, so these transplant cleanly. Tick **Dry run** first.
- **Be selective:** the **packages** stage installs from `packages/pacman-native.txt`,
  which is *this* machine's CachyOS set — some names differ or are absent on
  Manjaro. Leave it off unless you've reviewed the list.
- **Overwrites config:** the **files** stage replaces KDE/KWin config with this
  machine's. It backs up first, but on a machine you want to keep distinct,
  preview with **Dry run** before applying.

In short: clone it, launch it, and cherry-pick — the login-theme parts are the
ones that move over safely.

## Desktop profiles (alternative looks)

Beyond the captured "current" desktop, `profiles/<name>/` holds **alternative
looks** you can switch to and back from. Each profile is a self-contained,
reversible transformation and appears as its own card in the GUI grid (with an
**Apply / Revert** selector).

```
profiles/macos/
├── apply.sh        # transform KDE -> the look (idempotent)
├── revert.sh       # restore the exact pre-apply state
├── add-dock.js     # plasmashell script that builds the dock
├── wallpaper.jpg   # wallpaper the profile sets
├── preview.png     # card image
└── restore/        # snapshot taken on first apply (state.env + config files)
```

Run directly, or via the GUI (card → Apply/Revert → Install):

```bash
./profiles/macos/apply.sh    # switch to the look
./profiles/macos/revert.sh   # switch back
```

**How `apply.sh` works** (macOS example): installs the **WhiteSur** theme suite
entirely at **user level (no sudo)** — cloning vinceliuice's repos and running
their installers if the theme is missing — then applies the Global Theme
(look-and-feel) with `plasma-apply-lookandfeel --resetLayout`, sets a calm
*Monterey Light* wallpaper, and adds a native floating Plasma dock (Latte isn't
available on Plasma 6). It runs cleanly on a fresh machine as long as it has
network access for the theme clone.

**Revert safety:** the *first* `apply.sh` snapshots your live Global Theme,
color scheme, cursor, and panel layout into `restore/`. `revert.sh` restores
those files and re-applies your original Global Theme, so you always have a way
back. Your Nordic setup is also the repo's default captured config.

**Which config root a session profile writes to.** The three *session* profiles
— `profiles/{caelestia,end4,macos}` — install a whole session rather than an app
into yours, so each targets a root of its own (`end4` → `~/.config-ii`,
`caelestia` and `macos` → `~/.config`) instead of resolving one from the session
that happens to be running. That root is resolved against the home in the passwd
database, never `$HOME`, so an install run by an agent lands on the real machine
or fails rather than quietly succeeding into a temporary directory:

```bash
./profiles/end4/install.sh --where              # every destination, and what resolved it
./profiles/end4/install.sh --check              # installed at that root? anything stranded elsewhere?
./profiles/end4/install.sh --config-root DIR    # install the profile somewhere else
```

Pass the same `--config-root` to the matching `uninstall.sh`/`revert.sh`, or it
tidies up a tree that is not the one holding the profile. The one destination
that is *not* declared is the `systemd --user` unit directory: the user manager
starts at login, before any session sets `XDG_CONFIG_HOME`, so its unit path is
asked of the manager itself (see `scripts/xdg-session-paths.sh`).

macOS is currently the only profile; add more by dropping another
`profiles/<name>/` directory and a matching entry in `CONFIGS` in
`scripts/gui_gtk.py`.

Existing files are **backed up** to `~/.config-backup-<timestamp>/` before being
overwritten — nothing is destroyed silently.

### Undoing a deploy

The **`files`** stage replaces this user's shell, Hyprland and KDE config with
the captured ones. That is what you want on a fresh machine and *not* what you
want on a desktop you already like: on an existing Omarchy or Hyprland setup it
takes over the bar and the keybindings. To put everything back:

```bash
./scripts/restore-backup.sh --list      # which backups you have
./scripts/restore-backup.sh --dry-run   # what would change, changing nothing
./scripts/restore-backup.sh             # newest backup, then log out and back in
```

It restores every file the deploy replaced and deletes the ones it created
where you had none, using the same `manifest.sh` the deploy reads — so the home
directory ends up as it was. Packages and the system-level SDDM theme are left
alone; neither affects your desktop config. `scripts/tests/restore-backup-test.sh`
proves the round trip on a throwaway `$HOME`.

### "My bar disappeared"

Two different things cause that, and they have different fixes:

```bash
./scripts/fix-my-bar.sh         # the bar is missing after installing a package
./scripts/restore-backup.sh     # the bar is missing after an `install.sh files` deploy
```

`fix-my-bar.sh` is for the case that has nothing to do with this repo's deploy:
a `yay -S …`/`pacman` install that pulled in newer system libraries and left
waybar unable to start, so the bar is simply absent at the next login with no
error message anywhere obvious. It reads the package log, probes the bar,
classifies the failure (missing libraries vs. rejected settings vs. unknown)
and starts the bar again when the bar itself is healthy. It never installs,
removes or upgrades a package, never edits a config and never touches a
compositor — `sudo` commands are printed, not run. `--dry-run` diagnoses only,
`--log-only` shows just the recent package changes, `--no-report` skips the
report file. It knows waybar and says so and stops on a desktop whose bar is
something else.

**It is deliberately one self-contained file**, because the people who need it
are the ones who do not have this repo. Send them the file; they run it with
`bash ~/Downloads/fix-my-bar.sh` and send back `~/bar-report.txt`, which is a
plain-text copy of everything it printed. Nothing is cloned, nothing installed.
`scripts/tests/fix-my-bar-test.sh` drives every branch against stub binaries —
from a copy of the script alone in a directory with no repo near it, so a
dependency on a sibling file would fail the suite (51 assertions, no
compositor needed).

The reason both exist: the desktop-icons app's install page tells a new user to
install quickshell first, and that package install — not the app — is what can
take the bar out.

### Checking the GUI's layout

`scripts/tests/gui-layout-test.sh` builds the real `gui_gtk.py` window on a
private `broadwayd` display — GTK's HTML backend, so no compositor and nothing
drawn on anyone's screen — and measures the widget allocations: that the window
has exactly one scrollbar (the card grid's), and that the Apps list is tall
enough for its rows rather than squeezed behind a second one. It skips itself
if broadwayd is not installed.

### Checking the type-to-open gate

`profiles/omarchy-launcher/typeopen-gate-test.lua` loads the bundled
`files/config/hypr/hyprland.lua` the way Hyprland does, against a mock `hl` API,
and asserts the launcher's arm/disarm decisions without a compositor — 14 cases
covering a bare desktop, an open window, the scratchpad, the launcher's own
exclusive layer, and the keyboard-claim handling (stale claims, unmapped
claimants, stray whitespace, a blanked claim, a claim landing between ticks).
Needs `lua`, nothing else:

```bash
lua profiles/omarchy-launcher/typeopen-gate-test.lua
```

It gates on the **bundled** config, so a green run says something about what
`./scripts/install.sh files` would deploy rather than about whatever happens to
be installed here. To check the live config has not drifted away from the
bundle, point it at the installed file:

```bash
HOME_HYPR=~/.config/hypr/hyprland.lua lua profiles/omarchy-launcher/typeopen-gate-test.lua
```

If that one passes and the default run fails, the snapshot is behind the
machine — refresh it with `./scripts/collect.sh` (below).

The `files` stage **applies live** when run inside a Plasma session: it stops
plasmashell before deploying (so a running shell can't overwrite the restored
panel layout on the next logout), then re-applies the colour scheme, reconfigures
KWin and restarts plasmashell — panels, wallpaper and decoration return without a
re-login. On a fresh machine with no running session it just deploys and prints a
reminder to log in. A log-out/in is still the surest way to make **every** app
(GTK/Qt) adopt the new theming.

## Refresh the snapshot from the current machine

```bash
./scripts/collect.sh                          # updates files/ + package lists
REPLICA_INCLUDE_PICTURES=1 ./scripts/collect.sh   # also bundle ~/Pictures/Wallpapers (~48MB)
git -C ~/system-replica add -A && git commit -m "refresh snapshot"
```

## What is deliberately NOT included

- Heavy per-machine app state: browsers (Zen/Firefox/Brave/LibreWolf/Chromium),
  Teams, LibreOffice, VS Code, GIMP/Krita caches. These aren't "the look" and
  are large / machine-specific.
- The 162MB `~/bin/pandoc` binary — install it with `sudo pacman -S pandoc-cli`.
- Secrets / credentials.

## Manual notes (things a script can't fully carry over)

- **SDDM Nordic login theme** comes from the AUR pkg `sddm-nordic-theme-git`
  (in `aur.txt`); select it in *System Settings → Login Screen (SDDM)*.
- **KWin tiling (Krohnkite):** after install, enable it in
  *System Settings → Window Management → KWin Scripts*.
- **libinput-gestures** needs the `libinput-gestures` package running:
  `libinput-gestures-setup autostart start`.
- **Fish/Zsh** source CachyOS's shared configs
  (`cachyos-fish-config` / `cachyos-zsh-config` packages — in the native list).
- Activities, per-activity wallpapers and desktop applet layout live in the
  bundled `plasma-org.kde.plasma.desktop-appletsrc` / `plasmarc`, but Plasma
  sometimes needs a re-login before they render correctly.

## To edit what gets captured

Everything is driven by the arrays in `scripts/manifest.sh`. Add/remove paths
there and both `collect.sh` and `install.sh` follow automatically.
