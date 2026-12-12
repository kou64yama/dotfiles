# dotfiles

Personal configuration files for Git, Zsh, tmux, and Neovim.

## Included tools

- Git: global `.gitconfig`
- Zsh: `.zshrc` and Zim modules configured through `.zimrc`
- tmux: TPM, tmux-sensible, tmux-pain-control, tmux-prefix-highlight, and the Dracula theme
- Neovim: Lua-based configuration bootstrapped with lazy.nvim

## Prerequisites

Running `install.sh` from a local checkout requires `bash`, `diff`, `patch`,
`tar`, `mktemp`, `dirname`, `basename`, `readlink`, `mkdir`, `cp`, `chmod`, `stat`, `cat`, `rm`, `mv`, and `find`.
The `patch` command must support `--dry-run`, `--forward`, and `--batch`.

The bootstrap installation also requires `curl` and a `tar` implementation
that supports gzip extraction and `--strip-components`.

To use all installed configuration files, install the corresponding tools as needed:
`git`, `zsh`, `tmux`, and `neovim`.

## Installation

```bash
bash -c "$(curl -fsSL https://github.com/kou64yama/dotfiles/raw/main/bootstrap.sh)"
```

The bootstrap script downloads this repository and runs `install.sh -i`, which
shows the generated patch and permission changes before applying them to your
home directory.

## Docker

Pull the prebuilt image from GitHub Container Registry:

```bash
docker pull ghcr.io/kou64yama/dotfiles:latest
```

Start an interactive shell:

```bash
docker run --rm -it ghcr.io/kou64yama/dotfiles:latest
```

## Customization

Source files live under `files/<tool>/`, such as `files/git/`,
`files/zsh/`, `files/tmux/`, and `files/nvim/`.

To add or change an installed file:

1. Edit or add the source file under `files/<tool>/`.
2. Add or update its entry in `manifest.txt` using the format
   `mode destination source`.
3. Test the installer against a temporary home directory:

   ```bash
   HOME="$(mktemp -d)" ./install.sh
   ```

For local installation, preview the patch before applying it:

```bash
./install.sh -i
```

The installer applies manifest permissions to new files and whenever the
manifest permissions change. Otherwise, it preserves local permission changes.
If a file whose manifest permissions changed has been deleted locally, the
installer reports an error instead of restoring it.

Before applying changes, the installer backs up managed files and regular-file
symlink targets. If application fails or receives INT, TERM, or HUP, it restores
their previous contents, permissions, links, and installation snapshot. A link
whose target cannot be safely backed up stops installation before changes are
applied. If restoration fails, the error identifies the affected paths and the
retained backup directory; its `paths` file maps backup numbers to original
paths and link targets for manual recovery. Abrupt termination such as SIGKILL,
power loss, and concurrent external changes are not recoverable automatically.

Run `./install.sh --status` to list files modified or deleted, and permission
differences, since the last installation. Add `--diff` to show content
differences. This check does not change files and treats local changes as normal.

Run the installer regression tests with `bash tests/run.sh`. The tests use
temporary home and repository directories.

Add test functions to `tests/install.sh` (or a new file sourced by
`tests/run.sh`) and register each with `run_test`. Use the assertions in
`tests/test_helper.sh` to report failures.
