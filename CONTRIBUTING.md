# Contributing to Lucent

Thank you for considering contributing to Lucent!

## Guidelines

- Keep modules independent and focused.
- Follow the existing naming conventions.
- Avoid unnecessary dependencies.
- Preserve existing public functionality.
- Test changes before submitting them.

## Developing

- Set `shared.LucentDev` before loading the library so it reads your local files instead of installing from GitHub
  (see the README). It also regenerates `manifest.json`, which has to be committed with your changes: **a new file that
  is not in the manifest is never downloaded by users.**
- Raise `VERSION` in `src/init.lua` when users should get your changes: installed copies are only replaced when it changes.
- `tools/PreviewLoading.lua` runs the installer from your local files so you can see the loading panel.

## Pull Requests

Please include:

- A clear description of the change.
- The reason for the change.
- Relevant screenshots or demonstrations for visual changes.
- Any testing performed.

Keep pull requests focused on one feature or fix whenever possible.
