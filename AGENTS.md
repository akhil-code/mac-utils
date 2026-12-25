# Agent rules

- When a thread is done or closed, or a task given to the agent is done, ask the user for approval to push. Once they approve, push the changes to the remote repository. Do not push without approval.
- Whenever a change affects the app's UI (layout, text, icons, colors, or a new or removed section), update the README screenshot in the same commit: run `./scripts/screenshot.sh`, look at `docs/screenshot.png` to check it matches the change, and commit it. If the panel gets a new feature, first add sample data for it in `SudoBarTests/ScreenshotTests.swift`. Never use a real screen capture, because it would show personal device names.
- After any change to the app, install the fresh copy: run `./scripts/install.sh` and check that SudoBar is running from `/Applications`. This quits the running copy, so Keep screen awake turns off.
