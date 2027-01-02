"""Word error rate on people reading known sentences: fleurs.py <folder with test.tsv and test/*.wav>"""
import csv, difflib, glob, json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
editlikeme = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".build", "release", "editlikeme"); d = sys.argv[1]
said = {r[1]: r[2] for r in csv.reader(open(f"{d}/test.tsv", encoding="utf8"), delimiter="\t", quoting=csv.QUOTE_NONE)}
low = lambda s: re.findall(r"\w+", s.replace("’", "").replace("'", "").replace("İ", "i").replace("I", "ı").lower())
def one(f):
    out = f + ".json"
    if os.path.exists(out): os.remove(out)
    r = subprocess.run([editlikeme, "transcribe", f, "--out", out], capture_output=True, text=True)
    if r.returncode: return f, None, r.stderr.strip()
    e = json.load(open(out)); return f, [i["text"] for i in e["items"] if i["kind"] == "word"], e["duration"]
def dist(a, b):
    p = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        q = [i]
        for j, y in enumerate(b, 1): q.append(min(p[j] + 1, q[-1] + 1, p[j - 1] + (x != y)))
        p = q
    return p[-1]
wrong = total = joined = spaced = 0; secs = 0.0
with ThreadPoolExecutor(3) as pool:
    for f, words, info in pool.map(one, sorted(glob.glob(f"{d}/test/*.wav"))):
        ref = low(said[os.path.basename(f)])
        if words is None: print("failed", os.path.basename(f), info); wrong += len(ref); total += len(ref); continue
        hyp = low(" ".join(words)); n = dist(ref, hyp); wrong += n; total += len(ref); secs += info
        # The same letters with other spaces ("bir çok", "birçok") are a spelling choice.
        for op, a, b, c, e in difflib.SequenceMatcher(None, ref, hyp, False).get_opcodes():
            if op == "replace" and "".join(ref[a:b]) == "".join(hyp[c:e]): spaced += dist(ref[a:b], hyp[c:e])
        joined += dist("".join(ref), "".join(hyp))
        if "-v" in sys.argv and n:
            for op, a, b, c, e in difflib.SequenceMatcher(None, ref, hyp, False).get_opcodes():
                if op != "equal": print(f"{' '.join(ref[a:b])} -> {' '.join(hyp[c:e])}", end=" | ")
print(f"\n{secs/60:.1f} minutes, {total} words, word error rate {100*wrong/total:.1f}% ({100*(wrong-spaced)/total:.1f}% without spacing differences), letter error rate {100*joined/sum(len(''.join(low(said[os.path.basename(f)]))) for f in glob.glob(f'{d}/test/*.wav')):.1f}%")
