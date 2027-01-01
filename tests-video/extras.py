"""Every kind of shot, graphic, transition, zoom, music and small sound in one video, without the network: extras.py vertical|wide [keep]"""
import json, math, os, shutil, struct, subprocess, sys, tempfile, wave, zlib
here = os.path.dirname(os.path.abspath(__file__)); work = os.path.join(here, "..", ".build", "tv"); shape = sys.argv[1]
tool = os.path.join(here, "..", ".build", "release", "talk2reel"); box = tempfile.mkdtemp(); p = lambda n: os.path.join(box, n)
os.environ["TALK2REEL_STYLE"] = p("none/style.json"); bad = []
def say(ok, text): print(("ok    " if ok else "WRONG ") + text); ok or bad.append(text)
def sh(*a):
    r = subprocess.run([tool, *a], capture_output=True, text=True); return r.returncode, r.stdout + r.stderr
def png(name, colour, w=900, h=600):
    row = b"\0" + bytes(colour) * w; c = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    open(p(name), "wb").write(b"\x89PNG\r\n\x1a\n" + c(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + c(b"IDAT", zlib.compress(row * h)) + c(b"IEND", b""))
def colour(t):   # the middle of the picture at t, read from a page with one small picture
    out = p(f"at{t:.3f}.jpg"); c, o = sh("look", p("me.draft.mp4"), "--from", str(t), "--to", str(t + .001), "--out", out)
    if c: sys.exit(o)
    bmp = out[:-3] + "bmp"; subprocess.run(["sips", "-s", "format", "bmp", out, "--out", bmp], capture_output=True)
    b = open(bmp, "rb").read(); at, w, h, bits = struct.unpack("<I", b[10:14])[0], *struct.unpack("<ii", b[18:26]), struct.unpack("<H", b[28:30])[0]
    n = bits // 8; row = (w * n + 3) // 4 * 4; columns = 4 if shape == "wide" else 8; cw = w // columns; ch = abs(h) // (32 // columns)
    x, y = cw // 2, (ch - 26) // 2 + 2; y = y if h > 0 else abs(h) - 1 - y; q = at + y * row + x * n; return tuple(b[q:q + 3][::-1])
shutil.copy(os.path.join(work, "landscape.mov"), p("me.mov")); png("red.png", (220, 30, 30)); png("green.png", (30, 180, 60), 600, 900)
open(p("blue.svg"), "w").write('<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300"><rect width="400" height="300" fill="#2040d0"/></svg>')
open(p("own.html"), "w").write("<body style='margin:0;background:#00a0a0'><script>function draw(t, d) { if (!(t >= 0 && d > 0)) throw Error('time') }</script>")
with wave.open(p("tune.wav"), "wb") as f:
    f.setnchannels(1); f.setsampwidth(2); f.setframerate(44100); f.writeframes(b"".join(struct.pack("<h", int(9000 * math.sin(i * .03) * (.6 + .4 * math.sin(i * .0002)))) for i in range(44100 * 4)))
c, o = sh("transcribe", p("me.mov")); say(c == 0, "transcribed"); name = p("me.edit.json"); e = json.load(open(name))
words = [i for i in e["items"] if i["kind"] == "word"]; e["cuts"] = [{"from": i["id"], "to": i["id"], "why": "um"} for i in e["items"] if i["kind"] == "sound"]
after = [b["id"] for a, b in zip(words, words[1:]) if b["start"] - a["end"] > .45]   # the word after each long silence
if shape == "wide": e["settings"].update(width=1920, height=1080)
ids = [w["id"] for w in words]; kinds = ["whip", "zoom", "blur", "flash", "dip", "fade", "push", "wipe", "circle"]
half = kinds[::2] if shape == "wide" else kinds[1::2]; e["transitions"] = [{"before": b, "kind": k, "sound": s} for b, k, s in zip(after, half, ["whoosh", "pop", "tick", "", ""])]
data = {"title": dict(text="Seramik dersi", mark="dersi"), "number": dict(value="3,5", after=" kg", label="çamur"), "list": dict(title="Adımlar", items="Yoğur\nŞekil ver\nPişir"),
        "compare": dict(left="Çark", right="El", winner="right"), "quote": dict(text="Çamur sabır ister", who="Usta"), "bars": dict(title="Gün", items="Kurutma: 7\nPişirme: 2", mark="1")}
places = ["card", "over", "split"]; files = ["red.png", *data, "green.png", "blue.svg", "own.html"]; n = len(ids) // len(files); e["shots"] = []
for k, f in enumerate(files):
    place = "full" if f in ("red.png", "own.html") else places[k % 3]
    e["shots"].append({"from": ids[k * n], "to": ids[k * n + n - 2], "file": f, "place": place, "enter": ["cut", "fade", "pop", "slide"][k % 4] if f not in ("red.png", "own.html") else "cut", "data": data.get(f, {})})
e["zooms"] = [{"from": ids[-3], "to": ids[-1]}]; e["music"] = [{"file": "tune.wav"}]; e["settings"]["captions"] = False; json.dump(e, open(name, "w"))
c, o = sh("render", name, "--draft"); say(c == 0, "rendered " + o.strip().replace(box, "")); say("left out" not in o, f"all {len(e['transitions'])} transitions sit on a cut: {' '.join(half[:len(e['transitions'])])}")
say(not os.path.exists(p("me.proposal.json")), "a draft is not what the person corrects")
spans = [tuple(map(float, l.split())) for l in sh("spans", name)[1].split("\n") if l]
def out(item):
    t, at = (item["start"] + item["end"]) / 2, 0
    for a, b in spans:
        if a <= t <= b: return at + t - a
        at += b - a
by = {w["id"]: w for w in words}; near = lambda a, b: all(abs(x - y) < 30 for x, y in zip(a, b))
say(near(colour(out(by[e["shots"][0]["from"]])), (220, 30, 30)), "the picture is seen while its words are said"); own = e["shots"][-1]
say(near(colour(out(by[own["from"]]) + .1), (0, 160, 160)), "a page of one's own is drawn"); say(not near(colour(max(.02, out(by[ids[0]]) - .6)), (220, 30, 30)) or spans[0][0] > by[ids[0]]["start"] - .3, "and not before")
c, o = sh("check", name, p("me.draft.mp4")); print(o.strip()); say("WRONG loudness" not in o and "WRONG highest" not in o and "WRONG length" not in o, "length, loudness and peaks hold with music")
e["shots"] = [{"from": ids[0], "file": "gone.png"}]; json.dump(e, open(name, "w")); c, o = sh("render", name, "--draft"); say(c == 1 and "gone.png" in o, "a missing picture is named")
open(p("bad.html"), "w").write("<script>function draw() { nothing.here() }</script>"); e["shots"][0]["file"] = "bad.html"; json.dump(e, open(name, "w")); c, o = sh("render", name, "--draft"); say(c == 1 and "nothing" in o, "a broken page says what broke")
if "keep" in sys.argv: sh("look", p("me.draft.mp4")); print(box)
else: shutil.rmtree(box)
sys.exit(bool(bad))
