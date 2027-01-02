"""Three cameras, one dance, one song. Every cut must lie on a beat, every camera must show the flash when the beat is heard, upright and in its own colour."""
import json, os, subprocess, sys, time
os.environ["EDITLIKEME_STYLE"] = "/nonexistent/style.json"
here = os.path.dirname(os.path.abspath(__file__)); work = os.path.join(here, "..", ".build", "tv"); tool = os.path.join(here, "..", ".build", "release", "editlikeme"); d = os.path.join(work, "dance")
p = lambda n: os.path.join(d, n)
def sh(*a, good=True):
    t = time.time(); r = subprocess.run(a, capture_output=True, text=True)
    if time.time() - t > 15: print(f"slow   {a[1]} {time.time() - t:.0f} s")
    if good and r.returncode: sys.exit(f"{a[1]}: {r.stdout}{r.stderr}")
    return r.stdout + r.stderr
bad = []
def ok(what, good): print(("ok     " if good else "WRONG  ") + what); good or bad.append(what)
for f in ("t.edit.json", "t.reel.mp4", "t.proposal.json"):
    if os.path.exists(p(f)): os.remove(p(f))
told = sh(tool, "gather", d, "--music", p("song.m4a"), "--no-words", "--shape", "wide", "--out", p("t.edit.json"))
e = json.load(open(p("t.edit.json"))); truth = [2.37, 5.81, 1.20]
off = [abs(c.get("offset", 99) - t) for c, t in zip(e["clips"], truth)]
ok(f"places in the song, worst {max(off)*1000:.0f} ms", max(off) < 0.012)
ok("a silent clip and a photo have no place", all("offset" not in c for c in e["clips"][3:]))
ok("112 beats a minute", "MUSIC 112" in told)
start, beat, first = 6.5, 60 / 112, 0.6
e["music"][0]["start"] = start
takes = [(1, 2), (3, 4), (2, 2), (3, 1), (1, 1), (4, 3), (5, 2), (2, 4)]
e["takes"] = [dict(clip=c, beats=b, volume=0, **({"from": 0.5, "speed": 0.5} if c == 4 else {"from": 0, "push": 1.1} if c == 5 else {})) for c, b in takes]
json.dump(e, open(p("t.edit.json"), "w"))
sh(tool, "render", p("t.edit.json"), "--out", p("t.reel.mp4"))
rows = [list(map(float, l.split())) for l in sh(os.path.join(work, "seen"), p("t.reel.mp4")).split("\n") if l]
ground = {1: "blue", 2: "green", 3: "orange", 4: "violet", 5: "yellow"}
def name(r, g, b):
    if r > 180 and g > 160: return "yellow"
    if b > g and b > 1.4 * r: return "blue"
    if g > r and g > b: return "green"
    if r > g > b: return "orange"
    return "violet" if b > g and r > g else "?"
seen = [(r[0], name(*r[1:4])) for r in rows]
cuts = [b[0] for a, b in zip(seen, seen[1:]) if a[1] != b[1]]
beats = [first + k * beat - start for k in range(200)]; beats = [b for b in beats if b > 0.1]; n, want = 0, []
for _, b in takes[:-1]: n += b; want.append(beats[n - 1])
ok(f"{len(cuts)} cuts, on the beat within {max((abs(a-b) for a, b in zip(cuts, want)), default=9)*1000:.0f} ms", len(cuts) == len(want) and all(abs(a - b) < 0.036 for a, b in zip(cuts, want)))
order = [seen[0][1]] + [b[1] for a, b in zip(seen, seen[1:]) if a[1] != b[1]]
ok("the cameras in the order that was asked for: " + " ".join(order), order == [ground[c] for c, _ in takes])
# A flash begins where white appears in a camera that heard the song.
flash = [b[0] for a, b, s in zip(rows, rows[1:], seen[1:]) if s[1] in ("blue", "green", "orange") and b[4] > 0.01 and a[4] <= 0.01]
late = [min((f - b for b in [0] + beats), key=abs) for f in flash]
ok(f"{len(flash)} flashes, off the beat by at most {max(map(abs, late), default=9)*1000:.0f} ms", len(flash) >= 10 and max(map(abs, late)) < 0.05)
marks = {c: [r[6] for r, s in zip(rows, seen) if s[1] == ground[c] and r[6] >= 0] for c in (1, 3)}
ok("upright: the red mark is at the top", all(m and max(m) < 0.3 for m in marks.values()))
os.environ["EDITLIKEME_STYLE"] = p("style.json"); learned = sh(tool, "study", p("t.reel.mp4")); os.remove(p("style.json")); os.environ["EDITLIKEME_STYLE"] = "/nonexistent/style.json"
ok("its own style is read from it: " + next((l[4:] for l in learned.split("\n") if "beat" in l), learned), "lie on the beat" in learned)
check = sh(tool, "check", p("t.edit.json"), p("t.reel.mp4"), good=False)
ok("check: " + " / ".join(l[:60] for l in check.split("\n") if l), "WRONG" not in check)
# The same HDR camera alone goes another way through the tool. The colours must not tell which.
mixed = [r[1:4] for r, s in zip(rows, seen) if s[1] == "orange"][10]
e["takes"] = [{"clip": 3, "from": 0, "to": 1, "volume": 0}]; json.dump(e, open(p("t.edit.json"), "w")); os.remove(p("t.reel.mp4")); sh(tool, "render", p("t.edit.json"), "--out", p("t.reel.mp4"))
alone = list(map(float, sh(os.path.join(work, "seen"), p("t.reel.mp4")).split("\n")[10].split()))[1:4]
ok(f"HDR looks the same alone {alone} and among others {mixed}", max(abs(a - b) for a, b in zip(alone, mixed)) <= 16)
e["takes"] = [{"clip": 2, "seconds": 30}]; json.dump(e, open(p("t.edit.json"), "w"))
ok("a camera that did not film this part is named", "does not show" in sh(tool, "render", p("t.edit.json"), "--draft", good=False))
# A vlog: somebody talks, then only music. The voice must be understood, and a song that was not heard in the room must not be matched.
for f in ("v.edit.json", "v.reel.mp4"):
    if os.path.exists(p(f)): os.remove(p(f))
told = sh(tool, "gather", os.path.join(work, "vertical.mov"), p("4-silent.mov"), "--music", p("song.m4a"), "--out", p("v.edit.json"))
e = json.load(open(p("v.edit.json"))); ok("a voice is not taken for the song", all("offset" not in c for c in e["clips"]))
talk = next(i + 1 for i, c in enumerate(e["clips"]) if c["file"].endswith("vertical.mov")); other = 3 - talk
e["takes"] = [dict(clip=other, **{"from": 0}, beats=3), dict(clip=talk, talk=True), dict(clip=other, **{"from": 1}, beats=4)]
json.dump(e, open(p("v.edit.json"), "w")); sh(tool, "render", p("v.edit.json"), "--out", p("v.reel.mp4"))
check = sh(tool, "check", p("v.edit.json"), p("v.reel.mp4"), good=False)
ok("a voice between music: " + " / ".join(l[6:70] for l in check.split("\n") if "heard" in l or "WRONG" in l), "WRONG" not in check and "heard again" in check)
bare = p("v.no-music.mp4"); os.path.exists(bare) and os.remove(bare)
sh(tool, "render", p("v.edit.json"), "--draft", "--no-music", "--out", bare); check = sh(tool, "check", p("v.edit.json"), bare, good=False)
ok("the same without the song, for the app: " + check.split("\n")[0][6:], "WRONG" not in check and "name   " not in check)
sys.exit(bool(bad))
