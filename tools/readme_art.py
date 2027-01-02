# ruff: noqa
"""Draws the README pictures, English in art/ and Turkish in art/tr: READMATH=... python3 tools/readme_art.py"""
import os
from pathlib import Path
os.chdir(Path(__file__).resolve().parent.parent)
import sys; from pathlib import Path
sys.path.insert(0, str(Path.home() / ".readmath"))      # the drawing style stays on the author's computer, see github.com/cigdem-gokdas/readmath
from readme_style import *
from readmath.maths import Scene, box, circle, ellipse


def reel(t=1):
    """A long wave of speech loses its pauses and ends as a talking head on a phone, with a caption."""
    s = Scene((-1, -1.02, 1, .98), gap=.03)
    s.put(box(.92, 1.72, .32, 0, .13), 9, .3); s.put(box(.78, 1.5, .32, 0, .07), 10, .1, gap=.02)
    s.put(ellipse(.27, .3, .32, .16), 7, .2); s.put(box(.66, .5, .32, -.5, .2), 2, .25); s.put(box(.13, .2, .32, -.2, .05), 4, .1, gap=.01)
    s.put(ellipse(.19, .23, .32, .1), 4, .25, gap=.015)
    for x in (.25, .39): s.put(circle(.024, x, .12), 7, shade=.2, gap=0)
    s.put(ellipse(.055, .015 + .035 * abs(math.sin(t * 9)), .32, -.02), 0, shade=.7, gap=0)
    if t > .4: s.put(box(.3, .1, .15, -.52, .04), 1, shade=.8, gap=.02)
    if t > .6: s.put(box(.24, .1, .47, -.52, .04), 6, shade=1, gap=.02)
    if t > .8: s.put(box(.42, .1, .32, -.66, .04), 6, shade=1, gap=.02)
    high = [.18, .34, .5, .3, 0, 0, 0, .22, .46, .56, .28, 0, 0, .3, .4, .2]
    y = .78
    for i, h in enumerate(high):
        if h: s.put(box(h, .07, -.62, y, .03), [0, 3, 1][i > 6 and 1 + (i > 12)], .15, gap=.01); y -= .115
        else: y -= .115 * max(0, 1 - t * 1.6)
    return s


T = {"en": dict(line="Hand over your clips. Get back a video, edited the way you like it.", note="a Claude skill, nothing but Apple's own frameworks",
                alt="editlikeme-mac. Hand over your clips, get back a video, edited the way you like it. A Claude skill that uses nothing but Apple's own frameworks. Bars of speech lose their pauses beside a phone that shows a talking person with a caption.",
                flow=(("Recording", "any direction"), ("Hear, see", "words, beats, faces"), ("Choose", "Claude, in your style"), ("Cut", "on whole frames"), ("Draw", "pictures, graphics"), ("Video", "with music, or not"), ("Your words", "style.json")),
                flow_alt="From recording to video: words, beats and faces are found, Claude chooses cuts and additions in your style, the cuts fall on whole frames, pictures, graphics and captions are drawn, the video comes out, and what you say about it is kept in style.json for the next one"),
     "tr": dict(line="Kliplerini ver, sevdiğin gibi kurgulanmış videonu al.", note="bir Claude skill'i, yalnız Apple'ın kendi çatılarıyla",
                alt="editlikeme-mac. Kliplerini ver, sevdiğin gibi kurgulanmış videonu al. Kurgu Mac'inde, yalnız Apple'ın kendi çatılarıyla yapılır. Ses çubuklarının arasındaki boşluklar kapanıyor, yanda bir telefonda altyazıyla konuşan biri var.",
                flow=(("Kayıt", "her yönde"), ("Dinle, bak", "söz, vuruş, yüz"), ("Seç", "Claude, senin tarzınla"), ("Kes", "tam karede"), ("Çiz", "görsel, grafik"), ("Video", "müzikli ya da sade"), ("Senin sözün", "style.json")),
                flow_alt="Kayıttan videoya: sözler, vuruşlar ve yüzler bulunur, Claude kesimleri ve eklenecekleri senin tarzınla seçer, kesimler tam kareye denk gelir, görseller, grafikler ve altyazı çizilir, video çıkar, onun hakkında söylediklerin sonraki video için style.json dosyasında kalır")}
for lang, w in T.items():
    out = "art" if lang == "en" else "art/tr"
    save(hero("editlikeme", w["line"], reel, w["note"], frames=6), "hero", (860, 300), (440, 500), w["alt"], out)
    at = (("phone", 0, 0), ("ear", 1, 0), ("spark", 2, 0), ("scissors", 3, 0), ("face", 4, 0), ("photo", 5, 0), ("gauge", 5, 1)); n = {k: (i, *x, c, r) for k, (i, c, r), x in zip("abcdefg", at, w["flow"])}
    save(architecture(n, [*zip("abcde", "bcdef"), ("f", "g")]), "flow", (860, 330), (440, 800), w["flow_alt"], out)

# Puts the drawings in the pages.
import re
for page, out in (("README.md", "art"), ("README.tr.md", "art/tr")):
    text = Path(page).read_text()
    for name, word in (("hero", "HERO"), ("flow", "FLOW")):
        tag = TAGS[out, name]
        text = re.sub(rf"^{word}_(EN|TR)$", lambda _: tag, text, flags=re.M)
        text = re.sub(rf"<picture>(?:(?!</picture>).)*{out}/{name}-light\.svg(?:(?!</picture>).)*</picture>", lambda _: tag, text, flags=re.S)
    Path(page).write_text(text)
