#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
bash -n install.sh
bash -n bin/agy-wrapper.sh

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export AGY_FIXTURE="$scratch"
export HOME="$scratch/home"
export PREFIX="$scratch/prefix"
export PATH="$scratch/bin:$PATH"
export AGY_USE_CWD_SOURCE=1
unset AGY_PROFILE_ROOT AGY_PROFILE_HOME AGY_SHOW_STARTUP_TIMEZONE AGY_MOUSE

mkdir -p "$HOME/.agy-profiles/primary" "$PREFIX/bin" "$scratch/bin"
launcher="$PREFIX/bin/agy"
official="$HOME/.local/lib/agy/official/agy"
warning='ERROR: logging before google.Init: I1201 17:26:23.798401       1 server_zerog.go:46] Initialized Android local timezone to Asia/Seoul'

cat >"$scratch/bin/uname" <<'SH'
#!/usr/bin/env bash
case "$1" in
    -o) echo Android ;;
    -m) echo aarch64 ;;
    *) exit 2 ;;
esac
SH
cat >"$scratch/bin/curl" <<'SH'
#!/usr/bin/env bash
case "$4" in
    */manifests/android_arm64.json) cp "$AGY_FIXTURE/manifest.json" "$6" ;;
    https://storage.googleapis.com/antigravity-public/fixture.tar.gz)
        cp "$AGY_FIXTURE/archive.tar.gz" "$6" ;;
    *) exit 2 ;;
esac
SH
cat >"$scratch/antigravity" <<'SH'
#!/usr/bin/env bash
case "${1:-}" in
    --version)
        printf '1.9.8\n'
        ;;
    error)
        printf '%s\n' "$AGY_FIXTURE_WARNING" >&2
        printf 'error: invalid argument\ntrailing bytes' >&2
        exit 19
        ;;
    timezone-failed)
        printf '%s\n' 'ERROR: logging before google.Init: W1201 08:26:53.276285       1 server_zerog.go:48] Failed to load Android timezone "bad": unknown time zone bad' >&2
        ;;
    delayed-warning)
        printf 'error first\n%s\n' "$AGY_FIXTURE_WARNING" >&2
        ;;
    update)
        printf 'upstream update in %s\n' "$HOME"
        ;;
    *)
        printf 'home=%s\nconfig=%s\ntimezone=%s\ncwd=%s\n' "$HOME" "${XDG_CONFIG_HOME:-}" "$TZ" "$PWD"
        printf 'arg=<%s>\n' "$@"
        ;;
esac
SH
sed -i "1c#!$(command -v bash)" "$scratch/bin/uname" "$scratch/bin/curl" "$scratch/antigravity"
chmod +x "$scratch/bin/uname" "$scratch/bin/curl" "$scratch/antigravity"
export AGY_FIXTURE_WARNING="$warning"
tar -czf "$scratch/archive.tar.gz" -C "$scratch" antigravity
digest=$(sha512sum "$scratch/archive.tar.gz" | cut -d ' ' -f 1)
manifest() {
    printf '{"version":"1.9.8","url":"https://storage.googleapis.com/antigravity-public/fixture.tar.gz","sha512":"%s"}\n' "$1" >"$scratch/manifest.json"
}
manifest "$digest"

cd "$(git rev-parse --show-toplevel)"
printf '%s\n' '# agy termux managed launcher' >"$launcher"
bash install.sh >"$scratch/install.log"
cmp "$official" "$scratch/antigravity"
[[ $("$launcher" --version) == 1.9.8 ]]
"$launcher" doctor | grep -F -- "$official"

set +e
actual=$("$launcher" error 2>&1 >"$scratch/out")
status=$?
set -e
[[ $status == 19 && ! -s "$scratch/out" ]]
expected=$(printf 'error: invalid argument\ntrailing bytes')
[[ "$actual" == "$expected" ]]
[[ $(AGY_SHOW_STARTUP_TIMEZONE=1 "$launcher" error 2>&1 >/dev/null || :) == "$warning"$'\n'"$expected" ]]
[[ $("$launcher" delayed-warning 2>&1) == 'error first'$'\n'"$warning" ]]
[[ $("$launcher" timezone-failed 2>&1) == *'unknown time zone bad' ]]

TZ=Asia/Seoul "$launcher" -p 'a b' '--literal' >"$scratch/out"
grep -Fx 'timezone=Asia/Seoul' "$scratch/out"
grep -Fx 'arg=<a b>' "$scratch/out"
grep -Fx 'arg=<--literal>' "$scratch/out"
grep -Fx "cwd=$PWD" "$scratch/out"
TZ=Asia/Seoul XDG_CONFIG_HOME="$scratch/global" "$launcher" profile primary >"$scratch/out"
grep -Fx "home=$HOME/.agy-profiles/primary" "$scratch/out"
grep -Fx "config=$HOME/.agy-profiles/primary/.config" "$scratch/out"
"$launcher" profile </dev/null | grep -F primary
if "$launcher" profile ../primary; then
    printf 'path traversal accepted\n' >&2
    exit 1
fi
[[ $(AGY_PROFILE_HOME="$HOME/.agy-profiles/primary" "$launcher" update) == "upstream update in $HOME" ]]

{
    printf '#!%s\n' "$(command -v bash)"
    cat <<'SH'
set -euo pipefail
[[ -z ${TMUX:-} && -z ${TMUX_PANE:-} ]]
[[ $1 == -L && $2 == agy-mouse-* && $3 == -f && $4 == /dev/null ]]
shift 4
[[ $1 == new-session && $5 == ';' && $6 == set-option && $7 == -g && $8 == mouse && $9 == on ]]
[[ ${14} == off && ${19} == None ]]
printf 'tmux mouse on\n'
exec "$2" "$3" "$4"
SH
} >"$scratch/bin/tmux"
chmod +x "$scratch/bin/tmux"
python3 - "$launcher" <<'PY'
import errno
import os
import pty
import subprocess
import sys
from pathlib import Path

launcher = sys.argv[1]
env = dict(os.environ, TMUX="/other/session,1,0", TMUX_PANE="%1")

def terminal_run(*args, **overrides):
    master, slave = pty.openpty()
    with subprocess.Popen(
        [launcher, *args], stdin=slave, stdout=slave, stderr=slave,
        env={**env, **overrides},
    ) as process:
        os.close(slave)
        try:
            assert process.wait(timeout=5) == 0
            response = bytearray()
            while True:
                block = os.read(master, 4096)
                if not block:
                    break
                response.extend(block)
        except OSError as error:
            if error.errno != errno.EIO:
                raise
        finally:
            if process.poll() is None:
                process.kill()
            os.close(master)
    return response.decode()

default = terminal_run()
assert "tmux mouse on" in default and 'arg=<{"altScreenMode":"always"}>' in default
profile = terminal_run("profile", "primary")
assert "tmux mouse on" in profile and f"home={Path.home() / '.agy-profiles/primary'}" in profile
assert "tmux mouse on" not in terminal_run(AGY_MOUSE="0")
headless = terminal_run("-p", "test")
assert "tmux mouse on" not in headless and "arg=<-p>" in headless
noninteractive = subprocess.check_output([launcher], stdin=subprocess.DEVNULL, env=env, text=True)
assert "tmux mouse on" not in noninteractive
PY

# Running setup again keeps the official file and still rejects another owner's launcher.
manifest "$(printf '%0128d' 0)"
bash install.sh >"$scratch/install.log"
cmp "$official" "$scratch/antigravity"
mkdir -p "$scratch/new-home" "$scratch/unmanaged/bin"
printf 'unmanaged\n' >"$scratch/unmanaged/bin/agy"
if PREFIX="$scratch/unmanaged" bash install.sh >"$scratch/log" 2>&1; then
    printf 'unmanaged launcher overwritten\n' >&2
    exit 1
fi
[[ $(cat "$scratch/unmanaged/bin/agy") == unmanaged ]]
if HOME="$scratch/new-home" bash install.sh >"$scratch/log" 2>&1; then
    printf 'bad release checksum accepted\n' >&2
    exit 1
fi
[[ ! -e "$scratch/new-home/.local/lib/agy/official/agy" ]]
[[ $("$launcher" --version) == 1.9.8 ]]
printf 'Release gates passed\n'
