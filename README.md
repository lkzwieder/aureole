# Aureole

**Your attention, in orbit.** Aureole turns a day of screen time into a 24-hour ring of light for [Omarchy](https://omarchy.org): where the hours went, how deep the focus was, and how much of today's budget is left.

![The Aureole window: a 24-hour ring with today's apps, focus index, daily budget and the last seven days](docs/screenshot.png)

<sub>All screenshots use synthetic data.</sub>

- **A day you can read at a glance.** Every stretch of focus is a slice of the ring, coloured by app.
- **Focus, not just hours.** A 0–100 index built from deep work, context switches and your longest flow.
- **A daily budget.** Set it with `B`. The bar icon tells you, once, when it runs out.
- **Local and private.** App names and times, never window titles. Nothing leaves your machine.
- **At home in Omarchy.** Follows your theme live, light or dark, in English, Spanish, Danish and Arabic.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/lkzwieder/aureole/main/install.sh | bash
```

Then open **Aureole** from the launcher (`Super + Space`). Run the same line again to update.

It needs Omarchy. [The script](install.sh) installs missing build packages with `pacman` (asking for your password), builds Aureole and its tracker [gnomon](https://github.com/lkzwieder/gnomon) into `~/.local`, starts the tracker and adds the bar icon.

To see which websites take your time, [turn on the browser extension](#track-time-per-website) next.

<details>
<summary>Install by hand</summary>

```bash
sudo pacman -S --needed git base-devel cmake qt6-base qt6-declarative qt6-svg
for app in gnomon aureole; do
  git clone https://github.com/lkzwieder/$app.git
  ./$app/bin/build
  cmake --install $app/build --prefix ~/.local
done
systemctl --user daemon-reload
systemctl --user enable --now gnomon-tracker.service
omarchy plugin add https://github.com/lkzwieder/aureole.git --enable
```

If a command is not found, add `~/.local/bin` to your `PATH`.

</details>

## Track time per website

Out of the box, all your browsing counts as one app. The bundled **Gnomon Site Tracker** extension splits it by site. **The installer does not turn it on**, because it changes your browser's settings. It works with Brave, Chrome and Chromium.

**1. Install the extension**

```bash
gnomon browser install
```

**2. Quit the browser completely and open it again**

The extension loads only when the browser starts, and closing the windows may leave it running in the background. Save your work, then quit it with the line for your browser:

```bash
pkill -o -x brave      # Brave
pkill -o -x chrome     # Chrome
pkill -o -x chromium   # Chromium
```

**3. Visit any website, then check the connection**

```bash
gnomon browser status
```

Look for `connected this session: yes`. Then choose the browser on the ring to see its sites.

**Still `no`?** Your browser may ignore extensions loaded this way. Load it by hand:

1. Open `brave://extensions` or `chrome://extensions`.
2. Turn on **Developer mode**.
3. Choose **Load unpacked** and pick `~/.local/share/gnomon/browser-extension`. If you cannot see `.local`, press `Ctrl+H`.

The extension shares only the active site's host, such as `github.com`, with gnomon on your own machine. Titles, paths and full URLs are never sent.

## In the bar

![The bar card within budget and over budget](docs/plugin.png)

Left click opens the card, right click opens the app. The icon turns to your theme's urgent colour once the budget is spent. It reads the day every minute, and every five seconds while the card is open.

## When the budget runs out

The default is 8 hours; `B` sets anything from 15 minutes to 24 hours.

| Today | In the app | In the bar |
| --- | --- | --- |
| 75% used | The bar and the inner ring turn to the warning colour | The card's meter does too |
| 100% used | Both turn red and show how far over you are, such as `1h 05m over` | The icon turns urgent, and one notification arrives |

Nothing is blocked or closed, and time keeps counting. Everything starts again at midnight. The notification comes from the bar plugin, so it arrives even with the app closed, and only once a day.

## How focus is measured

| Figure | Meaning |
| --- | --- |
| **Deep focus** | Blocks of Work, Code or Creative lasting 15 minutes or more. Gaps of up to 2 minutes don't break a block. |
| **Longest flow** | The longest of those blocks, even if it is under 15 minutes. |
| **Switches / h** | Changes from one app to another per hour on screen. |
| **Screen run** | Time since your last break of 5 minutes or more. |
| **Baseline** | Your average over the last 14 days that have data. |

The **focus index** adds three parts:

- **50%** deep focus: full marks when half of the day is deep.
- **30%** steadiness: falls to zero at 30 switches an hour.
- **20%** longest flow: full marks at one hour.

It is a mirror, not a grade. The formula is in [`src/store.cpp`](src/store.cpp).

Apps and sites are sorted into categories by a built-in table. To add or change sites, create `~/.config/gnomon/sites.json`:

```json
{ "docs.example.com": "Work", "chat.example.com": "Comms" }
```

Categories are `Work`, `Code`, `Web`, `Comms`, `Media`, `Creative` and `Other`. A rule also covers subdomains.

## Privacy

Aureole makes no network requests. It reads gnomon's files and writes only its own budget:

| File | Contents |
| --- | --- |
| `~/.local/state/gnomon/days/YYYY-MM-DD.jsonl` | App id, start and end of each span, plus the site's host with the extension |
| `~/.local/state/gnomon/live.json` | The span that is open now |
| `~/.config/aureole/config.json` | Your daily budget |
| `~/.local/state/aureole/` | A marker for the day the plugin last notified you |

Window titles, paths and full URLs are never stored. To forget a day, delete its file.

## Keyboard

| Key | Action |
| --- | --- |
| `Space` | Immersion: the ring alone |
| `↑` `↓` | Choose an app on the ring; clicking a slice or a row does the same |
| `B` | Set the daily budget |
| `F` | Full screen |
| `Esc` | Clear the choice, close a dialog or leave immersion |
| `?` or `F1` | Show the shortcuts |
| `Q` | Quit |

## Command line

These work without a display, for scripts and agents:

```bash
aureole summary          # today, readable
aureole summary --json   # the same day as JSON
```

In the JSON, `budgetRemainingSeconds` is negative once you are over budget. `GNOMON_STATE_DIR` and `AUREOLE_CONFIG_DIR` point Aureole at other directories.

## Performance

Aureole is C++ and Qt Quick, and it rests completely when its window is out of sight: on a hidden workspace it measured 0% CPU over 20 seconds.

| Window | CPU, one core | Memory (PSS) |
| --- | --- | --- |
| 1280×800 | 4.9% | 59 MB |
| 3440×1440 | 14.3% | 119 MB |

<sub>Visible window with a live span, 20-second average, rendered offscreen in software on one machine. Expect different numbers with a GPU.</sub>

## Development

```bash
./bin/build
./bin/test
/usr/lib/qt6/bin/qmllint --unqualified disable src/*.qml
omarchy agent look app -- ./build/aureole open
omarchy plugin validate .
```

`src/store.cpp` turns gnomon's files into figures, `src/backend.cpp` hands them to QML, and the plugin in `omarchy-plugin/` reads them through `aureole summary --json`.

## License

[MITNC-1.0](LICENSE). It is source-available, not OSI open source: read who it excludes before using the code.

The theme and translator files follow Omarchy's app templates and [stay under MIT](THIRD_PARTY_NOTICES) (David Heinemeier Hansson).
