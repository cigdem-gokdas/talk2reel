The finished skill for a Mac with an Apple chip and macOS 26 or later. Nothing has to be built, so Apple's command line tools are not needed.

```bash
mkdir -p ~/.claude/skills
curl -L https://github.com/cigdem-gokdas/editlikeme-mac/releases/latest/download/editlikeme-mac-skill.tar.gz | tar -xz -C ~/.claude/skills
```

Then open Claude Code where your recordings are and say "Edit me.mov into a reel" or "Make a vlog of these clips", with a word about how you like it. The video never leaves your Mac; Claude reads its transcript and looks at small still pictures.

If you cloned the repository into that folder before, move the old folder away first. The tool is not signed by Apple's notary: the command above works, a copy downloaded in a browser is stopped by macOS until you allow it. `SHA256SUMS.txt` lets you check the file.

## New in 0.4.0

A new name. What was called talk2reel is now **editlikeme-mac**, because it does much more than talking reels, and its command is `editlikeme`. For Windows and Linux there is [editlikeme-windows](https://github.com/cigdem-gokdas/editlikeme-windows).

- **Your style comes along.** The first start copies what it learned from `~/.talk2reel` to `~/.editlikeme`. The old folder stays as it is.
- Edits you made before still open.
- Everything else works as in 0.3.0.

If you have talk2reel, remove it after installing this one, or Claude sees both: the folder `~/.claude/skills/talk2reel`, or the plugin `talk2reel`.

**Experimental.** Measured on test videos and three conference talks. Dance and several cameras were only tried with recordings made for the test, and no iPhone recording has been tried yet.
