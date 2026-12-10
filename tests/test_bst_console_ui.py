"""Desktop integration: drive real Tk widgets with disposable inputs only.

Dialog automation substitutes only user responses, not signing/verification.
Run under an available local display (xvfb-run on headless Linux).
"""
from pathlib import Path
import tempfile
import json
import tkinter as tk
from unittest import mock
import unittest

import test_bst_console as fixtures
from test_bst_console import c
import bst_console as ui


class DesktopTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        fixtures.ConsoleTests.setUpClass()

    def setUp(self):
        self.root = tk.Tk()
        self.addCleanup(self.root.destroy)
        self.app = ui.Console(self.root)
        self.root.update()
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name)
        self.fixture = fixtures.ConsoleTests
        for guild, raw in self.fixture.rosters.items():
            self.app.rosters[guild].insert("1.0", raw)
            self.root.update()
            _, public, _ = fixtures.pair()
            document = self.path / (guild + "-gm.txt")
            document.write_text(public, encoding="ascii")
            self.app.gm_public[guild].set(str(document))
            name = "Example Guard" if guild=="blacktide" else "Example Officer"
            public = self.fixture.delegates[guild][1]
            picker = self.app.delegate_choices[guild]
            picker.set(next(label for label, candidate in self.app.delegate_options[guild].items() if candidate == name))
            picker.event_generate("<<ComboboxSelected>>")
            self.root.update()
            document = self.path / (guild + ".txt")
            document.write_text(public, encoding="ascii")
            self.app.delegate_public[guild].set(str(document))
        self.root.update()
        self.app.first.set(True)
        patcher = mock.patch.object(c, "anchors", return_value=self.fixture.keys)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_compact_layout_and_tabs(self):
        self.assertIsNotNone(self.app.icon)
        self.assertEqual((self.app.icon.width(), self.app.icon.height()), (256, 256))
        self.assertEqual((self.app.header_icon.width(), self.app.header_icon.height()), (64, 64))
        self.root.geometry("710x480")
        self.root.update()
        self.assertEqual(len(self.app.tabs.tabs()), 3)
        self.assertEqual(self.root.cget("bg"), ui.BG)
        style = ui.ttk.Style(self.root)
        self.assertEqual(style.lookup("TNotebook.Tab", "background", ("selected",)), ui.RED)
        self.assertEqual(style.lookup("Primary.TButton", "background"), ui.RED)
        self.assertEqual(style.lookup("TEntry", "fieldbackground", ("readonly",)), ui.FIELD)
        self.assertTrue(all(path.is_file() for path in ui.font_paths()))

        for content in (self.app.company, self.app.emergency, self.app.delegates):
            self.app.tabs.select(content.master.master)
            self.root.update()
            self.assertGreater(content.winfo_height(), 0)
            canvas = content.master
            canvas.yview_moveto(1)
            self.root.update()
            self.assertAlmostEqual(canvas.yview()[1], 1.0, places=2)

    def seal(self, private, approve=True):
        with mock.patch.object(ui.messagebox, "askyesno", return_value=approve), \
             mock.patch.object(ui.filedialog, "askdirectory", return_value=str(self.path)), \
             mock.patch.object(self.app, "choose_private", return_value=(None, private)), \
             mock.patch.object(ui.messagebox, "showinfo") as info, \
             mock.patch.object(ui.messagebox, "showerror") as error:
            self.app.guard(self.app.seal)()
            return info.called, error.called

    def test_seal_review_and_renewal(self):
        self.assertEqual(self.seal(self.fixture.gm_d, approve=False), (False, False))
        self.assertFalse((self.path / "Company-Seal-1").exists())
        self.assertEqual(self.seal(self.fixture.backup_d), (False, True))
        self.assertFalse((self.path / "Company-Seal-1").exists())
        self.assertEqual(self.seal(self.fixture.gm_d), (True, False))
        first = self.path / "Company-Seal-1"
        docs = {f.name: f.read_text(encoding="utf-8") for f in first.iterdir()}
        self.assertEqual(len(docs), 3)
        self.assertEqual(c.policy_version(docs["01-company-policy.txt"], 0, self.fixture.gm_n), 2)
        for value in docs.values():
            self.assertNotIn(self.fixture.gm_d, value)
        self.app.previous.set(str(first / "01-company-policy.txt"))
        self.app.first.set(False)
        self.assertEqual(self.seal(self.fixture.gm_d), (True, False))
        self.assertTrue((self.path / "Company-Seal-2").exists())

    def test_practice_mode_uses_only_disposable_anchors(self):
        path = self.path / "practice.json"
        payload = {"purpose": "Blacktide fictional practice only", "keys": dict(self.fixture.keys)}
        path.write_text(json.dumps(payload), encoding="ascii")
        keys = ui.load_practice_keys(path)
        self.assertEqual(keys, self.fixture.keys)
        payload["keys"]["Guild Master"] = ui.anchors()["Guild Master"]
        path.write_text(json.dumps(payload), encoding="ascii")
        with self.assertRaises(ValueError):
            ui.load_practice_keys(path)
        window = tk.Toplevel(self.root)
        practice = ui.Console(window, keys)
        self.assertIn("PRACTICE ONLY", window.title())
        self.assertEqual(practice.practice_keys, keys)
        window.destroy()

    def test_officer_picker_from_roster(self):
        guild = "blacktide"
        self.root.update()
        picker = self.app.delegate_choices[guild]
        options = self.app.delegate_options[guild]
        self.assertEqual(set(options.values()), {"Example Guard"})
        self.assertEqual(str(picker.cget("state")), "readonly")
        self.assertIn("Example Guard", picker.get())
        old_public = self.app.delegate_public[guild].get()
        self.assertTrue(old_public)
        picker.set(next(label for label, name in options.items() if name == "Example Guard"))
        picker.event_generate("<<ComboboxSelected>>")
        self.root.update()
        self.assertEqual(self.app.delegate_names[guild].get(), "Example Guard")
        self.assertEqual(self.app.delegate_public[guild].get(), old_public)
        self.app.clear_delegate(guild)
        self.assertEqual(self.app.delegate_names[guild].get(), "")
        self.assertEqual(self.app.delegate_public[guild].get(), "")
        picker.set(next(label for label, name in options.items() if name == "Example Guard"))
        self.app.select_delegate(guild)
        self.app.delegate_public[guild].set(old_public)
        self.app.rosters[guild].delete("1.0", "end")
        self.app.rosters[guild].insert("1.0", "ROSTER1\n0|Example Warchief")
        self.root.update()
        self.assertEqual(self.app.delegate_names[guild].get(), "")
        self.assertEqual(self.app.delegate_public[guild].get(), "")
        self.assertFalse(self.app.delegate_options[guild])
        self.app.rosters[guild].insert("end", "\n4|Invalid Officer")
        self.root.update()
        self.assertEqual(str(picker.cget("state")), "disabled")
        self.assertFalse(self.app.delegate_options[guild])

    def test_optional_delegates_and_rank_one_gm(self):
        guild = "blacktide"
        self.app.rosters[guild].insert("end", "\n1|Example Leader")
        self.root.update()
        picker = self.app.gm_choices[guild]
        self.assertEqual(set(self.app.gm_options[guild].values()), {"Example Leader", "Example Warchief"})
        self.assertEqual(set(self.app.gm_options["tiderises"].values()), {"Other Warchief"})
        existing_key = self.app.gm_public[guild].get()
        self.assertTrue(existing_key)
        picker.set(next(label for label, name in self.app.gm_options[guild].items() if name == "Example Leader"))
        picker.event_generate("<<ComboboxSelected>>")
        self.root.update()
        self.assertEqual(self.app.gm_names[guild], "Example Leader")
        self.assertEqual(self.app.gm_public[guild].get(), "")
        self.assertNotIn("Example Leader", self.app.delegate_options[guild].values())
        _, public, _ = fixtures.pair()
        new_key = self.path / "rank-one-gm.txt"
        new_key.write_text(public, encoding="ascii")
        self.app.gm_public[guild].set(str(new_key))
        for g in c.GUILDS:
            self.app.clear_delegate(g)
            self.assertEqual(self.app.delegate_choices[g].get(), "No additional delegate")
        self.assertEqual(self.seal(self.fixture.gm_d), (True, False))
        policy = (self.path / "Company-Seal-1" / "01-company-policy.txt").read_text(encoding="utf-8")
        self.assertIn("gm-blacktide|officer-roster|blacktide|Example Leader|", policy)
        self.assertIn("gm-tiderises|officer-roster|tiderises|Other Warchief|", policy)
        self.assertNotIn("roster-blacktide|", policy)
        self.assertNotIn("roster-tiderises|", policy)

    def test_missing_roster_and_cancel_key(self):
        self.app.rosters["blacktide"].delete("1.0", "end")
        with mock.patch.object(ui.messagebox, "showerror") as error, \
             mock.patch.object(self.app, "choose_private") as signer:
            self.app.seal()
            self.assertIn("Step 1", error.call_args.args[0])
            signer.assert_not_called()
        with mock.patch.object(ui.messagebox, "askyesnocancel", return_value=None), \
             mock.patch.object(ui.simpledialog, "askstring") as prompt:
            self.assertEqual(self.app.choose_private("GM key", True), (None, None))
            prompt.assert_not_called()

    def test_recovery_review(self):
        self.app.first_recovery.set(True)
        with mock.patch.object(ui.messagebox, "askyesno", return_value=True), \
             mock.patch.object(ui.filedialog, "askdirectory", return_value=str(self.path)), \
             mock.patch.object(self.app, "unlock", return_value=(self.fixture.new_n, self.fixture.new_d)), \
             mock.patch.object(self.app, "choose_private", return_value=(None, self.fixture.backup_d)), \
             mock.patch.object(ui.messagebox, "showinfo") as info, \
             mock.patch.object(ui.messagebox, "showerror") as error:
            self.app.guard(self.app.recover)()
            self.assertTrue(info.called)
            self.assertFalse(error.called)
        doc = (self.path / "Company-Recovery-1" / "00-recovery.txt").read_text(encoding="utf-8")
        self.assertEqual(c.recovery_state(doc, self.fixture.keys), (1, self.fixture.new_n))
        self.assertNotIn(self.fixture.backup_d, doc)


if __name__ == "__main__":
    unittest.main()
