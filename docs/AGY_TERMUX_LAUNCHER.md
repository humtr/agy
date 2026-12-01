# Termux launcher

The [installer](../install.sh) reads Google's Android ARM64 release manifest,
checks the downloaded archive's SHA-512 and confirms the extracted CLI's
version. It stages the executable and launcher on their destination
filesystems and promotes each with a rename. It checks ownership before
replacing an existing public launcher.

The [launcher](../bin/agy-wrapper.sh) delegates upstream commands using the
official binary's absolute path and uses exec for normal CLI entrypoints.
A shell process reads stderr's first line, removes the specific timezone
startup message when it matches, and then streams the remaining bytes.
The launcher passes through stdin, stdout, arguments and working directory.
