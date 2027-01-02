"""The short way through an edit: numbered sentences, changes in lines, plain text, notes, every picture, and the style for the person's account. Works on a copy."""
import json, os, re, shutil, subprocess, sys, tempfile
here = os.path.dirname(os.path.abspath(__file__)); tool = os.path.join(here, "..", ".build", "release", "editlikeme"); box = tempfile.mkdtemp(); p = lambda n: os.path.join(box, n)
os.environ["EDITLIKEME_STYLE"] = p("home/style.json"); bad = []
def ok(what, good): print(("ok     " if good else "WRONG  ") + what); good or bad.append(what)
def sh(*a, text=None):
    r = subprocess.run([tool, *a], capture_output=True, text=True, input=text); return r.returncode, r.stdout + r.stderr
shutil.copy(os.path.join(here, "..", ".build", "tv", "vertical.mov"), p("me.mov")); e = p("me.edit.json")
c, told = sh("transcribe", p("me.mov")); ok("transcribed", c == 0)
items = json.load(open(e))["items"]; words = [i for i in items if i["kind"] == "word"]
# A very long talk must come in parts, and the parts together must hold every word.
long = json.load(open(e)); long["items"] = [dict(i, id=i["id"] + k * len(items), start=i["start"] + k * 30, end=i["end"] + k * 30) for k in range(80) for i in items]; long["duration"] = 2400
json.dump(long, open(p("long.edit.json"), "w")); seen, start, parts = [], "0", 0
while start:
    c, o = sh("show", p("long.edit.json"), "--from", start); parts += 1
    seen += re.findall(r"^(\d+)(?:-(\d+))?  \d+s  ", o, re.M); more = re.search(r"NOT ALL.*--from ([\d.]+)", o); start = more and more[1]
    if len(o) > 24000 or parts > 50: break
numbers = {n for a, b in seen for n in range(int(a), int(b or a) + 1)}
ok(f"{len(long['items'])} items in {parts} parts, none missing", numbers == {i["id"] for i in long["items"]} and parts > 1)
ok(f"the edit has {os.path.getsize(p('long.edit.json')):,} characters, its sentences {sum(len(w) for _, w in [sh('text', p('long.edit.json'))]):,}", True)
a, b = words[3]["id"], words[5]["id"]; was = open(e).read()
c, o = sh("change", e, "-", text=f"cut {a}-{b} repeated\nset captions=false\nadd zooms {{\"from\": {words[8]['id']}, \"to\": {words[9]['id']}}}\n"); new = json.load(open(e))
ok("three changes in one call", c == 0 and new["cuts"] == [{"from": a, "to": b, "why": "repeated"}] and new["settings"]["captions"] is False and len(new["zooms"]) == 1 and new["source"] == "me.mov")
c, o = sh("text", e); ok("the text without the cut, without numbers", o.split() == [w["text"] for w in words if not a <= w["id"] <= b])
now = open(e).read(); c, o = sh("change", e, "-", text="cut 1 um\ncut 9999"); ok("one wrong line, and nothing is changed: " + o.strip().split("\n")[-1], c != 0 and open(e).read() == now)
sh("note", e, "the dog stays"); c, o = sh("change", e); ok("a later chat finds notes and decisions", "the dog stays" in o and f"cut {a}-{b} repeated" in o)
c, o = sh("transcribe", p("me.mov")); ok("a second start points to them", c != 0 and "change" in o)
c, o = sh("look", e); n = int(re.search(r"(\d+) pictures", o)[1]); pages = [l for l in o.split("\n") if l.endswith(".jpg")]
ok(f"{n} pictures on {len(pages)} pages for {long['items'][len(items) - 1]['end']:.0f} s, at most 2 s apart", n >= new["duration"] / 2 and all(os.path.exists(x) for x in pages))
# The style on a second Mac: it arrives, it follows, and what was changed there stays.
sh("say", "calm music"); os.makedirs(p("home/graphics")); open(p("home/graphics/bird.html"), "w").write("<!-- bird -->"); sh("account")
def sync(): return subprocess.run(["sh", p("home/account/my-editlikeme-mac-style/account.sh")], env=dict(os.environ, EDITLIKEME_HOME=p("other")), capture_output=True, text=True).stdout
same = lambda: open(p("home/style.json")).read() == open(p("other/style.json")).read()
sync(); first = same() and os.path.exists(p("other/graphics/bird.html")); sh("say", "small captions"); sh("account"); sync(); ok("the style arrives on another Mac and follows", first and same())
open(p("other/style.json"), "a").write("\n"); mine = open(p("other/style.json")).read(); sh("say", "no zoom"); sh("account"); o = sync(); ok("what was changed there is not overwritten", "Nothing was overwritten" in o and open(p("other/style.json")).read() == mine)
shutil.rmtree(box); sys.exit(bool(bad))
