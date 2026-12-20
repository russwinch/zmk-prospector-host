# CLAUDE.md

## Git workflow: trunk-based

- Work on a branch; merging straight to `main` is preferred, no pull request
  unless asked for.
- Before updating `main`, wait for the App workflow (`.github/workflows/app.yml`)
  to pass on the branch, then fast-forward `main` to it
  (`git push origin <branch>:main`). Don't force-push `main`.
- A run on `main` publishes a release (`v1.<run number>`), which the app
  offers as an update and `install.sh` installs.

## Repo notes

- `Sources/HostCore` is plain Foundation and holds everything but the Mac
  readings and the UI; `Sources/ProspectorHost` is the menu-bar app (macOS
  only).
- A cloud session has no Swift toolchain, so the code is only checked by the
  App workflow: tests, build, then `smoke.sh` runs the built app for a few
  seconds with `--pretend <file>` and checks every kind of line arrived.
  Check that run after pushing; its `screenshots` artifact has the menu's
  view in a window.
- `--pretend` never opens a serial port. Nothing run as a test may reach a
  real dongle; mock new hardware the same way.
- The lines (`Feed.swift`, `FeedLines`) are what zmk-config's
  `src/dongle_host_feed.c` reads: change both together. The dongle ignores
  lines it doesn't know, so a new kind goes here first.
- The port is the Keyboard Writer module's (russwinch/keyboard-writer,
  `firmware/`): opened, a device greets "keyboard-writer <shield>", and a
  dongle's shield ends in `_dongle`. Keyboard Writer only gets that greeting
  when it opens the port itself, so this app lets go of the port while
  Keyboard Writer runs (`HostModel.keyboardWriter`).
- Releases are signed with Keyboard Writer's self-signed certificate (the same
  `SIGNING_P12` and `SIGNING_PASSWORD` secrets), so macOS sees each update
  as the same app; without them it is signed ad hoc.
- Self-update is Keyboard Writer's (`AppUpdates.swift`, copied): keep fixes
  in step.
- Not yet tried on a real Mac and dongle: only CI has built and run it.
