#!/usr/bin/env bash
# Test setup without fetching an engine or changing the user's application menu.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
scratch=$(mktemp -d)
export XDG_DATA_HOME="$scratch/App data"
clean_test() {
    rm -f -- "$scratch/fake-godot" "$XDG_DATA_HOME/applications/breakwater.desktop" \
        "$XDG_DATA_HOME/breakwater/"{godot,mark.svg,launch.gd,source.txt,setup.log}
    rmdir -- "$XDG_DATA_HOME/breakwater" "$XDG_DATA_HOME/applications" "$XDG_DATA_HOME" "$scratch"
}
trap clean_test EXIT
export BREAKWATER_GODOT="$scratch/fake-godot"
cat > "$BREAKWATER_GODOT" <<'EOF'
#!/usr/bin/env bash
set -eu
if [[ $1 == --version ]]; then
    echo 4.5.1.stable.official.test
    exit
fi
[[ $1 == --headless && $2 == --path && $3 == "$XDG_DATA_HOME/breakwater" ]]
[[ $4 == --script && $5 == launch.gd && -s $3/source.txt && -s $3/launch.gd ]]
EOF
chmod +x "$BREAKWATER_GODOT"
bash "$root/scripts/run-linux.sh" --check-only
entry="$XDG_DATA_HOME/applications/breakwater.desktop"
grep -Fx 'Name=Breakwater' "$entry"
grep -Fx "Exec=\"$XDG_DATA_HOME/breakwater/godot\" --headless --path \"$XDG_DATA_HOME/breakwater\" --script launch.gd" "$entry"
grep -Fx "Icon=$XDG_DATA_HOME/breakwater/mark.svg" "$entry"
grep -Fx "$root" "$XDG_DATA_HOME/breakwater/source.txt"
if command -v desktop-file-validate >/dev/null; then desktop-file-validate "$entry"; fi
unset BREAKWATER_GODOT
bash "$root/scripts/run-linux.sh" --check-only
entries=("$XDG_DATA_HOME"/applications/*.desktop)
[[ ${#entries[@]} == 1 ]]
echo 'PASS Linux setup, cached engine, paths with spaces and one application entry.'
