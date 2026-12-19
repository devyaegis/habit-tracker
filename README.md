# Habit Tracker

A GitHub-contributions-style habit tracker for Linux: a `habit` terminal command and a KDE Plasma 6 desktop widget.

![The Habit Tracker widget on a KDE Plasma desktop, in its large, medium and small layouts](docs/screenshots/widget.png)

## Goal

Keep habits in view without opening an app. Every check-in makes that day's square a deeper shade, so a year of consistency (or a missed week) is visible at a glance on the desktop. Checking in takes one short command or one click, and the data is a single JSON file that other scripts can read.

## Features

- **Contribution grid in the terminal.** `habit` draws a week-by-day grid in true color, sized to the terminal width (up to 53 weeks), with month labels, streaks and totals.
- **Intensity, not just done/not done.** Each habit has a daily goal. Check in several times a day and the square darkens until it reaches the goal.
- **Desktop widget.** A Plasma 6 plasmoid that changes layout with its size, like a phone widget, and lets you check in by clicking.
- **Backfill and undo.** Log a past day with `--date`, remove a check-in with `undo`, and fix any day from the widget.
- **Machine-readable output.** `habit json` gives the full grid for the widget, and `habit json --compact` gives a short summary for scripts and assistants.
- **No dependencies.** One Python 3 file that uses only the standard library.

## Install

You need Python 3. The widget needs KDE Plasma 6.

### Arch Linux / CachyOS

```sh
sudo pacman -S --needed git python
git clone https://github.com/devyaegis/habit-tracker.git
cd habit-tracker
./install.sh
```

### Other Linux distributions

Install `git` and `python3` with your package manager, then:

```sh
git clone https://github.com/devyaegis/habit-tracker.git
cd habit-tracker
./install.sh
```

`install.sh` does four things:

1. Copies `habit.py` to `~/.local/bin/habit`.
2. If `kpackagetool6` is present (KDE Plasma 6), installs the widget, or updates it if it is already installed.
3. Adds **Habit Tracker** to the app menu, with its icon: it opens the same widget in its own window
   (`plasmawindowed dev.habittracker.widget`), so you can launch it or pin it to the taskbar like an app.
4. Adds `~/.local/bin` to your `PATH` in `~/.zshrc` and `~/.bashrc` (and fish, if installed) when it is not already there.

Without Plasma you get the command only.

To update, `git pull` and run `./install.sh` again. If the widget changed, restart Plasma with `systemctl --user restart plasma-plasmashell`.

To uninstall:

```sh
rm ~/.local/bin/habit
kpackagetool6 -t Plasma/Applet -r dev.habittracker.widget
```

## Usage

```sh
habit add gym                       # create a habit (darkest green at 4 check-ins a day)
habit add water --goal 8            # darkest green at 8 check-ins a day
habit done gym                      # check in for today; run again for a darker square
habit d gym -n 2                    # short form: add 2 check-ins
habit done gym --date yesterday     # backfill (also accepts YYYY-MM-DD)
habit undo gym                      # remove a check-in (short form: habit u)
habit                               # show every habit's grid
habit show gym                      # show one habit
habit ls                            # list habits with today's status and streak
habit rm gym                        # delete a habit and its history (asks first; -y skips)
habit json --weeks 20               # full grid as JSON
habit json --weeks 4 --compact      # short JSON summary
```

Habit names match case-insensitively, and any unique prefix works: `habit d gy` checks in `gym`.

![habit ls and habit show in a terminal](docs/screenshots/terminal.png)

Shading follows the daily goal: one check-in always shows, and the square reaches the darkest green at the goal. When the output is not a terminal, colors are off and `habit done` prints one line instead of the grid, which keeps it script-friendly. Set `NO_COLOR` to turn colors off in a terminal too.

## The widget

Right-click the desktop, choose **Add Widgets**, and search for **Habit Tracker**. Drag its corner in Edit Mode to resize it; the layout follows the size:

| Size | One habit | All habits |
|---|---|---|
| Small (square) | Streak, the last 7 days and a check-in button | Today's checklist; click a habit to check in |
| Medium (wide) | Streak and a grid of recent weeks | One row of recent days per habit |
| Large | Full grid with month labels, scrollable | Full grids for every habit, scrollable |

Right-click the widget and choose **Configure** to set:

- **Show:** all habits or one habit. Add the widget several times, one per habit, for a grid of tiles.
- **Style:** frosted glass (Plasma's blurred panel, the default), solid card or transparent.
- **Colour:** forest (default), slate blue, plum, clay or rose. Shades adapt to light and dark Plasma themes.

Click the round button to check in today and right-click it to undo. Click a square to add a check-in for that day and right-click to remove one. In the large layout, hovering a square shows its date and count.

The widget runs `~/.local/bin/habit json --weeks 53` when it loads, after every click, and every 30 seconds, so check-ins from the terminal appear on the desktop within half a minute.

## Data

Habits are stored in `$XDG_DATA_HOME/habit-tracker/habits.json`, which is `~/.local/share/habit-tracker/habits.json` by default. The file maps each habit to its daily goal and a log of check-ins per day; days without check-ins are left out:

```json
{
  "habits": {
    "read": {
      "goal": 4,
      "log": {
        "2026-12-18": 1,
        "2026-12-19": 2
      }
    }
  }
}
```

Writes go to a temporary file that then replaces the original, so an interrupted write never leaves a half-written file.

### JSON output for other tools

`habit json --compact` is meant for scripts and AI assistants. `days` holds the check-in count for each day, oldest first, ending today:

```sh
$ habit json --weeks 1 --compact
{"today":"2026-12-19","habits":[{"name":"read","goal":4,"today":2,"streak":2,"best":2,"days":"0,0,0,0,0,1,2"},{"name":"water","goal":8,"today":5,"streak":1,"best":1,"days":"0,0,0,0,0,0,5"}]}
```

`habit json` (used by the widget) returns the same fields plus `days` (days with at least one check-in), `total` (all check-ins) and `weeks`: one entry per grid column, Sunday first, with a `month` label on the first week of each month and, for each day, `{"date", "n", "level"}` where `level` is the 0 to 4 shade. Days after today are `null`.

A streak counts consecutive days with a check-in. Today does not break it until the day is over, so a streak that ended yesterday still shows.

## Tests

```sh
python3 -m unittest discover -s tests
```

The tests cover shading, streaks and grid alignment, and run the real command against a temporary data directory, so your own habits are never touched.

## Project layout

```
habit.py                 the habit command (Python 3, standard library only)
install.sh               installs the command, the widget and the app-menu entry
plasmoid/                the KDE Plasma 6 widget (QML)
  metadata.json
  icon.svg                    the app and widget icon
  contents/ui/main.qml        the tile and its layouts
  contents/ui/configTile.qml  the Configure page
  contents/config/            settings schema
tests/test_habit.py      unit and command-line tests
```

## License

[MIT](LICENSE)
