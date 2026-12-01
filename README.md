# Antigravity CLI on Termux

This launcher runs Google's official Android ARM64 Antigravity CLI on Termux.
It adds a local profile selector and hides the known startup timezone message.
Google's CLI handles authentication, agent execution, and its own updates.

## Install

Use ARM64 Termux with Bash, Git, curl, Python, tar, coreutils, and util-linux.

```bash
curl -fsSL https://raw.githubusercontent.com/humtr/agy/main/install.sh | bash
```

The installer verifies the archive against Google's Android release manifest
and writes the executable to `~/.local/lib/agy/official/agy`. It installs the
launcher at `$PREFIX/bin/agy`. It can replace the previous managed launcher
and leaves existing profiles, sessions, and legacy files in place.

## Commands

| Command | Behavior |
| --- | --- |
| `agy` | Open the official CLI. Interactive launches use fullscreen mouse tracking if tmux is installed. |
| `agy -p …`, `agy acp` | Run the official headless CLI or ACP server directly. |
| `agy update` | Run the official CLI updater. |
| `agy setup` | Refresh the Termux launcher and install the official CLI if missing. |
| `agy profile [NAME]` | List/select profiles or open an existing named profile. |
| `agy version` | Print the official CLI version and launcher commit. |
| `agy doctor` | Print the official path, version, SHA-256, and effective timezone. |
| `agy remove` | Confirm removal of the launcher and its official CLI. Profiles and legacy files are retained. |

For details on profile isolation, timezone handling, and the migration from
the previous wrapper, see the [Termux guide](docs/AGY_TERMUX_GUIDE.md).

[Antigravity CLI reference](https://antigravity.google/docs/cli/reference) ·
[Antigravity additional terms](https://antigravity.google/terms)
