The finished skill for a Mac with an Apple chip and macOS 26 or later. Nothing has to be built, so Apple's command line tools are not needed.

```bash
mkdir -p ~/.claude/skills
curl -L https://github.com/cigdem-gokdas/talk2reel/releases/latest/download/talk2reel-skill.tar.gz | tar -xz -C ~/.claude/skills
```

Then open Claude Code where your recording is and say "Edit me.mov into a reel", with a word about how you like it. The video never leaves your Mac; Claude reads its transcript and looks at small still pictures.

If you cloned the repository into that folder before, move the old folder away first. The tool is not signed by Apple's notary: the command above works, a copy downloaded in a browser is stopped by macOS until you allow it. `SHA256SUMS.txt` lets you check the file.

**Experimental.** Measured on test videos and three conference talks. No iPhone recording has been tried yet.
