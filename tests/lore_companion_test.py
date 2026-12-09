import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from lore_companion import canonical
from lore_suggest import suggest

class LoreExport(unittest.TestCase):
    def test_date_precision_and_sort(self):
        doc = canonical({"deeds": [
            {"id":"b","year":25,"month":12,"day":5,"title":"Later","story":"Text"},
            {"id":"a","year":24,"title":"Before","story":"First\nsecond"}
        ]}, 0, 1, 1)
        self.assertIn("a|24|0|0|Before|First second\nb|25|12|5|Later|Text", doc)
    def test_markup(self):
        with self.assertRaises(ValueError):
            canonical({"deeds":[{"id":"a","year":25,"title":"Title","story":"bad|markup"}]},0,1,1)
    def test_art(self):
        e = {"id":"a","year":25,"title":"Title","story":"Text","mapID":1440,
             "objectives":[{"displayID":123,"label":"Enemy"}]}
        doc = canonical({"deeds":[e]},0,1,1)
        self.assertTrue(doc.startswith("DEEDS2|"))
        self.assertTrue(doc.endswith("|1440|123:Enemy"))
        for bad in [0, True, "123", 10000001]:
            e["objectives"][0]["displayID"] = bad
            with self.assertRaises(ValueError):
                canonical({"deeds":[e]},0,1,1)
        e["objectives"][0] = {"displayID":123,"label":"Bad;label"}
        with self.assertRaises(ValueError):
            canonical({"deeds":[e]},0,1,1)
    def test_duplicate(self):
        e={"id":"a","year":25,"title":"Title","story":"Text"}
        with self.assertRaises(ValueError):
            canonical({"deeds":[e,e]},0,1,1)

class LoreSuggestions(unittest.TestCase):
    def test_title_beats_body(self):
        hints = suggest("The battle above Southshore", "Ashenvale " * 8)
        self.assertEqual(hints["locations"][0]["mapID"], 1424)
        self.assertFalse(hints["ambiguous"])

    def test_word_boundaries_unknown(self):
        hints = suggest("Goldshireish", "Hoggerish, uncharted land")
        self.assertEqual(hints["locations"], [])
        self.assertEqual(hints["objectives"], [])

    def test_mentions_not_outcomes(self):
        hints = suggest("A road to Goldshire", "Hogger was not defeated.")
        self.assertEqual(hints["objectives"], [{"displayID":384,"label":"Hogger"}])

    def test_ambiguous(self):
        self.assertTrue(suggest("A road", "Ashenvale and Barrens")["ambiguous"])

    def test_website_preview(self):
        root = Path(__file__).resolve().parents[1]
        entries = json.loads((root / "development/deeds_preview.json").read_text())["deeds"]
        self.assertEqual(len(entries), 12)
        hints = {e["id"]:suggest(e["title"],e["story"]) for e in entries}
        self.assertTrue(all(s["locations"] for s in hints.values()))
        self.assertEqual(hints["the-call-from-ashenvale"]["locations"][0]["mapID"],1440)
        self.assertEqual(hints["the-siege-of-goldshire"]["locations"][0]["mapID"],1429)
        self.assertEqual(hints["the-siege-of-goldshire"]["objectives"][0]["label"],"Hogger")
        self.assertTrue(hints["the-long-road-to-a-nights-rest"]["ambiguous"])
        sys.path.insert(0, str(root / "development"))
        from deeds_preview import generate
        lua = generate(root)
        self.assertEqual(lua.count("{id="), 12)
        self.assertIn("ambiguous; illustrative only", lua)
        self.assertNotIn("ImportPasted",lua)
        self.assertNotIn("grant=",lua)

if __name__ == "__main__":
    unittest.main()
