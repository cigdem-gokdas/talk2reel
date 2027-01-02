# Contributing to editlikeme-mac

Trying it and writing down what went wrong is as useful as code.

## Where help is wanted

- [Try it on a video from an iPhone](https://github.com/cigdem-gokdas/editlikeme-mac/issues/2) · a good first one
- [Try it on a Mac with an Intel chip](https://github.com/cigdem-gokdas/editlikeme-mac/issues/3) · a good first one
- [Measure how well it hears another language](https://github.com/cigdem-gokdas/editlikeme-mac/issues/4)
- [Render recordings longer than 30 minutes](https://github.com/cigdem-gokdas/editlikeme-mac/issues/5)

The current list: [help wanted](https://github.com/cigdem-gokdas/editlikeme-mac/issues?q=is%3Aopen+label%3A%22help+wanted%22). Something else is welcome too; for a big change open an issue first.

## Set up and test

```bash
swift build -c release && swift test     # macOS 26 or later
bin/editlikeme                            # the commands
```

The tests with video are in `tests-video/`.

The same checks run on every pull request.

## Please keep to this

- **No recordings of people** without their consent, not even in an issue. The output of `bin/editlikeme check` says most of it.
- Nothing but Apple's own frameworks: no ffmpeg, no Python at run time, no key.
- A recording is only ever read.
- Small pull requests, one thing each. Say what you tried and what you saw.
- Written with AI? Fine, if you ran it and can explain it.
