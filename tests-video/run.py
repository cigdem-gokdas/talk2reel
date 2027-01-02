"""One test video, start to finish: transcribe, cut the hums and the repeated sentence, render, compare with the truth."""
import os; os.environ["EDITLIKEME_STYLE"] = "/nonexistent/style.json"  # tests start without habits
import json, os, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__)); work = os.path.join(here, "..", ".build", "tv")
editlikeme = os.path.join(here, "..", ".build", "release", "editlikeme"); kind = sys.argv[1]
p = lambda e: os.path.join(work, kind + e)
def sh(*a, ok=(0,)):
    r = subprocess.run(a, capture_output=True, text=True)
    if r.returncode not in ok: sys.exit(f"{kind}: {' '.join(a[:3])}\n{r.stdout}{r.stderr}")
    return r.stdout
for e in (".edit.json", ".reel.mp4"):
    if os.path.exists(p(e)): os.remove(p(e))
sh(editlikeme, "transcribe", p(".mov"), "--out", p(".edit.json"))
edit = json.load(open(p(".edit.json"))); truth = json.load(open(p(".mov.truth.json")))["said"]
gone = [t for i, t in enumerate(truth) if t["text"] == "ııı" or i == 2]
mid = lambda i: (i["start"] + i["end"]) / 2
edit["cuts"] = [{"from": i["id"], "to": i["id"], "why": "test"} for i in edit["items"] if any(g["start"] <= mid(i) <= g["end"] for g in gone)]
json.dump(edit, open(p(".edit.json"), "w"), ensure_ascii=False)
spans = [tuple(map(float, l.split())) for l in sh(editlikeme, "spans", p(".edit.json")).split("\n") if l]
sh(editlikeme, "render", p(".edit.json"), "--out", p(".reel.mp4"))
frame, bad = 1 / 30, []
for t in truth:
    inside = [s for s in spans if s[0] < t["end"] - frame and s[1] > t["start"] + frame]
    if t in gone and inside: bad.append(f"left in: {t['text']}")
    if t not in gone and not any(s[0] <= t["start"] + frame and s[1] >= t["end"] - frame for s in spans): bad.append(f"clipped: {t['text']} {t['start']:.2f}-{t['end']:.2f} {inside}")
picture, tone = [[float(x) for x in l.split()] for l in sh(os.path.join(work, "marks"), p(".reel.mp4")).split("\n")[:2]]
kept = sum(t not in gone for t in truth)
if not len(picture) == len(tone) == kept: bad.append(f"sync marks: picture {len(picture)}, sound {len(tone)}, wanted {kept}")
drift = max((abs(a - b) for a, b in zip(picture, tone)), default=9)
if drift > frame: bad.append("picture and sound drift apart")
print(f"{kind:10} drift {drift*1000:4.0f} ms  sentences kept {kept}  spans {len(spans)}  {'OK' if not bad else 'WRONG ' + '; '.join(bad)}")
print(sh(editlikeme, "check", p(".edit.json"), p(".reel.mp4"), ok=(0, 1)))
sys.exit(bool(bad))
