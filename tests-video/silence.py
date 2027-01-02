"""A cup is held up in a silence. Nobody says a word, but it must stay, and the silences where nothing happens must go."""
import json, os, subprocess, sys
os.environ["EDITLIKEME_STYLE"] = "/nonexistent/style.json"
here = os.path.dirname(os.path.abspath(__file__)); work = os.path.join(here, "..", ".build", "tv"); tool = os.path.join(here, "..", ".build", "release", "editlikeme")
p = lambda e: os.path.join(work, "shown" + e)
def sh(*a):
    r = subprocess.run(a, capture_output=True, text=True)
    if r.returncode: sys.exit(f"{a[1]}: {r.stdout}{r.stderr}")
    return r.stdout
for e in (".edit.json", ".reel.mp4", ".silences.jpg"):
    if os.path.exists(p(e)): os.remove(p(e))
told = sh(tool, "transcribe", p(".mov"), "--out", p(".edit.json"))
edit = json.load(open(p(".edit.json"))); end = json.load(open(p(".mov.truth.json")))["said"][2]["end"]
quiet = [i for i in edit["items"] if i["kind"] == "quiet"]; kept = [i for i in quiet if any(k["from"] <= i["id"] <= k["to"] for k in edit["keeps"])]
spans = lambda: [tuple(map(float, l.split())) for l in sh(tool, "spans", p(".edit.json")).split("\n") if l]
seen = lambda: any(a <= end + 0.5 and b >= end + 1.7 for a, b in spans())
bad = []
def ok(what, good): print(("ok     " if good else "WRONG  ") + what); good or bad.append(what)
ok(f"{len(quiet)} silences found, more than the one with the cup", len(quiet) >= 2)
ok("only the cup stays: " + str([(round(i["start"], 1), i["text"]) for i in kept]), len(kept) == 1 and abs(kept[0]["start"] - end) < 0.4)
ok("the cup is in the result, whole", seen())
ok("the transcript names it", "the picture moves" in told and "--silences" in told)
pages = sh(tool, "look", p(".edit.json"), "--silences").split("\n")
ok("its pictures can be looked at", " pictures on 1 page" in pages[1] and os.path.samefile(pages[0], p(".silences.jpg")) and os.path.getsize(pages[0]) > 5000)
sh(tool, "render", p(".edit.json"), "--draft", "--out", p(".reel.mp4"))
edit["cuts"] = [{"from": edit["items"][0]["id"], "to": edit["items"][0]["id"], "why": "test"}]; json.dump(edit, open(p(".edit.json"), "w"))
ok("a new list of cuts does not lose it", seen())
edit["keeps"] = []; json.dump(edit, open(p(".edit.json"), "w"))
ok("without the keep it is an ordinary pause", not seen())
sys.exit(bool(bad))
