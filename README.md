<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/hero-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/hero-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/hero-dark.svg">
    <img src="art/hero-light.svg" width="860" alt="talk2reel. A recording of you talking in, a captioned vertical video out, cut on your Mac. A Claude skill that uses nothing but Apple&#x27;s own frameworks. Bars of speech lose their pauses beside a phone that shows a talking person with a caption.">
</picture>

# talk2reel

[Türkçe](README.tr.md)

For people who film themselves talking and dislike editing. You give Claude the recording. It reads what you said, takes out the silences, the "um"s and the sentences you started twice, and gives you back a vertical video that follows your face, with captions that light up word by word.

The other video skills I looked at ask for ffmpeg, Whisper, Python, Node or a paid key. This one is about 1,100 lines of Swift on the frameworks that are already in macOS. The video never leaves your Mac.

**Experimental.** Measured on test videos and three conference talks. No iPhone recording has been tried yet.

<img src="docs/talk.webp" width="860" alt="Left: a wide shot of a man speaking at a lectern. Right: two vertical frames made from it, his face in the middle, with Turkish captions, the word being said in yellow">

Left, the recording. Right, two moments of the result. The talk went from 198 to 165 seconds with 33 cuts.

## Run it

| You need | |
|---|---|
| macOS 26 or later | the speech recogniser it uses arrived with that version. Tested on macOS 27.2, M3, 8 GB |
| A Mac with an Apple chip | for the ready download. An Intel Mac has to build it and has not been tried |
| Claude Code | only for the skill. The commands work without it |

```bash
mkdir -p ~/.claude/skills
curl -L https://github.com/cigdem-gokdas/talk2reel/releases/latest/download/talk2reel-skill.tar.gz | tar -xz -C ~/.claude/skills
```

That is the finished skill from [Releases](https://github.com/cigdem-gokdas/talk2reel/releases/latest), under 1 MB. To build it yourself, install Apple's command line tools (`xcode-select --install`, free, a few GB) and clone the repository into the same folder instead.

Then open Claude Code where your recording is and say:

> Edit me.mov into a reel. I speak Turkish.

A clone builds the tool on its first run, about 20 seconds. The first time you use a language, macOS may fetch its speech model from Apple.

Without Claude:

```bash
cd ~/.claude/skills/talk2reel
bin/talk2reel transcribe ~/Movies/me.mov --language tr-TR    # writes me.edit.json, prints the transcript
bin/talk2reel render ~/Movies/me.edit.json                   # writes me.reel.mp4
bin/talk2reel check ~/Movies/me.edit.json ~/Movies/me.reel.mp4
```

What you see, from a test video with a computer voice:

```
   6.9  [9](sound 0.7s) | 0.5s |
   8.1  [10]çamuru [11]yorulmak [12]düşündüğümden [13]çok [14]daha [15]zordu | 2.1s |

ok    length 20.50 s, planned 20.50 s
ok    0 words cut in half by the plan
ok    loudness -14.0 LUFS, asked -14.0
ok    highest peak -2.5 dBFS
ok    0 captions too long for the picture
ok    heard again: 0.0% of the words differ. Beside cuts 0 of 10, elsewhere 0 of 25
```

## Say what stays

Everything Claude decides is in one file, `me.edit.json`. You can change it by hand and render again. Your recording is only read: a result that would land on it, or on any file under a name you chose, is refused.

| Field | |
|---|---|
| `cuts` | `{"from": 9, "to": 9, "why": "um"}`: items by number, both ends included |
| `fixes` | `{"11": "yoğurmak"}`: a caption the recogniser misheard |

| Setting | Default | |
|---|---|---|
| `width`, `height`, `fps` | 1080, 1920, 30 | 1080 × 1080 is a square |
| `maxPause` | 0.35 | longer silences shrink to this many seconds |
| `zoom` | 1.06 | size change at each cut, 1 turns it off |
| `loudness` | -14 | LUFS |
| `captions` | true | |
| `captionWords`, `captionSize`, `captionY` | 4, 82, 0.70 | words at once, size, height on the screen |
| `captionColor`, `captionActive` | #FFFFFF, #FFE08A | the line, the word being said |

`bin/talk2reel languages` lists the 54 languages and regions macOS can write down. Turkish is the one that was measured.

## Your style

Correct the first result as you like: put a sentence back, make the captions shorter, spell a name right. When the video is right, say so, or run:

```bash
bin/talk2reel learn ~/Movies/me.edit.json
```

It compares the first render with yours and writes the difference to `~/.talk2reel/style.json`, on your Mac. A thing you did in two videos is a habit, and the next video starts with it: caption look, length of pauses, spellings of names. Cuts you keep putting back are named, so Claude stops proposing them. `bin/talk2reel style` shows all of it, and deleting the file forgets it.

It counts, it does not guess: there is no trained model behind it, and with fewer than two corrected videos it knows nothing.

From a long recording Claude first offers two or three moments that stand on their own, with their times, and you choose.

## How it works

<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/flow-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/flow-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/flow-dark.svg">
    <img src="art/flow-light.svg" width="860" alt="From recording to video: Apple Speech hears the words, Claude or you choose the cuts in one JSON file, the cuts fall on whole frames, Vision finds the face and Core Image draws the captions, a 9:16 video comes out, and check listens to it again">
</picture>

| Part | Technology | What it does here |
|---|---|---|
| Hearing | Speech (`DictationTranscriber`) | words with their times. A long sound it could not name is played to it once more, alone |
| Silence and "um" | own code | the recogniser drops "um" from its text, so the sound level finds it |
| Cuts | own code | on whole frames for the picture, on the matching sample for the sound, never inside a kept word |
| Face | Vision | the crop stands still while you do, and pans when you walk |
| Picture | AVFoundation, Core Image, Core Text | crop, captions, HDR to normal colours, H.264 |
| Loudness | own code | ITU-R BS.1770 meter and a limiter |
| Choosing | Claude, by [SKILL.md](SKILL.md) | which repeats and false starts go |

`Sources/EditCore` is the arithmetic without any video and has the unit tests. `Sources/talk2reel` is everything that touches a file.

## Measured

30 December 2026, MacBook with M3 and 8 GB.

| Question | Result |
|---|---|
| Does picture stay with sound? | 1 ms apart at most, in 5 test videos: landscape, vertical, rotated, HDR, changing frame rate |
| Are sentences clipped? | 0 of 20 in those videos, against the times they were made with |
| How often is a Turkish word wrong? | 10.9% of 2,166 words read by people ([FLEURS](https://huggingface.co/datasets/google/fleurs), 124 clips, 25 minutes). By letter 3.3% |
| Do cuts harm real speech? | In 10 minutes of three talks, a second listening missed 8.9% of the words beside cuts and 5.5% of the others. So a little: listen to the cuts |
| How long does it take? | A 3-minute talk: 12 s to transcribe, 38 s to render |

```bash
swift test                                                   # 17 tests
mkdir -p .build/tv && swiftc -O -swift-version 5 tests-video/make.swift -o .build/tv/make && swiftc -O tests-video/marks.swift -o .build/tv/marks
.build/tv/make hdr .build/tv/hdr.mov && python3 tests-video/run.py hdr
```

## Limits

- One in ten Turkish words needs a look, mostly names and endings. Claude corrects what the context makes certain.
- One speaker, one recording. No music, no pictures over the video.
- The sound is held in memory: keep recordings under 30 minutes.
- **What leaves your Mac:** with Claude, the text of what you said goes to Claude, because Claude chooses the cuts. Picture and sound do not. Without Claude, nothing.

Built by Çiğdem Gökdaş with Claude Code. Something broke? [Open an issue](https://github.com/cigdem-gokdas/talk2reel/issues) with the output of `check`.

**Want to help?** [CONTRIBUTING.md](CONTRIBUTING.md) lists what nobody has tried yet, and what is missing.

[Apache 2.0](LICENSE). The pictured talk is [Wikidata Istanbul 2022, Hakan Özdemir](https://commons.wikimedia.org/wiki/File:Wikidata_Istanbul_2022_-_A%C3%A7%C4%B1l%C4%B1%C5%9F_B%C3%B6l%C3%BCm%C3%BC,_Hakan_%C3%96zdemir_(1._G%C3%BCn,_T%C3%BCrk%C3%A7e).webm) by the Wikimedians of Turkic Languages User Group, CC BY 3.0, cropped and captioned here.
