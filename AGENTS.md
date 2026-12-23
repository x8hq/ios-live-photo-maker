# AGENTS.md: rules for ios-live-photo-maker

iOS app that makes Live Photos for the Lock Screen, built with `swiftc`,
without an Xcode project. `README.md` has the layout and what the Lock Screen
needs.

## Code

- `Kit/` is the submodule [ios-app-kit](https://github.com/x8hq/ios-app-kit):
  theme, UI parts, fonts, build script and workflow. Never copy its files into
  this repo; change them there. The commit after the `@` in
  `.github/workflows/build.yml` is always the commit of the submodule.
- `Sources/maker/` writes the Live Photo and has no UI code.
- `tools/live_photo.py` makes the same pairs on Linux: a changed limit or
  metadata value goes into both, and into the README.
- The app is called "Live Photo Maker" everywhere.
- Functions: numbered snake_case, e.g. `_00100_make`. Give a new function a
  free number next to the ones it belongs to; never renumber existing ones.
- Types and variables: snake_case. Library names stay as the library writes them.
- The app only builds on macOS: the `build` workflow checks it.

## Branches, commits and pull requests

- Branches: `type/topic`, with the types of the commits, in lower case with
  hyphens, e.g. `feat/crop-shape`. `main` is the only branch that stays.
- Commits: conventional commits with a scope, e.g.
  `feat(maker): add a square shape`. No attribution lines.
- Pull request titles: written the same way as commits.
- Never push without being asked.
