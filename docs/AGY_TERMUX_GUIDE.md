# Antigravity CLI on ARM64 Termux

`$PREFIX/bin/agy` launches the official executable installed at
`~/.local/lib/agy/official/agy`. Native flags, authentication, tools, model
selection, headless calls and ACP stay with Google's CLI.

## Profiles

Place or reuse named profile directories under `~/.agy-profiles/`.
`agy profile` lists the directories and offers a selection in an interactive
terminal. `agy profile NAME` enters an existing profile. The launcher applies
its home and XDG config, cache, data and state paths to the CLI process only.
It leaves the project working directory in place. The launcher's
`AGY_PROFILE_ROOT` and `AGY_PROFILE_HOME` overrides remain available.

Configuration and sessions already in those profile homes are reused.
Ordinary invocation inherits the shell's home and environment.
`agy update` uses the default home for the shared installation.

## Fullscreen mouse support

With tmux installed, `agy` and `agy profile NAME` open the official CLI
fullscreen by default in interactive Termux terminals. A dedicated tmux
server enables the button-event mouse mode (DECSET 1002) supported by Termux.
It retains the current working directory and keeps the user's tmux
configuration and sessions separate. Set `AGY_MOUSE=0` to use normal
terminal rendering for a launch. Upstream subcommands and flags, including
headless mode and ACP, go directly to the CLI.

## Timezone and startup message

The launcher inherits a nonempty `TZ` or reads Android's system timezone.
On stderr it hides the initial successful timezone setup message reported in
[Google issue #1272](https://github.com/google-antigravity/antigravity-cli/issues/1272).
It streams subsequent diagnostics and keeps stdout and exit status from the CLI.
Set `AGY_SHOW_STARTUP_TIMEZONE=1` to show the original stderr.

## Migration and updates

`agy setup` replaces the previous launcher and installs a verified Google
release into the official directory when needed. It leaves existing profiles,
OAuth/session data, and legacy runtime files in place. The old runtime
selector `agy use` is retired. The launcher has one execution target, so
legacy runtime files cannot be selected through it.

Use `agy update` for the official CLI and `agy setup` for the launcher.
Run `agy doctor` to see the path and hash of the installed executable.
