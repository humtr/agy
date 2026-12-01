#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'agy setup: %s\n' "$1" >&2
    exit 1
}

[[ -n ${PREFIX:-} && $(uname -o) == Android && $(uname -m) == aarch64 ]] \
    || fail 'run setup in ARM64 Termux'
for dependency in bash curl flock git python3 sha512sum tar; do
    command -v "$dependency" >/dev/null || fail "missing command: $dependency"
done

case "${AGY_USE_CWD_SOURCE:-auto}" in
    auto)
        if [[ -f ./bin/agy-wrapper.sh ]]; then
            source_dir="$PWD"
        fi
        ;;
    1)
        [[ -f ./bin/agy-wrapper.sh ]] || fail 'no agy source in the current directory'
        source_dir="$PWD"
        ;;
    0) ;;
    *) fail 'AGY_USE_CWD_SOURCE must be 0 or 1' ;;
esac

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
if [[ -z ${source_dir:-} ]]; then
    source_dir="$scratch/repo"
    git clone --quiet --depth 1 --branch "${AGY_BRANCH:-main}" \
        "${AGY_REPO_URL:-https://github.com/humtr/agy.git}" "$source_dir"
fi

official_dir="$HOME/.local/lib/agy/official"
launcher="$PREFIX/bin/agy"
mkdir -p -- "$official_dir" "$PREFIX/bin"
exec {setup_lock}>"$official_dir/setup.lock"
flock -x "$setup_lock"

if [[ -e "$launcher" || -L "$launcher" ]]; then
    if [[ ! -f "$launcher" || -L "$launcher" ]] || ! grep -aFq 'agy termux managed launcher' "$launcher"; then
        fail "refusing to replace a launcher owned by another installation: $launcher"
    fi
fi

launcher_stage=$(mktemp "$PREFIX/bin/.agy.XXXXXX")
official_stage=''
trap 'rm -rf -- "$scratch"; rm -f -- "$launcher_stage"; if [[ -n "$official_stage" ]]; then rm -rf -- "$official_stage"; fi' EXIT

if [[ -e "$official_dir/agy" || -L "$official_dir/agy" ]]; then
    [[ -f "$official_dir/agy" && -x "$official_dir/agy" && ! -L "$official_dir/agy" ]] \
        || fail "invalid official CLI: $official_dir/agy"
else
    official_stage=$(mktemp -d "$official_dir/.install.XXXXXX")
    manifest=https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/android_arm64.json
    curl -fsSL --max-time 30 "$manifest" -o "$scratch/manifest.json"
    python3 - "$scratch/manifest.json" >"$scratch/release" <<'PY'
import json
import re
import sys

with open(sys.argv[1], encoding="utf-8") as stream:
    release = json.load(stream)

version, url, digest = (release[key] for key in ("version", "url", "sha512"))
if not re.fullmatch(r"[0-9]+[.][0-9]+[.][0-9]+", version):
    raise SystemExit("agy setup: invalid release version")
if not re.fullmatch(r"https://storage[.]googleapis[.]com/antigravity-public/[A-Za-z0-9._/-]+", url):
    raise SystemExit("agy setup: invalid release URL")
if not re.fullmatch(r"[0-9a-fA-F]{128}", digest):
    raise SystemExit("agy setup: invalid release checksum")
print(f"{version}\n{url}\n{digest.lower()}")
PY
    mapfile -t release <"$scratch/release"
    curl -fsSL --max-time 180 "${release[1]}" -o "$scratch/cli.tar.gz"
    printf '%s  %s\n' "${release[2]}" "$scratch/cli.tar.gz" | sha512sum -c -
    tar -xOzf "$scratch/cli.tar.gz" antigravity >"$official_stage/agy"
    chmod 755 "$official_stage/agy"
    [[ $(TZ=UTC "$official_stage/agy" --version) == "${release[0]}" ]] \
        || fail 'official CLI version does not match the release manifest'
    mv -f -- "$official_stage/agy" "$official_dir/agy"
fi

revision=$(git -C "$source_dir" rev-parse --short HEAD)
{
    printf '#!%s\n' "$(command -v bash)"
    printf 'AGY_WRAPPER_REVISION=%q\n' "$revision"
    tail -n +2 "$source_dir/bin/agy-wrapper.sh"
} >"$launcher_stage"
chmod 755 "$launcher_stage"
"$launcher_stage" version
mv -f -- "$launcher_stage" "$launcher"
