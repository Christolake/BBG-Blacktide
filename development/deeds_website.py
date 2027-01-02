"""Build a local edition from a saved public homepage, without running site code.

Run python development/deeds_website.py .release/site.html
Use .release/DeedsSamples.lua in place of DeedsSamples.lua in the local build.
No roster, byline, participant arrays, gallery assets or trust records are imported.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MONTHS = "January February March April May June July August September October November December".split()


def quote(text):
    if not isinstance(text, str) or not text.strip() or re.search(r"[|\x00-\x09\x0b-\x1f]", text):
        raise ValueError("Expected plain editorial text")
    return json.dumps(text, ensure_ascii=False)


def extract(html):
    data, _ = json.JSONDecoder().raw_decode(html.split("window.CHRON=", 1)[1].lstrip())
    events = [e for e in data["events"] if e.get("odyssey") is True and not e.get("hidden")]
    if not 1 <= len(events) <= 100:
        raise ValueError("Unexpected number of Deeds")
    rows = []
    seen = set()
    for e in sorted(events, key=lambda e: e["sort"], reverse=True):
        key = e["id"]
        if key in seen or not re.fullmatch("[a-z0-9-]+", key):
            raise ValueError("Invalid event ID")
        seen.add(key)
        year = int(re.fullmatch(r"Year (\d+)", e["year"])[1])
        month, _, day = e.get("date", "").partition(" ")
        story = e["detailed"]
        if e.get("story") or len(story.encode()) > 24000 or len(e["title"].encode()) > 180:
            raise ValueError("Review additional or oversized content before building")
        rows.append("{id=%s,year=%d,month=%d,day=%d,title=%s,story=%s}," % (
            quote(key), year, MONTHS.index(month)+1 if month else 0,
            int(day or 0), quote(e["title"]), quote(story)))
    return "BT.WebDeeds={entries={\n" + "\n".join(rows) + "\n}}\n"


if __name__ == "__main__":
    source = Path(sys.argv[1]).read_text(encoding="utf-8")
    output = ROOT / ".release" / "DeedsSamples.lua"
    output.parent.mkdir(exist_ok=True)
    output.write_bytes((ROOT / "DeedsSamples.lua").read_bytes() + b"\n" + extract(source).encode())
