The finished skill for a Mac with an Apple chip and macOS 26 or later. Nothing has to be built, so Apple's command line tools are not needed.

```bash
mkdir -p ~/.claude/skills
curl -L https://github.com/cigdem-gokdas/editlikeme-mac/releases/latest/download/editlikeme-mac-skill.tar.gz | tar -xz -C ~/.claude/skills
```

Then open Claude Code where your recordings are and say "Edit me.mov into a reel" or "Make a vlog of these clips", with a word about how you like it. The video never leaves your Mac; Claude reads its transcript and looks at small still pictures.

If you cloned the repository into that folder before, move the old folder away first. The tool is not signed by Apple's notary: the command above works, a copy downloaded in a browser is stopped by macOS until you allow it. `SHA256SUMS.txt` lets you check the file.

## New in 0.3.0

Not only talking any more: vlogs, dance, travel, food, sport, lessons, screen recordings and photos.

- **Many clips:** give it a folder. Claude looks at all of them and puts the moments in an order.
- **To the beat:** it finds the beats of your song and where it opens up. Slow motion, speed and a slow push are there too. Several recordings of one dance find their place in the song by themselves.
- **Voice and music:** the voice leads where somebody talks, the music opens up in between. `--no-music` gives the same cuts without the song, to add it inside Instagram or TikTok.
- **It looks before it cuts:** a silent moment in which something is shown stays.
- **Nothing is hidden from Claude:** it gets every sentence, and a picture at least every two seconds. It changes the edit in short lines instead of reading a long file.
- **Notes beside a video**, so that a new chat can go on with it.
- **Your style on all your Macs**, through your own Claude account, only if you ask.

If you have an older version, the same command puts the new one in its place. Your style in `~/.editlikeme` stays, and older edits still open.

**Experimental.** Measured on test videos and three conference talks. Dance and several cameras were only tried with recordings made for the test, and no iPhone recording has been tried yet.
