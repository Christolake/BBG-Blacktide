"""Disposable test keys only; never use a live authority in CI."""
import hashlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import bst_console_core as c


class IconTests(unittest.TestCase):
    def test_approved_artwork_in_native_formats(self):
        from PIL import Image
        from console_icon import ARTWORK, ICO_SIZES, make_icon

        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            make_icon(out)
            with Image.open(ARTWORK) as source:
                self.assertEqual(source.mode, "RGBA")
                # The desktop silhouette should use nearly the whole square,
                # without relying on a few stray semi-transparent pixels.
                left, top, right, bottom = source.getchannel("A").point(
                    lambda a: 255 if a >= 128 else 0).getbbox()
                self.assertGreaterEqual(right - left, 960)
                self.assertGreaterEqual(bottom - top, 960)
                self.assertTrue(0 < left < right < 1024)
                self.assertTrue(0 < top < bottom < 1024)
                master = source.copy()
                master.putalpha(source.getchannel("A").point(lambda a: 255 if a >= 245 else a))
                expected = master.resize((256, 256), Image.Resampling.LANCZOS)
                for p in ((0, 0), (1023, 0), (0, 1023), (1023, 1023)):
                    self.assertEqual(source.getpixel(p)[3], 0)
                self.assertEqual(master.getpixel((512, 512))[3], 255)
                self.assertEqual(master.getpixel((420, 720))[3], 255)
            with Image.open(out / "blacktide-console.png") as png:
                self.assertEqual(png.mode, "RGBA")
                self.assertEqual(png.tobytes(), expected.tobytes())
            with Image.open(out / "blacktide-console.ico") as ico:
                self.assertEqual(ico.ico.sizes(), set(ICO_SIZES))
                self.assertEqual(ico.convert("RGBA").tobytes(), expected.tobytes())
                for size in ICO_SIZES:
                    icon = ico.ico.getimage(size).convert("RGBA")
                    # Tight framing can yield a one-level Lanczos alpha fringe
                    # at 16px. The empty corners must remain visually transparent.
                    for corner in ((0, 0), (0, size[1]-1), (size[0]-1, size[1]-1)):
                        self.assertLessEqual(icon.getpixel(corner)[3], 2)
                    self.assertEqual(icon.getpixel((size[0]//2, size[1]//2))[3], 255)
            with Image.open(out / "blacktide-console.icns") as icns:
                self.assertEqual(icns.size, (1024, 1024))
                self.assertEqual(icns.convert("RGBA").tobytes(), master.tobytes())


def pair():
    key = c.create_authority()
    numbers = key.private_numbers()
    return key, f"{numbers.public_numbers.n:0512x}", f"{numbers.d:x}"


class ConsoleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.gm, cls.gm_n, cls.gm_d = pair()
        cls.backup, cls.backup_n, cls.backup_d = pair()
        cls.new, cls.new_n, cls.new_d = pair()
        cls.bt_delegate, cls.bt_delegate_n, cls.bt_delegate_d = pair()
        cls.ttr_delegate, cls.ttr_delegate_n, cls.ttr_delegate_d = pair()
        cls.delegates = {"blacktide": ("Example Warchief", cls.bt_delegate_n),
                         "tiderises": ("Example Officer", cls.ttr_delegate_n)}
        cls.keys = {"Guild Master": cls.gm_n, "Backup (offline)": cls.backup_n}
        cls.rosters = {"blacktide": "ROSTER1\n0|Example Warchief\n3|Example Guard",
                       "tiderises": "ROSTER1\n2|Example Officer\n0|Other Warchief"}
        cls.now = 1800000000

    def bundle(self, private=None, **kwargs):
        kwargs.setdefault("delegations", self.delegates)
        return c.build_bundle(self.rosters, private or self.gm_d, keys=self.keys, now=self.now, **kwargs)

    def assert_signatures(self, documents, key):
        for value in documents.values():
            parts = value.split("\n", 3)
            if parts[0] == "P":
                sig, message = parts[2], parts[3]
                self.assertIn("blacktide,tiderises", message)
            else:
                head, sig = parts[1].rsplit("|", 1)
                payload = parts[2] + "\n" + parts[3]
                message = f"BST-RECORD-1|{head}|{hashlib.sha256(payload.encode()).hexdigest()}"
            key.public_key().verify(bytes.fromhex(sig), message.encode(), padding.PKCS1v15(), hashes.SHA256())

    def test_company_bundle_and_renewal(self):
        v, docs = self.bundle()
        self.assertEqual(v, 1)
        self.assertEqual(len(docs), 3)
        self.assert_signatures(docs, self.gm)
        self.assertEqual(self.bundle(previous_policy=docs["01-company-policy.txt"])[0], 2)
        for doc in docs.values():
            self.assertNotIn(self.gm_d, doc)
            self.assertNotIn(self.backup_d, doc)

    def test_independent_delegation(self):
        v, docs = self.bundle()
        policy = docs["01-company-policy.txt"].split("\n",3)[3]
        self.assertEqual(len(policy.splitlines()),3)
        head = policy.splitlines()[0].split("|")
        self.assertEqual(int(head[4])-int(head[3]),365*86400)
        bad = dict(self.delegates)
        bad["blacktide"] = ("Example Warchief", self.gm_n)
        with self.assertRaises(ValueError): self.bundle(delegations=bad)
        bad["blacktide"] = ("Wrong Name", self.bt_delegate_n)
        with self.assertRaises(ValueError): self.bundle(delegations=bad)
        bad["blacktide"] = ("Example Warchief", self.ttr_delegate_n)
        with self.assertRaises(ValueError): self.bundle(delegations=bad)
        with self.assertRaises(ValueError): self.bundle(delegations=None)

    def test_protected_gm_and_optional_delegate(self):
        _, bt, _ = pair(); _, ttr, _ = pair()
        updates={"blacktide":bt,"tiderises":ttr}
        v,docs=self.bundle(gm_updates=updates,delegations={})
        policy=docs["01-company-policy.txt"]
        self.assertIn("BST3|",policy)
        self.assertIn("|Example Warchief|Other Warchief",policy)
        self.assertIn("gm-blacktide|officer-roster|blacktide|Example Warchief|",policy)
        self.assertIn("gm-tiderises|officer-roster|tiderises|Other Warchief|",policy)
        self.assertEqual(self.bundle(gm_updates=updates,delegations={"tiderises":self.delegates["tiderises"]},previous_policy=policy)[0],2)
        with self.assertRaises(ValueError): self.bundle(gm_updates=updates,delegations={"blacktide":self.delegates["blacktide"]})
        with self.assertRaises(ValueError): self.bundle(previous_policy=policy)
        with self.assertRaises(ValueError): self.bundle(gm_updates={"blacktide":bt,"tiderises":bt},delegations={})

    def test_rank_one_gm_update_signer(self):
        _, bt, _ = pair(); _, ttr, _ = pair()
        rosters = dict(self.rosters)
        rosters["blacktide"] += "\n1|Example Leader"
        updates = {"blacktide":bt,"tiderises":ttr}
        signers = {"blacktide":"Example Leader","tiderises":"Other Warchief"}
        _, docs = c.build_bundle(rosters,self.gm_d,gm_updates=updates,gm_signers=signers,delegations={},keys=self.keys,now=self.now)
        self.assertIn("|Example Warchief|Other Warchief",docs["01-company-policy.txt"])
        self.assertIn("gm-blacktide|officer-roster|blacktide|Example Leader|",docs["01-company-policy.txt"])
        with self.assertRaises(ValueError):
            c.build_bundle(rosters,self.gm_d,gm_updates=updates,gm_signers={"blacktide":"Example Guard","tiderises":"Other Warchief"},delegations={},keys=self.keys,now=self.now)

    def test_invalid_authority_and_tampering(self):
        with self.assertRaises(ValueError):
            self.bundle(private=self.backup_d)
        _, docs = self.bundle()
        previous = docs["01-company-policy.txt"]
        with self.assertRaises(ValueError):
            self.bundle(previous_policy=previous.replace("blacktide,tiderises", "blacktide"))
        with self.assertRaises(ValueError):
            c.build_bundle({"blacktide": self.rosters["blacktide"]}, self.gm_d, keys=self.keys)

    def test_invalid_rosters(self):
        for raw in ("ROSTER1\n0|First\n3|Guard", "ROSTER1\n1|Officer", "ROSTER1\n0|First\n1|first",
                    "ROSTER1\n0|First\n1|Bad|Name", "0|First"):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                c.roster(raw, "tiderises")
        with self.assertRaises(ValueError):
            c.roster(self.rosters["blacktide"], "artissanus")

    def test_recovery(self):
        epoch, docs = c.create_recovery(self.new_n, self.new_d, self.backup_d, keys=self.keys)
        self.assertEqual(epoch, 1)
        raw = docs["00-recovery.txt"]
        kind, sig, payload = raw.split("\n", 2)
        self.assertEqual(kind, "K")
        self.backup.public_key().verify(bytes.fromhex(sig), payload.encode(), padding.PKCS1v15(), hashes.SHA256())
        self.assertEqual(c.recovery_state(raw, self.keys), (1, self.new_n))
        v, bundle = self.bundle(private=self.new_d, recovery=raw)
        self.assertEqual(v, c.STEP + 1)
        self.assert_signatures(bundle, self.new)
        with self.assertRaises(ValueError):
            self.bundle(recovery=raw)
        with self.assertRaises(ValueError):
            c.create_recovery(self.new_n, self.new_d, self.backup_d, raw, keys=self.keys)
        with self.assertRaises(ValueError):
            c.create_recovery(self.new_n, self.new_d, self.gm_d, keys=self.keys)
        with self.assertRaises(ValueError):
            c.create_recovery(self.new_n, self.gm_d, self.backup_d, keys=self.keys)

    def test_encrypted_authority_and_bundle_files(self):
        password = "test-only-long-passphrase"
        enc = c.encrypted_authority(self.new, password)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "encrypted.pem"
            path.write_bytes(enc)
            self.assertEqual(c.unlock_authority(path, password), (self.new_n, self.new_d))
            with self.assertRaises(ValueError):
                c.unlock_authority(path, "wrong")
            self.assertTrue(enc.startswith(b"-----BEGIN ENCRYPTED PRIVATE KEY-----"))
            _, docs = self.bundle()
            dest = c.write_bundle(tmp, "Test-1", docs)
            self.assertEqual({p.name for p in dest.iterdir()}, set(docs))
            with self.assertRaises(FileExistsError):
                c.write_bundle(tmp, "Test-1", docs)
            with self.assertRaises(ValueError):
                c.write_bundle(tmp, "Test-2", {"private.pem": "secret"})
            self.assertFalse((Path(tmp) / "Test-2").exists())

    def test_actual_addon_verifier(self):
        lua = shutil.which("lua5.1") or shutil.which("texlua")
        if not lua:
            self.skipTest("Lua verifier unavailable")
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)
            (path / "gm.txt").write_text(self.gm_n)
            (path / "backup.txt").write_text(self.backup_n)
            (path / "delegate-test-only.txt").write_text(self.bt_delegate_d)
            _, docs = self.bundle()
            c.write_bundle(path, "initial", docs)
            _, rec = c.create_recovery(self.new_n, self.new_d, self.backup_d, keys=self.keys)
            c.write_bundle(path, "recovery", rec)
            _, replacement = self.bundle(private=self.new_d, recovery=rec["00-recovery.txt"])
            c.write_bundle(path, "replacement", replacement)
            repo = Path(__file__).resolve().parents[1]
            subprocess.run([lua, "tests/bst_console_integration.lua", tmp], cwd=repo, check=True)

    def test_isolated_practice_context(self):
        lua = shutil.which("lua5.1") or shutil.which("texlua")
        if not lua:
            self.skipTest("Lua verifier unavailable")
        root = Path(__file__).resolve().parents[1]
        sys.path.insert(0, str(root / "development"))
        from test_assets import factories
        rosters = {
            "blacktide": "ROSTER1\n3|QA Blacktide Guard\n0|QA Blacktide Master\n1|QA Warchief",
            "tiderises": "ROSTER1\n1|QA Tide Guard\n0|QA Tide Master\n2|QA Tide Officer",
        }
        delegates = {"blacktide": ("QA Warchief", self.bt_delegate_n),
                     "tiderises": ("QA Tide Officer", self.ttr_delegate_n)}
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)
            (path / "TestFactories.lua").write_text(factories(root), encoding="utf-8")
            for name, value in {"gm.txt": self.gm_n, "backup.txt": self.backup_n,
                                "officer-key.txt": self.ttr_delegate_d,
                                "primary-roster.txt": rosters["blacktide"],
                                "officer-roster.txt": rosters["tiderises"]}.items():
                (path / name).write_text(value, encoding="ascii")
            _, initial = c.build_bundle(rosters, self.gm_d, delegations=delegates, keys=self.keys, now=self.now)
            c.write_bundle(path, "initial", initial)
            _, rec = c.create_recovery(self.new_n, self.new_d, self.backup_d, keys=self.keys)
            c.write_bundle(path, "recovery", rec)
            _, replacement = c.build_bundle(rosters, self.new_d, delegations=delegates, keys=self.keys,
                                            now=self.now, recovery=rec["00-recovery.txt"])
            c.write_bundle(path, "replacement", replacement)
            subprocess.run([lua, "tests/bst_practice.lua", tmp], cwd=root, check=True)

    def test_bundled_public_anchors(self):
        keys = c.anchors()
        self.assertIn("Guild Master", keys)
        self.assertIn("Backup (offline)", keys)
        self.assertNotEqual(keys["Guild Master"], keys["Backup (offline)"])
        for name in ("Guild Master", "Backup (offline)"):
            c.modulus(keys[name])


if __name__ == "__main__":
    unittest.main()
