"""Verify QA cannot enter real mode, and explicit candidate supports both modes."""
from pathlib import Path
import sys
import unittest
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from bst_console import launch_mode

class LaunchMode(unittest.TestCase):
    def test_qa(self):
        self.assertEqual(launch_mode([], True), "practice")
        self.assertEqual(launch_mode(["--real"], True), "invalid")
        self.assertEqual(launch_mode(["--practice"], True), "practice")
    def test_candidate(self):
        self.assertEqual(launch_mode([], True, True), "real")
        self.assertEqual(launch_mode(["--practice"], True, True), "practice")
        self.assertEqual(launch_mode(["--check-build"], True, True), "check")
        self.assertEqual(launch_mode(["--unknown"], True, True), "invalid")
    def test_source(self):
        self.assertEqual(launch_mode([], False), "real")

if __name__ == "__main__":
    unittest.main()
