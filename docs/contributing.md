# Contributing

How to set up a clone and add files. The rules for code and runs are in `CLAUDE.md`.

## Git LFS and large files (ARC-5)

Media files are stored in [Git LFS](https://git-lfs.com), not in plain git (issue #1621).

- **Install `git lfs` before you clone**, then run `git lfs install` once. Without it the
  `.wav` and `.png` files arrive as small text pointers and Godot cannot import them. In a
  clone made without it: `git lfs install`, then `git lfs pull`.
- **The rule: any file over 1 MB goes through LFS.** `tools/check_large_files.sh` reads the
  committed files and fails, naming each file, when one over 1 MB (1 048 576 bytes) is stored
  in plain git. CI runs it on every pull request, in the `Tool tests` job.
- **Media types are tracked whole** in `.gitattributes`: `.wav`, `.ogg`, `.mp3`, `.png`,
  `.jpg`, `.jpeg`, `.webp`, `.exr`, `.hdr`, `.glb`, `.ttf` and `.otf`, at any size, so a file
  that grows past the limit is already in LFS. Text formats (`.gd`, `.tscn`, `.tres`, `.json`,
  replays) stay in plain git (ARC-5).
- **A new binary type** that may grow past 1 MB: `git lfs track "*.ext"`, commit the changed
  `.gitattributes` with the file, and add the type to the list above. A file already committed
  in plain git moves with `git add --renormalize <file>`.

CI fetches the LFS files in every job that imports, tests or exports the game, through
`.github/actions/lfs-pull`, which caches them on the list of LFS pointers. LFS storage and
downloads count against the repository owner's GitHub LFS quota.
