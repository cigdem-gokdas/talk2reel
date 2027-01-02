<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/hero-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/hero-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/hero-dark.svg">
    <img src="art/hero-light.svg" width="860" alt="talk2reel. Hand over your clips, get back a video, edited the way you like it. A Claude skill that uses nothing but Apple&#x27;s own frameworks. Bars of speech lose their pauses beside a phone that shows a talking person with a caption.">
</picture>

# talk2reel

[Türkçe](README.tr.md)

For people who film and dislike editing. You give Claude one recording or a folder of clips and photos and, if you like, a sentence about what you want: a talk, a vlog, a dance, a trip, a recipe, a match, a lesson.

- **Talking:** takes out the silences, the "um"s and the sentences you started twice. It looks at a silent moment before it cuts it, so the cup you held up stays.
- **Many clips:** looks through all of them, picks the moments and puts them in an order, cut to the beat of your song if you like. Several recordings of one dance find their place in the song by themselves.
- **What suits you, or nothing:** captions, transitions, slow motion, pictures of what you mention, graphics drawn in code, free music.
- **Upright or wide:** Reels, Shorts and TikTok, YouTube, or both from one recording.

It remembers what you liked, so the next video needs fewer words.

There are no setup questions. It learns from what you say, from a video you edited before, and from what you change.

The other video skills I looked at ask for ffmpeg, Whisper, Python, Node or a paid key. This one is about 3,900 lines of Swift on the frameworks that are already in macOS. The video never leaves your Mac.

**Experimental.** Measured on test videos and three conference talks. Dance and several cameras were only tried with recordings made for the test, and no iPhone recording has been tried yet.

<img src="docs/talk.webp" width="860" alt="Left: a wide shot of a man speaking at a lectern. Right: four vertical frames made from it. His name as a caption, the Bosphorus above him while he names Üsküdar, his job in large words beside a blue line, and a closer view of his face">

Left, the recording. Right, four moments of one result: captions, a photo found on the web while he names the place, his job in a graphic that Claude wrote for this sentence, and a zoom. The blue is the blue of the emblem beside him. 50 seconds became 22.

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

That is the finished skill from [Releases](https://github.com/cigdem-gokdas/talk2reel/releases/latest), under 1 MB. To build it yourself, install Apple's command line tools (`xcode-select --install`, free, a few GB) and clone the repository into the same folder instead. Several clips, photos, cutting to music and the commands `change`, `text`, `note` and `account` came after v0.2.0: until the next release they are only in the clone.

Or as a plugin. In Claude Code:

```
/plugin install talk2reel --marketplace cigdem-gokdas/talk2reel
```

The plugin brings the code, not the finished tool, so it needs the same command line tools and builds itself the first time. Take one of the two ways, not both.

Then open Claude Code where your recording is and say:

> Edit me.mov into a reel. I speak Turkish. No captions, quick transitions, calm music.

Or for YouTube, and the reels that are in it:

> Edit talk.mov for YouTube, with chapters. Then find me two reels in it.

A whole folder:

> Make a vlog of the clips in Kaş, upright, cut to song.m4a. Keep the part where I fall off the boat.

Have a video you already like? Say so first, it is measured and looked at:

> This is how I edit: old.mp4. Do me.mov like that.

A clone builds the tool on its first run, about 20 seconds. The first time you use a language, macOS may fetch its speech model from Apple.

Without Claude:

```bash
cd ~/.claude/skills/talk2reel
bin/talk2reel transcribe ~/Movies/me.mov --language tr-TR    # writes me.edit.json, prints the transcript
bin/talk2reel render ~/Movies/me.edit.json                   # writes me.reel.mp4
bin/talk2reel check ~/Movies/me.edit.json ~/Movies/me.reel.mp4
```

A wide result is called `me.youtube.mp4`. What you see, from a test video with a computer voice:

```
9  6s  x (silence 1.2s)
10-16  7s  [x 10-16: sound çamuru yorulmak düşündüğümden çok daha zordu]
18-23  13s  Çamur yorulmak sandığım dan daha zordu

ok    length 20.50 s, planned 20.50 s
ok    0 words cut in half by the plan
ok    loudness -14.0 LUFS, asked -14.0
ok    highest peak -2.5 dBFS
ok    0 captions too long for the picture
ok    heard again: 0.0% of the words differ. Beside cuts 0 of 10, elsewhere 0 of 25
```

## Upright, wide, or both

<img src="docs/both.webp" width="860" alt="The same moment twice. Left, wide for YouTube: the speaker, his job in large words on the empty wall beside him, one caption line at the bottom. Right, upright for a reel: the picture is cut to him, the same words stand over his jacket, the caption has two lines">

One edit, two shapes: the reel was taken out of the wide video with `version`. Words and graphic found their new places by themselves.

| You want | |
|---|---|
| a reel, 9:16 | `transcribe me.mov --shape vertical`. The picture follows your face |
| a YouTube video, 16:9 | `transcribe me.mov --shape wide`. One quiet caption line near the bottom, or none; cards stand beside you; `chapters` are printed with their times for the description |
| reels out of a long video | `version me.edit.json --from 412 --to 530`. Words 412 to 530 become `me.1.edit.json`, upright, with your cuts and corrections |
| the whole thing in the other shape | `version me.edit.json --shape vertical` |

Without `--shape` it takes the shape you always use. If it does not know you yet, a recording that is not upright and longer than 3 minutes stays wide, everything else becomes a reel. Your style is kept for each shape: no captions on YouTube does not mean no captions in your reels.

## Many clips, music, no words

```bash
bin/talk2reel gather ~/Movies/dance --music ~/Movies/song.m4a --no-words    # writes dance.edit.json
bin/talk2reel look ~/Movies/dance/dance.edit.json                           # pictures of every clip
```

`gather` tells second by second how much moves and how loud it is, writes down what is said, and listens to the song. From the test recordings:

```
[1] 1-wide.mov  1920x1080  14.0 s  30 fps  shows 2.37 to 16.37 s of the song
    moves 11211201011011  sound 65556555545655
[2] 2-phone.mov  1080x1920  14.0 s  60 fps  shows 5.81 to 19.81 s of the song
[4] 4-silent.mov  1280x720  5.0 s  60 fps
    moves 22122  no sound
[5] 5-photo.png  900x1200  photo

MUSIC 112.0 beats a minute, one beat is 0.54 s
opens up at 22.03 s (4 dB louder). Put the best picture there
```

Then Claude looks at the pictures and writes `takes`, one after another:

| A take | |
|---|---|
| `{"clip": 2, "from": 14.2, "beats": 4}` | four beats long, so the cut lies on the beat. `seconds` or `to` work too |
| `{"clip": 1, "beats": 8}` | no `from`: shows exactly the steps that belong to the music being heard |
| `{"clip": 3, "talk": true}` | somebody speaks: silences leave, captions come, the music goes down |
| `"speed": 0.5` | slow motion; 2 is twice as fast |
| `"push": 1.08`, `"focus": [0.7, 0.4]` | slowly closer; the point that stays in the frame |
| `"volume": 0`, `"enter": "whip"` | its own sound off; a transition into it |

`render … --no-music` makes the same cuts without the song, to add it inside Instagram or TikTok. [FOOTAGE.md](FOOTAGE.md) is what Claude reads about dance, vlog, travel, food, product, sport, events, screen recordings and photos.

## Say what stays

Everything Claude decides is in one file, `me.edit.json`. Change it by hand or in short lines, and render again:

```bash
bin/talk2reel show me.edit.json                       # sentences with their numbers
bin/talk2reel change me.edit.json cut 12-15 repeated  # also uncut, keep, fix, set, add, replace, remove
bin/talk2reel text me.edit.json                       # only what stays, to read
bin/talk2reel note me.edit.json "the dog stays"       # kept in me.notes.md for a later chat
```

Claude works the same way, so it never has to read the file with the seconds of every word: for a talk of 3 minutes that is 46,000 characters, the numbered sentences are 4,200. It is shown every sentence, and a picture at least every two seconds; nothing is sorted out before it has looked.

Your recording is only read: a result that would land on it, or on any file under a name you chose, is refused.

| Field | |
|---|---|
| `cuts` | `{"from": 9, "to": 9, "why": "um"}`: items by number, both ends included |
| `fixes` | `{"11": "yoğurmak"}`: a caption the recogniser misheard |
| `keeps` | `{"from": 33, "to": 33, "why": "holds up the cup"}`: a silence that stays, because something is seen |
| `shots` | `{"from": 14, "to": 18, "file": "tower.jpg", "place": "split"}`: a picture, clip or graphic while those words are said. `full`, `split`, `card` or `over`; a card stands at the `top`, `middle` or `bottom` of the free room |
| `transitions` | `{"before": 35, "kind": "whip"}`: `whip`, `zoom`, `blur`, `flash`, `dip`, `fade`, `push`, `wipe`, `circle` |
| `zooms` | `{"from": 39, "to": 43, "scale": 1.25}`: closer while this is said |
| `music` | `{"file": "calm.mp3", "under": 18}`: 18 LU under the voice, louder where nobody talks |
| `chapters` | `{"before": 8, "title": "Why I began"}`: the list under a YouTube video |

Everything hangs on the words, so it moves along when you cut something. A `sound` on a shot or transition can be `whoosh`, `pop` or `tick`.

| Setting | Default | |
|---|---|---|
| `width`, `height`, `fps` | 1080, 1920, 30 | set by `--shape` |
| `maxPause` | 0.35 | longer silences shrink to this many seconds |
| `zoom` | 1.06 | size change at each cut, 1 turns it off |
| `loudness` | -14 | LUFS |
| `captions` | true | |
| `captionWords`, `captionSize`, `captionY` | 4, 82, 0.70; wide 8, 54, 0.89 | words at once, size, height on the screen |
| `captionColor`, `captionActive`, `captionBox` | #FFFFFF, from the recording, none | the line, the word being said, a plate behind it |
| `captionFont`, `captionUpper` | rounded, false | any font on your Mac, capitals |
| `look` | none | `warm`, `cool`, `vivid`, `soft`, `mono` |
| `paper`, `ink`, `accent` | from the recording | colours of the graphics |
| `plate`, `corner` | false, 1 | a plate behind the words of a card, and how round it is |

`bin/talk2reel languages` lists the 54 languages and regions macOS can write down. Turkish is the one that was measured.

## Pictures, graphics and music

```bash
bin/talk2reel find picture Galata Tower            # free to use, with a page of previews
bin/talk2reel find music calm piano
bin/talk2reel get 3 ~/Movies/me.edit.json          # into me.assets, with the name of its maker
bin/talk2reel graphics                             # title, number, list, compare, quote, bars
```

Searches go to Wikimedia Commons and Openverse and show only public domain, CC0 and CC BY. `render` prints whom your post has to name. Your own pictures and clips work the same way: put the file name into `shots`.

Graphics are code, no image generator: an .html page with one function, `draw(t, d)`, which Claude writes for your sentence and the tool draws frame by frame, without network. The six that come along are for a plain number or list.

So that it looks like you and not like a template, the colours come from something small and vivid in your own recording, words stand on the picture without a box, and a graphic you keep is saved as yours in `~/.talk2reel/graphics` and used again.

## Your style

| You | It learns |
|---|---|
| say it: "no captions, ever" | at once. `bin/talk2reel say "no captions, ever" captions=false`, with `--shape wide` only for YouTube |
| show a video you finished | at once: shape, pace, whether it is cut to the beat, captions and their place, silences, loudness. `bin/talk2reel study old.mp4` |
| correct a result | after the second time: caption look, pauses, spellings, which cuts you put back, and which transitions, graphics and sounds you keep, remove or ask for, how long your takes are, which pictures you took out. `bin/talk2reel learn ~/Movies/me.edit.json` |

What you said beats what you showed, and two later corrections beat both. The next video starts from all of it:

```
  transition whip: shown 2, kept 2, asked for 0 more, 3.5 a minute. they keep it: part of their style
  music: shown 0, kept 0, asked for 2 more, 3.5 a minute. they ask for it: use it without being told
  transition flash: shown 4, kept 0, asked for 0 more, 0.0 a minute. they take it out: stop using it
```

`bin/talk2reel style` shows everything, `forget` removes one thing or all. It stays in `~/.talk2reel/style.json` on your Mac. `bin/talk2reel skill` writes it as a Claude skill of your own, `my-video-style`, to read, move or share.

### The same style on all your Macs

Your style stays on one Mac unless you ask for more. To have it everywhere, say:

> Save my video style to my Claude account.

Claude packs `style.json` and your own graphics as a small private plugin and saves it to your Claude account after your yes. Claude Code then brings it to every Mac where you sign in with that account, and never overwrites what you changed there. It is not public and in no repository. Some sentences you cut or put back are part of it. When your style has grown, Claude asks whether to save it again. On a Mac that is not yours, delete `~/.talk2reel` when you leave.

It counts and keeps your sentences; there is no trained model behind it. From a long recording Claude first offers two or three moments that stand on their own, and you choose.

## How it works

<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/flow-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/flow-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/flow-dark.svg">
    <img src="art/flow-light.svg" width="860" alt="From recording to video: words, beats and faces are found, Claude chooses cuts and additions in your style, the cuts fall on whole frames, pictures, graphics and captions are drawn, the video comes out, and what you say about it is kept in style.json for the next one">
</picture>

| Part | Technology | What it does here |
|---|---|---|
| Hearing | Speech (`DictationTranscriber`) | words with their times. A long sound it could not name is played to it once more, alone |
| Silence and "um" | own code | the recogniser drops "um" from its text, so the sound level finds it |
| Cuts | own code | on whole frames for the picture, on the matching sample for the sound, never inside a kept word |
| Seeing | Vision, Accelerate | the crop follows a face, a body or what stands out, and stands still while you do. Silences in which the picture moves are marked |
| Beat | own code on Accelerate | tempo, beats and the loud part of a song, and where a recording lies in it |
| Picture | AVFoundation, Core Image, Core Text | crop, captions, HDR to normal colours, H.264 |
| Graphics | WebKit | each page is drawn frame by frame into a see-through film |
| Transitions, looks | Core Image | nine kinds, on real cuts only |
| Music | own code | measured against the voice, lowered while you talk, looped, faded |
| Other sounds | SoundAnalysis | names laughter or applause in the recording, notices music in an old video |
| Loudness | own code | ITU-R BS.1770 meter and a limiter |
| Choosing | Claude, by [SKILL.md](SKILL.md) and [FOOTAGE.md](FOOTAGE.md) | what goes, what matters, what is added |

`Sources/EditCore` is the arithmetic without any video and has the unit tests. `Sources/talk2reel` is everything that touches a file. `graphics` holds the pages.

## Measured

30 December 2026 where no other date stands, MacBook with M3 and 8 GB.

| Question | Result |
|---|---|
| Does picture stay with sound? | 1 ms apart at most, in 5 test videos: landscape, vertical, rotated, HDR, changing frame rate |
| Are sentences clipped? | 0 of 20 in those videos, against the times they were made with |
| How often is a Turkish word wrong? | 10.9% of 2,166 words read by people ([FLEURS](https://huggingface.co/datasets/google/fleurs), 124 clips, 25 minutes). By letter 3.3% |
| Do cuts harm real speech? | In 10 minutes of three talks, a second listening missed 8.9% of the words beside cuts and 5.5% of the others. So a little: listen to the cuts |
| How long does it take? | A 3-minute talk: 12 s to transcribe, 38 s to render. 22 s of video with a photo, two graphics and music: 12 s |
| And a long one? | 1 January 2027: 23 minutes, made of one talk played seven times, were written down in 71 s and became a 19-minute YouTube video with 234 cuts in 4.5 minutes, with 1.3 GB of memory. In full HD it takes about a third of the length of the result. 4K was not tried |
| Does sound stay with picture to the end? | 200 marks over 13.5 minutes: within about 1 ms of the recording they came from |
| Does it read an old video right? | On one of its own results: caption height 0.70 (true 0.70), 4 words (4), size 81 (82). Silences come out too long when the room is noisy, and quiet music is only suspected |
| Do the additions work? | 1 January 2027: every transition, place and graphic in a vertical and a wide test video, music 18 LU under the voice |
| Does a dance stay with its song? | 2 January 2027, three made recordings of one song, upright, wide and HDR: place in the song found within 2 ms, cuts on the beat within a frame, movement and beat at most 31 ms apart |
| Is the beat steady? | 2 January 2027, in six real pieces of music: none to 4% of the steps uneven |

```bash
swift test                                                   # 51 tests
mkdir -p .build/tv && swiftc -O -swift-version 5 tests-video/make.swift -o .build/tv/make && swiftc -O tests-video/marks.swift -o .build/tv/marks
.build/tv/make hdr .build/tv/hdr.mov && python3 tests-video/run.py hdr
.build/tv/make landscape .build/tv/landscape.mov && python3 tests-video/extras.py vertical
swiftc -O tests-video/clips.swift -o .build/tv/clips && swiftc -O tests-video/seen.swift -o .build/tv/seen
.build/tv/clips .build/tv/dance && .build/tv/make vertical .build/tv/vertical.mov && python3 tests-video/takes.py && python3 tests-video/words.py
```

## Limits

- One in ten Turkish words needs a look, mostly names and endings. Claude corrects what the context makes certain.
- It does not tell speakers apart.
- It measures movement, not meaning: which moment is the good one, Claude decides by looking at still pictures. In fast dance or sport, check the cuts yourself.
- Claude judges by your words and by still pictures. It cannot hear the music it picks, only read its tags: listen before you post.
- The free searches have limits: Openverse allows ten a day without a key, and Commons is sometimes too busy.
- The sound is held in memory: keep the recordings of one video under 30 minutes together.
- **What leaves your Mac:** with Claude, the text of what you said and small still pictures of the video go to Claude, because it chooses by them. The video and its sound do not. A search sends its words to Wikimedia and Openverse. Without Claude and without a search, nothing.

Built by Çiğdem Gökdaş with Claude Code. Something broke? [Open an issue](https://github.com/cigdem-gokdas/talk2reel/issues) with the output of `check`.

**Want to help?** [CONTRIBUTING.md](CONTRIBUTING.md) lists what nobody has tried yet, and what is missing.

[Apache 2.0](LICENSE): use it, change it, sell what you make with it. If you pass the code on, in a fork or inside your own product, [NOTICE](NOTICE) with my name and this address has to stay with it. Videos you edit need no credit.

The pictured talk is [Wikidata Istanbul 2022, Hakan Özdemir](https://commons.wikimedia.org/wiki/File:Wikidata_Istanbul_2022_-_A%C3%A7%C4%B1l%C4%B1%C5%9F_B%C3%B6l%C3%BCm%C3%BC,_Hakan_%C3%96zdemir_(1._G%C3%BCn,_T%C3%BCrk%C3%A7e).webm) by the Wikimedians of Turkic Languages User Group, CC BY 3.0, edited here. In it, [View of the Maiden Tower](https://www.flickr.com/photos/45188029@N07/5197972911) by The Puzzler, CC BY 2.0.
