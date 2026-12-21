#!/usr/bin/env bash
# First run or repair. Subsequent menu launches go straight to the private engine.
set -Eeuo pipefail
umask 077
source_dir=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
install_dir="$data/breakwater"
apps="$data/applications"
engine="$install_dir/godot"
temp=""

message() {
    printf '%s\n' "$1"
    if [[ ! -t 1 ]] && command -v notify-send >/dev/null; then
        notify-send 'Breakwater' "$1" || true
    fi
}

finish() {
    local result=$?
    if [[ -n $temp ]]; then
        rm -f -- "$temp/engine.zip" "$temp/godot"
        rmdir -- "$temp" || true
    fi
    if (( result )); then
        message "Setup failed. Check $install_dir/setup.log and build.log, then retry."
    fi
}

compatible() {
    [[ -x $1 ]] && [[ $("$1" --version 2>/dev/null) == 4.5.1.stable.official.* ]]
}

install_engine() {
    if compatible "$engine"; then return; fi
    temp=$(mktemp -d "$install_dir/setup.XXXXXXXX")
    local candidate asset checksum
    for candidate in "${BREAKWATER_GODOT:-}" "$(command -v godot || true)" "$(command -v godot4 || true)"; do
        if compatible "$candidate"; then
            message 'Reusing Godot 4.5.1 Standard.'
            cp -- "$candidate" "$temp/godot"
            break
        fi
    done
    if [[ ! -f $temp/godot ]]; then
        case "$(uname -m)" in
            x86_64) asset=Godot_v4.5.1-stable_linux.x86_64
                checksum=02ec53d1cc7dbb9cc6355393c61b9ab43d1244751a124f10248a4802830788cd ;;
            aarch64|arm64) asset=Godot_v4.5.1-stable_linux.arm64
                checksum=4a2c6bd5066aca9d207c75f540645e29272b129f2cf321d8ba30d922af11b00f ;;
            *) message 'Supply a compatible Godot 4.5.1 Standard binary via BREAKWATER_GODOT.'; exit 1 ;;
        esac
        message 'Downloading Godot 4.5.1 Standard for Linux (about 66 MB, once)...'
        local url="https://github.com/godotengine/godot-builds/releases/download/4.5.1-stable/$asset.zip"
        if command -v curl >/dev/null; then
            curl --fail --location --proto '=https' --retry 2 --max-time 300 -o "$temp/engine.zip" "$url"
        elif command -v wget >/dev/null; then
            wget --https-only --tries=3 -O "$temp/engine.zip" "$url"
        else
            python3 -c 'import sys, urllib.request; urllib.request.urlretrieve(sys.argv[1], sys.argv[2])' "$url" "$temp/engine.zip"
        fi
        if [[ $(sha256sum < "$temp/engine.zip") != "$checksum "* ]]; then
            message 'Godot download failed verification.'
            exit 1
        fi
        if command -v unzip >/dev/null; then
            unzip -p "$temp/engine.zip" "$asset" > "$temp/godot"
        elif command -v bsdtar >/dev/null; then
            bsdtar -xOf "$temp/engine.zip" "$asset" > "$temp/godot"
        else
            python3 -m zipfile -e "$temp/engine.zip" "$temp"
            mv -- "$temp/$asset" "$temp/godot"
        fi
    fi
    chmod 755 "$temp/godot"
    if ! compatible "$temp/godot"; then
        message 'Godot 4.5.1 cannot run on this system. Check your architecture and system libraries.'
        exit 1
    fi
    mv -f -- "$temp/godot" "$engine"
}

# Escape Exec arguments for both the desktop entry and command line parsers.
desktop_arg() {
    local arg=${1//\\/\\\\}
    arg=${arg//\"/\\\"}
    arg=${arg//\$/\\\$}
    arg=${arg//\`/\\\`}
    arg=${arg//%/%%}
    printf '"%s"' "${arg//\\/\\\\}"
}

mkdir -p -- "$install_dir" "$apps"
trap finish EXIT
exec 2> >(tee "$install_dir/setup.log" >&2)
install_engine
cp -- "$source_dir/launcher/launch.gd" "$source_dir/mark.svg" "$install_dir/"
printf '%s\n' "$source_dir" > "$install_dir/source.txt"
message 'Preparing Breakwater. The first build can take a minute...'
"$engine" --headless --path "$install_dir" --script launch.gd -- --setup "$@"
cat > "$apps/breakwater.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Breakwater
Comment=Build and play the latest local version of Breakwater
Exec=$(desktop_arg "$engine") --headless --path $(desktop_arg "$install_dir") --script launch.gd
Icon=${install_dir//\\/\\\\}/mark.svg
Terminal=false
Categories=Game;StrategyGame;
EOF
message 'Breakwater is ready in your application menu.'
