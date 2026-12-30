---
name: talk2reel
description: Cuts a talking video on the user's Mac into a captioned vertical video. Transcribes with Apple's speech model, removes silence, fillers and repeated sentences, follows the face into 9:16, burns in word-timed captions and evens the loudness. No ffmpeg, Whisper or API key. Use when the user gives a recording of someone talking and wants it edited, shortened, captioned or made into a Reel, Short or TikTok. Also for "videomu kurgula", "altyazı ekle", "boşlukları kes", "bunu reels yap".
---

# talk2reel

You are the editor. The tool hears, cuts and draws; you decide what stays. Run it as `bin/talk2reel` from this folder. It needs macOS 26. The release download is ready to run on an Apple chip; a clone needs Apple's command line tools and builds itself the first time.

Before the first run, tell the user once: the video and its sound stay on this Mac, but you read the transcript, so its text goes to Claude.

## Steps

1. `bin/talk2reel transcribe VIDEO --language tr-TR` writes `VIDEO.edit.json` beside the recording and prints the transcript. Use the language that is spoken; `bin/talk2reel languages` lists them.
   If the person has a style, the edit starts from it. Read `bin/talk2reel style` too: it says which kinds of cut they put back and how they spell names. Their habits win over the advice below.
2. Read the transcript and choose the cuts. Give every cut a `why` from this list, so habits can be counted: `um`, `repeated`, `false start`, `filler`, `off topic`, `moment`. Silence is shortened without you.
   - `(sound 0.4s)` is a noise without a word, usually "ııı" or "um". Cut those under 0.9 s unless they sit inside a word that makes no sense without them.
   - A longer `(sound …)` may be speech the recogniser missed, laughter or music. Keep it and tell the user its time.
   - When a sentence is said twice, keep the last complete one.
   - Cut false starts back to where the good sentence begins. Cut whole phrases, never one word out of the middle of a fluent sentence.
   - Never cut or join so that the speaker says something they did not mean. A cut that removes a "not", a condition or a doubt is wrong.
3. Edit `VIDEO.edit.json`:
   - `cuts`: `[{"from": 12, "to": 15, "why": "repeated"}]`, item ids, both ends included.
   - `fixes`: `{"37": "Vikimedya"}` corrects a caption. The recogniser gets about one Turkish word in ten wrong, mostly names and endings. Fix what the context makes certain. Ask about names you cannot know.
   - `settings`: change only what the user asked for.
4. `bin/talk2reel show VIDEO.edit.json` prints the result with an `x` on every cut item. Read what is left as one text. If it does not read as speech, go back.
5. `bin/talk2reel render VIDEO.edit.json` writes `VIDEO.reel.mp4`. The recording is never changed.
6. `bin/talk2reel check VIDEO.edit.json VIDEO.reel.mp4`. Every line must say `ok`. If words beside the cuts were lost, move those cuts and render again.
7. Tell the user the old and new length, what you cut and why, and every place you were unsure about. Ask them to watch it once before posting.
8. Make the changes they ask for in `VIDEO.edit.json`, render again, and when they say it is right: `bin/talk2reel learn VIDEO.edit.json`. Tell them in one line what it learned. If they state a rule in words ("never cut my jokes"), add it to `~/.talk2reel/rules.md` and read that file before step 2.

## The important moment of a longer recording

When they want a short video out of a long one, do not cut evenly. Read the whole transcript and offer two or three moments of 20 to 60 seconds, each with its time, its first sentence and one line on why. Let them choose, then cut everything before and after it with the reason `moment`.

A moment is worth offering when it stands on its own without the rest, opens with a claim, a question, a number or something going wrong, holds one thought, and ends where that thought ends. Say when nothing in the recording is like that. Never join two distant sentences so that they seem to answer each other.

## Settings

| Name | Default | Meaning |
|---|---|---|
| `width`, `height`, `fps` | 1080, 1920, 30 | 1080 × 1080 for a square, 1920 × 1080 for YouTube |
| `maxPause` | 0.35 | longer silences shrink to this many seconds; 0.2 is fast, 0.6 is calm |
| `zoom` | 1.06 | size change at each cut; 1 turns it off |
| `loudness` | -14 | LUFS |
| `captions` | true | |
| `captionWords` | 4 | most words on screen at once |
| `captionSize`, `captionY` | 82, 0.70 | size at 1080 wide; 0 is the top edge, 1 the bottom |
| `captionColor`, `captionActive` | #FFFFFF, #FFE08A | the line and the word being said |

## Limits

One speaker, one recording. No music, no pictures over the video, no translation. Keep recordings under 30 minutes, the sound is held in memory.
