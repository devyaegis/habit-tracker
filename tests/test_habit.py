"""Tests for habit.py. Run from the repository root: python -m unittest discover -s tests"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

import habit  # noqa: E402


class LevelTest(unittest.TestCase):
    def test_zero_is_empty(self):
        self.assertEqual(habit.level_for(0, 4), 0)

    def test_scales_with_goal(self):
        self.assertEqual([habit.level_for(n, 4) for n in range(1, 6)], [1, 2, 3, 4, 4])
        self.assertEqual([habit.level_for(n, 8) for n in (1, 2, 3, 7, 8)], [1, 1, 2, 4, 4])

    def test_any_check_in_is_visible(self):
        self.assertEqual(habit.level_for(1, 100), 1)


class StreakTest(unittest.TestCase):
    today = date(2026, 3, 10)

    def log(self, *days_ago):
        return {(self.today - timedelta(days=d)).isoformat(): 1 for d in days_ago}

    def test_empty(self):
        self.assertEqual(habit.streaks({}, self.today), (0, 0))

    def test_streak_includes_today(self):
        self.assertEqual(habit.streaks(self.log(0, 1, 2), self.today), (3, 3))

    def test_streak_survives_until_today_is_logged(self):
        self.assertEqual(habit.streaks(self.log(1, 2), self.today), (2, 2))

    def test_gap_breaks_streak_but_keeps_best(self):
        self.assertEqual(habit.streaks(self.log(0, 5, 6, 7, 8), self.today), (1, 4))

    def test_zero_counts_are_ignored(self):
        log = self.log(0, 1)
        log[self.today.isoformat()] = 0
        self.assertEqual(habit.streaks(log, self.today), (1, 1))


class GridTest(unittest.TestCase):
    def test_grid_starts_on_sunday_and_ends_with_this_week(self):
        for offset in range(7):
            today = date(2026, 3, 8) + timedelta(days=offset)  # 2026-03-08 is a Sunday
            first = habit.grid_start(today, 5)
            self.assertEqual(first.weekday(), 6)
            last_sunday = first + timedelta(weeks=4)
            self.assertTrue(last_sunday <= today < last_sunday + timedelta(days=7))


class CliTest(unittest.TestCase):
    """Runs the real command against a throwaway data directory."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.env = dict(os.environ, XDG_DATA_HOME=self.tmp.name, PYTHONIOENCODING="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def habit(self, *args, ok=True):
        r = subprocess.run([sys.executable, str(ROOT / "habit.py"), *args],
                           env=self.env, capture_output=True, text=True, encoding="utf-8")
        if ok:
            self.assertEqual(r.returncode, 0, r.stderr)
        else:
            self.assertNotEqual(r.returncode, 0)
        return r

    def data(self):
        path = Path(self.tmp.name) / "habit-tracker" / "habits.json"
        return json.loads(path.read_text(encoding="utf-8"))

    def test_add_done_undo(self):
        today = date.today().isoformat()
        self.habit("add", "Gym")
        self.habit("done", "gym")
        self.habit("d", "gy", "-n", "2")  # alias and prefix match
        self.assertEqual(self.data()["habits"]["Gym"]["log"], {today: 3})
        self.habit("undo", "gym", "-n", "3")
        self.assertEqual(self.data()["habits"]["Gym"]["log"], {})

    def test_backfill_and_future(self):
        yesterday = (date.today() - timedelta(days=1)).isoformat()
        self.habit("add", "read")
        self.habit("done", "read", "--date", "yesterday")
        self.assertEqual(self.data()["habits"]["read"]["log"], {yesterday: 1})
        tomorrow = (date.today() + timedelta(days=1)).isoformat()
        self.assertIn("future", self.habit("done", "read", "--date", tomorrow, ok=False).stderr)

    def test_rejects_bad_input(self):
        self.habit("add", "read")
        self.habit("add", "READ", ok=False)              # duplicate, case-insensitive
        self.habit("add", "x", "--goal", "0", ok=False)
        self.habit("done", "read", "-n", "-2", ok=False)
        self.habit("done", "nope", ok=False)
        self.habit("done", "read", "--date", "13/01/2026", ok=False)

    def test_ambiguous_prefix(self):
        self.habit("add", "gym")
        self.habit("add", "guitar")
        self.assertIn("ambiguous", self.habit("done", "g", ok=False).stderr)

    def test_rm(self):
        self.habit("add", "gym")
        self.habit("rm", "gym", "-y")
        self.assertEqual(self.data()["habits"], {})

    def test_json(self):
        self.habit("add", "water", "--goal", "8")
        self.habit("done", "water", "-n", "4")
        out = json.loads(self.habit("json", "--weeks", "3").stdout)
        self.assertEqual(out["today"], date.today().isoformat())
        h = out["habits"][0]
        self.assertEqual((h["name"], h["goal"], h["today"], h["streak"], h["total"]), ("water", 8, 4, 1, 4))
        self.assertEqual(len(h["weeks"]), 3)
        days = [d for w in h["weeks"] for d in w["days"] if d is not None]
        self.assertEqual(days[-1], {"date": date.today().isoformat(), "n": 4, "level": 2})

    def test_json_compact(self):
        self.habit("add", "water")
        self.habit("done", "water", "-n", "2")
        h = json.loads(self.habit("json", "--weeks", "2", "--compact").stdout)["habits"][0]
        counts = h["days"].split(",")
        self.assertEqual(len(counts), 14)
        self.assertEqual(counts[-1], "2")

    def test_show_without_color(self):
        self.habit("add", "gym")
        self.habit("done", "gym")
        out = self.habit("show", "gym").stdout
        self.assertIn("streak 1d", out)
        self.assertNotIn("\x1b[", out)  # not a terminal, so plain characters


if __name__ == "__main__":
    unittest.main()
