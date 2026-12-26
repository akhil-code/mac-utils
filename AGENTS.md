# Agent rules

- When a change is implemented and tested in a thread, create a new commit and push it to the remote repository. No need to ask for approval first. Do not push a change that is untested or whose tests fail.
- Whenever a change affects the app's UI (layout, text, icons, colors, or a new or removed section), update the README screenshot in the same commit: run `./scripts/screenshot.sh`, look at `docs/screenshot.png` to check it matches the change, and commit it. If the panel gets a new feature, first add sample data for it in `SudoBarTests/ScreenshotTests.swift`. Never use a real screen capture, because it would show personal device names.
- After any change to the app, install the fresh copy: run `./scripts/install.sh` and check that SudoBar is running from `/Applications`. This quits and reopens the running copy. Keep screen awake turns back on by itself if it was on.
