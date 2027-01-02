# Several clips, music, and footage without words

Part of the [editlikeme-mac](SKILL.md) skill. Read this when there is more than one clip, when there are photos, or when nobody talks: dance, vlog, travel, food, sport, products, events, games, screen recordings. What `SKILL.md` says about style, learning and honesty holds here too.

With one person talking to one camera the words decide. Here the picture does, and **you have to look**. The numbers only tell you where.

## Steps

1. `gather FOLDER --music song.m4a --language tr-TR` writes one edit for all clips and photos, in the order they were filmed. Files can be named one by one. Add `--no-words` when nobody says anything worth hearing, which is much faster, and `--shape` if they said where it goes; else it follows how most of it was filmed. No song? Then ask the person for theirs, or `find music`, or work without: sea, steps and a market have their own sound.
2. Read what it prints. For each clip one digit a second for movement and for sound; what is said, with its seconds; which seconds of the song a dance shows; for the music its tempo and where it opens up.
3. `look TRIP.edit.json` shows all clips, a picture every one or two seconds, on as many pages as it takes. Look at every page; nothing was sorted out for you. Then look closer at every clip you may use, `look TRIP.edit.json --clip 3 --from 10 --to 24`, until you know the second where the thing happens: the jump, the laugh, the pour, the turn. High digits are only a hint. A still face can be the best picture of the day, and a camera on its way into a pocket moves most of all.
4. Write the story in one line each, for yourself: what is this about, which picture opens it, where does it turn, which picture ends it. Then choose takes for it. Use about one part in ten of a day's footage, and say what you left out when it might matter.
5. Write `takes` with `change TRIP.edit.json - ` (never read or write the edit file itself, see "The edit" in `SKILL.md`): `takes […]` for all, then `replace takes 3 {…}`, `add takes {…}`, `remove takes 5`. `text TRIP.edit.json` prints what is said in the order of the takes. `render TRIP.edit.json --draft`, `look TRIP.draft.mp4`, repair, repeat. Then `render`, `check`, and tell them, as in `SKILL.md`.

## Takes

```json
"music": [{"file": "song.m4a", "start": 38.4}],
"takes": [
  {"clip": 2, "from": 14.2, "beats": 4, "push": 1.08, "why": "the sea behind the door"},
  {"clip": 5, "talk": true, "from": 3, "to": 19, "why": "says where we are"},
  {"clip": 1, "from": 7.5, "beats": 2, "speed": 0.5, "focus": [0.7, 0.4], "why": "the jump"},
  {"clip": 7, "beats": 4, "push": 1.1, "why": "photo of the ticket"}
]
```

Takes follow each other in the order of the list, and any clip may come again. `clips` is written by the tool, leave it alone.

| Name | Meaning |
|---|---|
| `clip` | its number in `gather` |
| `from`, `to` | seconds of that clip. Without `from`, a clip that knows its place in the song shows exactly what is being heard |
| `beats` or `seconds` | how long it stays, instead of `to`. With `beats` the cut lies on the beat |
| `talk` | true where somebody is to be understood: silences and `cuts` leave it, it gets captions, and the music goes down. Under music, words in other takes are only sound |
| `speed` | 0.5 is slow motion, 2 is twice as fast. Slow only what was filmed with 50 pictures a second or more, `gather` prints it. Such a take has no sound of its own |
| `volume` | 0 to 1, its own sound. 0 for wind and chatter under music; leave it up for a splash, a cheer, a door |
| `push` | slowly closer, 1.05 to 1.12. Below 1 slowly away. For still pictures and photos; a moving camera moves enough |
| `focus` | the point that must stay in the frame, from the left and from the top, 0 to 1 |
| `enter`, `sound` | a transition into it, as in `SKILL.md` |
| `why` | what is seen. `learn` remembers these words when the person takes a take out |

Shots, graphics, zooms and transitions that hang on item ids work in `talk` takes. A graphic over a take without words goes on the take: `{"take": 1, "after": 0.2, "seconds": 2, "file": "title", "place": "over", "data": {"text": "Kaş"}}` in `shots`.

**The upright crop.** From a wide clip only a third remains. The tool follows a face, a body, or what stands out. In a landscape it may choose the rocks and lose the bridge: look at the draft, and give `focus` wherever the subject is beside the middle. A wide clip whose subject fills the width is better left out of an upright video, or shown in the wide one.

## To the beat

- Choose `start` in the music so that the place where it opens up meets your best picture, not the other way round. Before it, longer takes; after it, shorter ones.
- Count in 2, 4 and 8. A phrase is mostly 8 or 16 beats: begin a new place or a new thought there. Above 130 beats a minute, a cut on every beat is too much; below 80, a take of 4 beats is already long.
- Do not cut on every beat through a whole video. Four takes of 2, then one of 8 that may breathe, sounds like music. The same length all the time sounds like a machine.
- Put the moment itself on the beat: the foot that lands, the glass that is set down. If it happens 0.8 s after `from`, move `from`.
- End on a beat with a picture that stays, not in the middle of a movement.

## What each kind needs

**Dance.** The dance is the video, the edit serves it. If several recordings show the same song, `gather` finds their place: leave out `from` and the steps stay with the music whichever camera you take. With one recording, leave it mostly whole. Cut on the strong beat, and where the movement changes direction, never in the middle of a turn. The whole body with the feet in the long parts, closer for face and hands for 2 to 4 beats. No zooms or shakes against the movement. Slow motion only for a jump or a turn, then back exactly in time: a take without `from` does that by itself. Do not mirror it, steps are learned from it. The clip's own sound is off when the song lies under it, `volume` 0. One of the strongest two seconds opens a Reel.

**Vlog.** People follow a person, not places. Open with the best moment of the day or with what is going to happen, then begin. Speech carries it: `talk` takes, and between them 2 to 4 takes of what they talk about, with real sound. A picture of a thing belongs beside the sentence about it. One short music passage where time goes by. Keep what went wrong, that is the part people remember. Titles only for a new place or day.

**Travel.** From far to near: the place, the street, the hand. Never three landscapes in a row. Look for pairs: a door and the sea behind it, feet on stone and feet in sand. Movement to the left goes on well with movement to the left. People in it, theirs first.

**Food.** The finished dish for 1 to 2 seconds first, then the steps in order, each at the moment it happens: pouring, cutting, turning. Speed up stirring and waiting, 2 to 8. Leave the sizzle and the knife audible. Amounts as words on the picture, only if they were said or given. The first bite ends it.

**Product, craft, before and after.** What it does, in use, in the first two seconds. Hands and detail. Before and after from the same side, next to each other in time. Nothing on screen that the person did not say about it.

**Sport and games.** Three seconds before the moment, the moment, the reaction. Once more in slow motion for the best one only. Keep the cheer. The score only if it is seen or was told. In a game, cut the ways between, and keep the speaker's reaction together with what caused it.

**Events, weddings, concerts.** The order of the day. Faces that watch are worth as much as what they watch. Words of a speech as a `talk` take over quiet pictures of the day. Longer takes, soft music, `fade` between parts.

**Screen recordings and lessons.** Every step stays, in order. Take out loading and searching. The place where it happens must be readable: `zooms` on the sentence, or a take with `focus` and `push` up to 1.6. Captions must not cover the button. For a wide screen make a wide video; upright only when the part that matters is narrow.

**Photos only.** 2 to 4 beats each, `push` of 1.06 to 1.1 that goes in and out by turns, pairs that belong together, one that stays longer. Portraits closer, groups whole.

**Anything else.** Ask what somebody who was not there must see to understand it, and what somebody who was there would miss. The first decides what goes in, the second what may not be left out.

## Look out for

- The same moment twice. `check` names such takes; fine as an opening or a repeat you meant, else take one out.
- Black, blurred or shaking pictures, a finger on the lens, a camera being put down: look at the first and last half second of each take.
- Children and strangers who are clearly recognisable: mention it, the person decides about posting.
- A well-known song: the video keeps it, but the app where it is posted may mute it. Say so once and give them `render TRIP.edit.json --no-music` too: the same cuts without the song, so that they can add it in the app. Tell them at which second of the song it has to start, the `start` of the music.
- Clips from one day in different light: one `look` for all, no effect on single ones.
