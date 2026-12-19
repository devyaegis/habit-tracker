#!/usr/bin/env python3
"""habit - a GitHub-contributions-style habit tracker for the terminal.

  habit                       show all habits
  habit add gym               create a habit
  habit add water --goal 8    "full green" after 8 check-ins in a day
  habit done gym              check in (+1 for today; run again for darker green)
  habit done gym -n 3         +3 for today
  habit done gym --date 2026-11-20
  habit undo gym              -1 for today
  habit show gym              show one habit
  habit list                  list habits
  habit rm gym                delete a habit
"""
import argparse
import json
import os
import shutil
import sys
from datetime import date, timedelta
from pathlib import Path

DATA_DIR = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share") / "habit-tracker"
DATA_FILE = DATA_DIR / "habits.json"

# GitHub dark-theme contribution colors (empty -> darkest green... brightest)
# empty, then the widget's dark "forest" ramp: one check-in is already >=3:1 against an empty day
COLORS = [(58, 57, 54), (75, 138, 83), (94, 168, 104), (144, 195, 151), (200, 226, 204)]
PLAIN = [".", "░", "▒", "▓", "█"]  # fallback when colors are off
USE_COLOR = sys.stdout.isatty() and "NO_COLOR" not in os.environ
DEFAULT_GOAL = 4


# ---------- storage ----------

def load():
    if not DATA_FILE.exists():
        return {"habits": {}}
    with open(DATA_FILE, encoding="utf-8") as f:
        return json.load(f)


def save(data):
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    tmp = DATA_FILE.with_suffix(".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, sort_keys=True)
    os.replace(tmp, DATA_FILE)


def find(data, name):
    """Exact (case-insensitive) match, else a unique prefix match."""
    habits = data["habits"]
    lower = {k.lower(): k for k in habits}
    if name.lower() in lower:
        return lower[name.lower()]
    hits = [k for k in habits if k.lower().startswith(name.lower())]
    if len(hits) == 1:
        return hits[0]
    if not hits:
        die(f"no habit called '{name}'. Create it with: habit add {name}")
    die(f"'{name}' is ambiguous: {', '.join(hits)}")


def die(msg):
    print(f"habit: {msg}", file=sys.stderr)
    sys.exit(1)


def parse_date(s):
    if s is None or s in ("t", "today"):
        return date.today()
    if s in ("y", "yesterday"):
        return date.today() - timedelta(days=1)
    try:
        return date.fromisoformat(s)
    except ValueError:
        die(f"bad date '{s}', use YYYY-MM-DD or 'yesterday'")


# ---------- rendering ----------

def cell(level):
    if not USE_COLOR:
        return PLAIN[level]
    r, g, b = COLORS[level]
    return f"\x1b[38;2;{r};{g};{b}m■\x1b[0m"


def level_for(count, goal):
    if count <= 0:
        return 0
    return min(4, max(1, -(-count * 4 // goal)))  # ceil(count/goal*4)


def streaks(log, today):
    done = {date.fromisoformat(d) for d, c in log.items() if c > 0}
    # current streak: still alive if you haven't checked in *yet* today
    cur, d = 0, today if today in done else today - timedelta(days=1)
    while d in done:
        cur += 1
        d -= timedelta(days=1)
    best = run = 0
    prev = None
    for d in sorted(done):
        run = run + 1 if prev and d - prev == timedelta(days=1) else 1
        best = max(best, run)
        prev = d
    return cur, best


def bold(s):
    return f"\x1b[1m{s}\x1b[0m" if USE_COLOR else s


def dim(s):
    return f"\x1b[2m{s}\x1b[0m" if USE_COLOR else s


def grid_start(today, weeks):
    """Sunday of the first column, so the last column contains today."""
    this_sunday = today - timedelta(days=(today.weekday() + 1) % 7)
    return this_sunday - timedelta(weeks=weeks - 1)


def render(name, habit):
    today = date.today()
    log = habit["log"]
    goal = habit.get("goal", DEFAULT_GOAL)

    cols = shutil.get_terminal_size((100, 24)).columns
    weeks = max(4, min(53, (cols - 5) // 2))
    first = grid_start(today, weeks)

    # month labels
    labels = [" "] * (weeks * 2 + 4)
    for w in range(weeks):
        sunday = first + timedelta(weeks=w)
        if sunday.day <= 7:  # first week of a month
            pos = w * 2
            if all(c == " " for c in labels[max(0, pos - 1):pos + 4]):
                labels[pos:pos + 3] = list(sunday.strftime("%b"))

    cur, best = streaks(log, today)
    total = sum(c for c in log.values() if c > 0)
    days = sum(1 for c in log.values() if c > 0)
    today_n = log.get(today.isoformat(), 0)
    tick = "✓" if today_n else "·"

    print(f"{bold(name)}  {dim(f'today {tick} {today_n}   streak {cur}d   best {best}d   {days} days / {total} check-ins')}")
    print("     " + dim("".join(labels).rstrip()))
    row_names = ["", "Mon", "", "Wed", "", "Fri", ""]
    for row in range(7):
        line = [f"{row_names[row]:<4} "]
        for w in range(weeks):
            d = first + timedelta(weeks=w, days=row)
            if d > today:
                line.append("  ")
            else:
                line.append(cell(level_for(log.get(d.isoformat(), 0), goal)) + " ")
        print(dim(line[0]) + "".join(line[1:]).rstrip())
    legend = " ".join(cell(i) for i in range(5))
    print(f"{' ' * (weeks * 2 - 10)}{dim('Less')} {legend} {dim('More')}")
    print()


# ---------- commands ----------

def cmd_show(data, args):
    habits = data["habits"]
    if not habits:
        print("No habits yet. Start one with:  habit add <name>")
        return
    names = [find(data, args.name)] if getattr(args, "name", None) else sorted(habits, key=str.lower)
    print()
    for n in names:
        render(n, habits[n])


def cmd_add(data, args):
    if any(k.lower() == args.name.lower() for k in data["habits"]):
        die(f"'{args.name}' already exists")
    if args.goal < 1:
        die("--goal must be at least 1")
    data["habits"][args.name] = {"goal": args.goal, "log": {}}
    save(data)
    print(f"Added '{args.name}'. Check in with:  habit done {args.name}")


def cmd_done(data, args, sign=1):
    if args.n < 1:
        die("-n must be at least 1")
    name = find(data, args.name)
    d = parse_date(args.date)
    if d > date.today():
        die("can't log the future")
    log = data["habits"][name]["log"]
    key = d.isoformat()
    n = max(0, log.get(key, 0) + sign * args.n)
    if n:
        log[key] = n
    else:
        log.pop(key, None)
    save(data)
    if sys.stdout.isatty():
        render(name, data["habits"][name])
    else:  # called from a script or the assistant: keep it short
        print(f"{name}: {n} check-in{'s' if n != 1 else ''} on {key}")


def cmd_rm(data, args):
    name = find(data, args.name)
    if not args.yes:
        try:
            ans = input(f"Delete '{name}' and all its history? [y/N] ")
        except EOFError:  # no terminal to answer from: treat as "no"
            ans = ""
            print()
        if ans.strip().lower() not in ("y", "yes"):
            print("Cancelled.")
            return
    del data["habits"][name]
    save(data)
    print(f"Deleted '{name}'.")


def cmd_list(data, args):
    today = date.today().isoformat()
    for n in sorted(data["habits"], key=str.lower):
        h = data["habits"][n]
        cur, _ = streaks(h["log"], date.today())
        mark = "✓" if h["log"].get(today) else " "
        print(f" [{mark}] {n:<20} streak {f'{cur}d':<5} goal {h.get('goal', DEFAULT_GOAL)}/day")


def cmd_json(data, args):
    """Machine-readable grid, used by the KDE Plasma widget (and, compact, by Jarvis)."""
    today = date.today()
    weeks = max(1, min(53, args.weeks))
    if args.compact:   # small enough for an AI to read cheaply: counts per day as one string
        out = []
        for name in sorted(data["habits"], key=str.lower):
            h = data["habits"][name]
            log = h["log"]
            cur, best = streaks(log, today)
            days = [log.get((today - timedelta(days=i)).isoformat(), 0) for i in range(weeks * 7 - 1, -1, -1)]
            out.append({"name": name, "goal": h.get("goal", DEFAULT_GOAL), "today": log.get(today.isoformat(), 0),
                        "streak": cur, "best": best, "days": ",".join(map(str, days))})
        print(json.dumps({"today": today.isoformat(), "habits": out}, separators=(",", ":")))
        return
    first = grid_start(today, weeks)
    out = []
    for name in sorted(data["habits"], key=str.lower):
        h = data["habits"][name]
        log, goal = h["log"], h.get("goal", DEFAULT_GOAL)
        cols = []
        for w in range(weeks):
            sunday = first + timedelta(weeks=w)
            days = []
            for r in range(7):
                d = sunday + timedelta(days=r)
                if d > today:
                    days.append(None)
                else:
                    n = log.get(d.isoformat(), 0)
                    days.append({"date": d.isoformat(), "n": n, "level": level_for(n, goal)})
            cols.append({"month": sunday.strftime("%b") if sunday.day <= 7 else "", "days": days})
        cur, best = streaks(log, today)
        out.append({
            "name": name, "goal": goal, "today": log.get(today.isoformat(), 0),
            "streak": cur, "best": best,
            "days": sum(1 for c in log.values() if c > 0),
            "total": sum(c for c in log.values() if c > 0),
            "weeks": cols,
        })
    print(json.dumps({"today": today.isoformat(), "habits": out}))


def main():
    p = argparse.ArgumentParser(prog="habit", description="GitHub-style habit tracker",
                                formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__)
    sub = p.add_subparsers(dest="cmd")

    s = sub.add_parser("show", help="show habits (default)")
    s.add_argument("name", nargs="?")
    s.set_defaults(fn=cmd_show)

    s = sub.add_parser("add", help="create a habit")
    s.add_argument("name")
    s.add_argument("--goal", type=int, default=DEFAULT_GOAL,
                   help=f"check-ins per day for the darkest green (default {DEFAULT_GOAL})")
    s.set_defaults(fn=cmd_add)

    for cmd, sign, hlp in (("done", 1, "check in"), ("undo", -1, "remove a check-in")):
        s = sub.add_parser(cmd, aliases=[cmd[0]], help=hlp)
        s.add_argument("name")
        s.add_argument("-n", type=int, default=1, help="how many (default 1)")
        s.add_argument("--date", help="YYYY-MM-DD or 'yesterday' (default today)")
        s.set_defaults(fn=lambda d, a, sign=sign: cmd_done(d, a, sign))

    s = sub.add_parser("rm", help="delete a habit")
    s.add_argument("name")
    s.add_argument("-y", "--yes", action="store_true")
    s.set_defaults(fn=cmd_rm)

    s = sub.add_parser("list", aliases=["ls"], help="list habits")
    s.set_defaults(fn=cmd_list)

    s = sub.add_parser("json", help="machine-readable output (used by the widget)")
    s.add_argument("--weeks", type=int, default=20)
    s.add_argument("--compact", action="store_true", help="short form: daily counts as one string")
    s.set_defaults(fn=cmd_json)

    args = p.parse_args()
    data = load()
    getattr(args, "fn", cmd_show)(data, args)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print()
