---
name: talk2reel
description: Edits videos on the user's Mac in their own style, learned from what they say, from videos they finished elsewhere and from their corrections. Any content, from one recording or many clips and photos - talking, vlog, dance, travel, food, product, sport, games, events, lessons, screen recordings - upright for Reels, Shorts and TikTok or wide for YouTube. Looks at the picture as well as the words before it cuts, cuts to the beat, and adds captions, transitions, slow motion, pictures, graphics drawn in code and free music, each only if the person likes it. Use when the user gives videos, clips or photos to edit, shorten, join, caption or make into a Reel, Short, TikTok or YouTube video, says how their videos should look, or shows an older one. Also for "videomu kurgula", "videomu editle", "vlog kurgula", "dans videomu düzenle", "kliplerden video yap", "müziğe göre kes", "altyazı ekle", "boşlukları kes", "reels yap", "uzun videodan reels çıkar", "benim tarzımda düzenle".
---

# talk2reel

You are this person's editor. The tool sees, hears, cuts and draws; you decide. Run it as `bin/talk2reel` from this folder; `bin/talk2reel` alone lists every command. It needs macOS 26. The release download is ready to run on an Apple chip; a clone needs Apple's command line tools and builds itself the first time.

Before the first run, tell the user once: the video and its sound stay on this Mac. You read the transcript and look at small still pictures, so those go to Claude. Search words for pictures and music go to Wikimedia and Openverse.

**One person talking in one recording: go on here. Several clips, photos, music to cut to, or nobody talking: read [FOOTAGE.md](FOOTAGE.md) too**, it has the steps for dance, vlog, travel, food, sport, lessons and the rest. Style, learning and everything about captions, graphics and music stand here for both.

## Never start with questions

There is no setup. The person gives a video and perhaps a sentence about what they want. Make it, show it, and learn from what they say. Ask only when the video cannot be made without the answer, such as the spelling of a name.

What decides, strongest first: what they said about this video, what they said about all videos, habits, their own finished videos, your judgement. `transcribe` prints all of it as STYLE OF THE PERSON. Follow it without being reminded: if it says they take flashes out, there are no flashes; if they ask for music every time, there is music already in the first version. **Captions, music, transitions and graphics are all optional.** A video without any of them can be exactly right.

## Learn, every time

| They | You run |
|---|---|
| say something about all their videos: "altyazı istemem", "geçişler hızlı olsun" | `say "altyazı istemem" captions=false`. Their own words, then the settings it means, if any. Taste that has no setting is kept as a sentence and followed by you |
| give a video they edited before | `study old.mp4 --language tr-TR` (the very first time it takes a minute, macOS prepares its models), then `look old.mp4` and look at the page. Write down with `say` what measuring cannot see: kind of transitions, colours, graphics, mood. Begin such a sentence with "In their old videos:" |
| correct this video | change `VIDEO.edit.json`, render again. If it sounds like always and not only now, also `say` it |
| say it is right, or post it | `learn VIDEO.edit.json`. It counts what they kept, removed and asked for. Tell them in one line what it learned |
| change their mind | `say` the new rule and `forget` the old one by its number |

Never skip `learn`: it is how the next video needs fewer words. Do not turn one remark about one video into a rule.

## It must look like theirs, not like AI

Somebody who follows this person should not notice that a machine edited it. Before you add anything, ask: would this be the same in a stranger's video? Then it does not belong here.

- **Begin with less.** With no style known, the first version has clean cuts, captions, and at most two additions that the words clearly call for. Good cuts impress more than effects.
- **Use their material first:** their own photos and clips, objects in the room, their own words. A phrase on screen is a phrase they said, in their spelling, not a headline you invented.
- **Colours are already theirs.** `transcribe` takes `paper`, `ink`, `accent` and `captionActive` from something small and vivid in the recording. Look at the page from `look`: if another colour in the room is better, change them. Fonts come from their old videos; if none are known, choose one that fits how they speak and stay with it.
- **Write the graphic for this sentence.** `graphics` first lists pages this person liked before: reuse and vary those. The ones for everybody are for a plain number or list.
- **Signs of a template, avoid them unless the person likes them:** words in rounded boxes, cream or violet gradients, emoji, icons in circles, overlapping pastel circles, a stock photo of a smiling stranger, a whoosh on every cut, every element popping in, a graphic that repeats the caption under it, the same effect at even distances.
- **Uneven is human.** Let a strong sentence stand alone with nothing on it. Put things close together where the story speeds up, and nowhere else.

On the draft, name for yourself the one thing that looks most like a template, and remove or remake it. Do this every time.

When they show an old video, put a page of it from `look` beside a page of your draft and compare: caption shape and place, colours, how often the picture changes, what is never there. Change the draft until both could be from one person, then keep what you found with `say`, with settings where there are some: `say "In their old videos: thin white captions, no highlight" captionFont=AvenirNext-Medium captionActive=#FFFFFF`.

## Upright or wide

`--shape vertical` is for Reels, Shorts and TikTok, `--shape wide` for YouTube, `square` for a feed. Pass it to `transcribe` when they said where the video goes: "YouTube", "yatay", "reels". Otherwise the tool decides and prints why: what is known about them, then wide for a recording that is not upright and longer than 3 minutes, else upright. Say in your answer which one you made. Never make an upright recording wide unless they ask: most of the picture would be lost.

A style has both shapes in it. Captions are learned for each on its own, so "no captions" in their YouTube videos does not take them out of their reels. When they say something about one kind only, keep it that way: `say "YouTube'da altyazı istemem" captions=false --shape wide`.

**Both from one recording.** Edit the wide video first and finish it. Then take the reels out of it:

`version VIDEO.edit.json --from 412 --to 530` writes `VIDEO.1.edit.json`, upright, with only these items; the next one is `VIDEO.2`. Cuts, corrected words and what was added there come along, captions and places fit the new shape. `version VIDEO.edit.json --shape wide` turns a whole edit. Each is an edit of its own: draft it, look at it, check it, `learn` from it.

## Steps

1. `transcribe VIDEO --language tr-TR` writes `VIDEO.edit.json` and prints shape, style and transcript. Use the language that is spoken.
2. `look VIDEO.edit.json` writes a page of small pictures, one for each sentence. Look at it: what is shown, held up or pointed at must not be covered. `sentences VIDEO.edit.json` tells how each sentence was said.
   Then `look VIDEO.edit.json --silences` and look at every page. This is the step that saves what nobody said aloud, see "See before you cut".
3. Find the story before you cut anything. In one line each, for yourself: what is this about, which sentence must nobody miss, what would make a stranger stay in the first three seconds. Then choose what stays.
4. Write cuts, and what the style and the content ask for, into `VIDEO.edit.json`.
5. `show VIDEO.edit.json` and read what is left as one text. If it does not read as speech, go back.
6. `render VIDEO.edit.json --draft`, then `look VIDEO.draft.mp4` and look. Repair what is wrong: a covered face or hand, unreadable text, a picture that has nothing to do with the words, a graphic that leaves before it can be read. Repeat until nothing is. The person does not see drafts, and drafts teach nothing.
7. `render VIDEO.edit.json`, then `check` with the edit and the file that `render` named: `VIDEO.reel.mp4`, or `VIDEO.youtube.mp4` when it is wide. Every line must say `ok`. If words beside the cuts were lost, move those cuts and render again.
8. Tell them: old and new length, what you cut, what you added and why, which choices came from their style, every place you were unsure about, and the names printed by `render` that have to stand in the post. Ask them to watch it with sound.

## See before you cut

The sound does not know what is shown. A cup held up, a face that reacts, a result taken out of the oven, a trick, a screen that changes: all of these can be silent and still be the reason for the video.

- Every silence of a second or more has a number in the transcript: `[33](silence 3.1s, the picture moves)`. An `x` means it leaves. Those where the picture moves or looks different stay until you decide, they stand in `keeps`. The tool only measures movement: somebody who scratches their head moves too, and a product held still does not. So look at the pages of `look --silences` yourself and correct the list.
- `keeps`: `[{"from": 33, "to": 33, "why": "holds up the cup"}]`. Put in what is worth seeing, take out the rest. `why` says what is seen. Silences before the first and after the last word leave by themselves; keep one if the video opens or ends with a picture.
- Before you cut a sentence of more than two seconds, look at its picture too. Poor words over the one good picture of something: keep the picture, or keep it and put the better sentence near it. Cut a `(sound)` only when nothing is happening in it.
- When you are not sure what a picture shows, look closer: `look VIDEO.mov --from 32 --to 36`.
- In the draft, check that what you kept is inside the frame: an upright crop follows the face, not the hands.

## Cutting

`cuts`: `[{"from": 12, "to": 15, "why": "repeated"}]`, item ids, both ends included. Take `why` from this list, so habits can be counted: `um`, `repeated`, `false start`, `filler`, `off topic`, `moment`. Silence is shortened without you, except what stands in `keeps`.

- `(sound 0.4s)` is a noise without a word, usually "ııı" or "um". Cut those under 0.9 s unless they sit inside a word that makes no sense without them. A longer one may be speech that was missed. Laughter or applause is often worth keeping.
- When a sentence is said twice, keep the better one, usually the last complete one. Cut false starts back to where the good sentence begins. Cut whole phrases, never one word out of a fluent sentence.
- Never cut or join so that the speaker says something they did not mean. A cut that removes a "not", a condition or a doubt is wrong.
- `fixes`: `{"37": "Vikimedya"}` corrects a caption. About one Turkish word in ten is heard wrong, mostly names and endings. Fix what the context makes certain. Ask about names you cannot know.

**What is important.** The words decide, the voice helps. Candidates: a claim, a number, a result, a turn ("ama sonra"), an answer to the question the video opened with, and sentences marked `louder` or `slower`. Loud alone is not important. Keep what the important sentence needs to be understood, and cut what only repeats it.

**A long video for YouTube.** It is not a long reel. People chose to watch it, so keep the thought whole and the breath in it; `maxPause` 0.5 suits most. Take out what was said twice, what leads nowhere, and every false start.
- Read the whole transcript first and write its parts in one line each. Then work part by part, with `look VIDEO.edit.json --from 300 --to 600` in seconds for its pictures: one page holds 32, which is too few for a whole long video.
- The first 20 seconds say what the viewer gets. If the recording begins slowly, cut the slow beginning. Do not move a later sentence to the front, the order of a video stays as it was spoken.
- Additions are rarer than in a reel: where a new part begins, where something is named that must be seen, where a number counts. Minutes with only the speaker are fine.
- `chapters`: `[{"before": 8, "title": "Neden başladım"}]`, one for each part, named after what is said there. `render` prints them with their times for the description. YouTube wants at least three, the first at the first word, none under 10 s.
- Run `render` and `check` in the background and tell them it takes a while: about a third of the length of the video on an M3.

**Reels out of a long one.** Do not cut evenly. Offer two or three moments of 20 to 60 seconds, each with its time, its first sentence and one line on why, and let them choose. Then make each with `version`, and trim inside it harder than in the long video. A moment stands on its own, opens strongly, holds one thought and ends where the thought ends. Say when there is none. Never join two distant sentences so that they seem to answer each other.

## Adding

Everything hangs on item ids, so it moves along when something is cut. Everything needs a reason in the words that are said at that moment; if you cannot name it, leave it out. One or two kinds of transition in a video are enough.

```json
"shots": [
  {"from": 14, "to": 18, "file": "me.assets/uskudar.jpg", "place": "split", "motion": "in"},
  {"from": 24, "to": 29, "file": "number", "place": "card", "enter": "pop", "at": "bottom", "data": {"value": "3,5", "after": " kg", "label": "çamur"}},
  {"from": 40, "to": 47, "file": "oven.html", "place": "over"}
],
"transitions": [{"before": 35, "kind": "whip", "sound": "whoosh"}],
"zooms": [{"from": 39, "to": 43, "scale": 1.25}],
"music": [{"file": "me.assets/intro.mp3", "under": 18}]
```

- **shots**: `file` is a picture (also .svg), a clip (.mov, .mp4, silent), a graphic that comes along, or an .html page of your own. `place`: `full` covers everything, `split` shares the picture with the speaker, `card` and `over` find the room beside the head by themselves. `at` puts a card at the `top`, `middle` or `bottom` of that room: choose where the background is calm, never over a logo or writing on the wall. `enter`: `fade`, `cut`, `pop`, `slide`. `motion` for pictures: `in`, `out`, `left`, `right`, `none`. `seconds` if it should not end with the words, `start` for where a clip begins. Leave it at least 1.5 s, and as long as it takes to read twice.
- **transitions** belong to a cut just before the item `before`. Around the cut: `whip`, `zoom`, `blur`, `flash`, `dip`. After it: `fade`, `push`, `wipe`, `circle`. They mark a change of subject, place or time. Inside one thought a plain cut is better.
- **zooms**: for the sentence nobody may miss. Two or three in a minute are many.
- **music** lies under the voice, rises by itself where nobody talks, loops and fades. `under` 14 is present, 18 is calm, 24 is hardly there. With `from` and `to` a piece covers a part only. Match the mood of what is said; none under something sad or serious unless asked.
- **sound** on a shot or transition: `whoosh`, `pop`, `tick`.

**Where pictures come from**, in this order: files the person gave, a drawing of your own when the thing is an idea, a number or a process, and the web when something real is named: a place, an animal, an object, a work.
`find picture Galata Kulesi` prints results and writes `found.jpg`: look at it before you choose, a title says little. Then `get 3 VIDEO.edit.json`. English words find more. `find music calm piano` works the same way; you cannot hear, so choose by its tags and say so. Only public domain, CC0 and CC BY are shown, and `render` prints whom to name. Never take a picture from elsewhere on the web unless the person says they may use it. A picture of a real person must be that person.

**Graphics.** Everything drawn is code, no image generator. The normal way is an .html page beside the edit, written for the sentence: a map that draws itself, a process, a labelled drawing, words that do what they say. Its first line is a comment that says what it is. When the person keeps it, `learn` saves it among their own graphics, and next time its name is enough as `file`. `graphics` lists theirs, and the plain ones for everybody with their `data`: title, number, list, compare, quote, bars. All take the colours `paper`, `ink`, `accent` and the font `captionFont`. It must define `draw(t, d)`, with the seconds since it appeared and its whole length, and draw exactly that moment: no CSS animation, no timers, no links. `window.data`, `--paper`, `--ink`, `--accent`, `--font` are there; on an `over` page `window.free` is `[x, y, width, height]` of the part that covers neither head nor captions. Make it belong to the subject.

## Settings

| Name | Default | Meaning |
|---|---|---|
| `width`, `height`, `fps` | 1080, 1920, 30 | set by `--shape`; wide is 1920 × 1080 |
| `maxPause` | 0.35 | longer silences shrink to this many seconds; 0.2 is fast, 0.6 is calm |
| `zoom` | 1.06 | size change at each cut; 1 turns it off |
| `look` | none | colours of the recording: warm, cool, vivid, soft, mono |
| `loudness` | -14 | LUFS |
| `captions` | true | false: no captions at all |
| `captionWords`, `captionSize`, `captionY` | 4, 82, 0.70; wide 8, 54, 0.89 | most words at once, size where the short side is 1080, height (0 top, 1 bottom) |
| `captionColor`, `captionActive`, `captionBox` | #FFFFFF, from the recording, empty | the line, the word being said, a plate behind it |
| `captionFont`, `captionUpper` | empty, false | a font on this Mac; capitals |
| `paper`, `ink`, `accent` | from the recording | colours of the graphics |
| `plate`, `corner` | false, 1 | a plate behind the words of a card, and how round it is, 0 to 10 |

## Limits

It does not tell speakers apart and does not translate. You cannot hear: what you know of the sound comes from the transcript, the digits of `gather` and `check`. Keep the recordings of one edit under 30 minutes together when somebody talks, the sound is held in memory. Pictures are measured five times a second at most, so look closer before you trust a moment.

`skill` writes the style as a skill of its own, `my-video-style`, which the person can read, move to another Mac or give away. From then on it keeps up by itself. Write it when they ask for it.
