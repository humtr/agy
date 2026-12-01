# Release verification

Run `bash tests/run-all.sh` for local and CI checks. The fixture covers
archive integrity, unmodified bytes, launcher ownership, argument forwarding,
profile environment, warning filtering, exit statuses and update delegation.

For a Termux cutover, compare the installed executable with the archive
member from the Google release manifest. Check the public launcher, profile
selection, CLI error output and exit status, ACP initialization, and
interactive startup and Ctrl+C in a PTY. Exercise the official updater
on an isolated copy and compare the resulting bytes to the new release.
