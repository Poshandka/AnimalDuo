#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Apply the resource-free companion update to a new copy of an owned Mac app.
set -euo pipefail

fail() { print -u2 -- "AnimalDuo update: $*"; exit 1; }
update_dir="${0:A:h}"
payload_dir="$update_dir/payload"
[[ -f "$payload_dir/SHA256SUMS" ]] || fail "The update payload is missing. Extract the complete update ZIP first."
(cd "$payload_dir" && /usr/bin/shasum -a 256 -c SHA256SUMS) || fail "Payload checksum verification failed."

if (( $# > 0 )); then
    source_app="${1:A}"
else
    source_app=$(/usr/bin/osascript -e 'POSIX path of (choose file of type {"com.apple.application-bundle"} with prompt "Select your existing AnimalDuo Mac app (3.0.78-3.0.80)")') || exit 1
    source_app="${source_app:A}"
fi
source_info="$source_app/Contents/Info.plist"
[[ -d "$source_app" && -f "$source_info" ]] || fail "Select a complete Mac application bundle."
for relative_path in Contents Contents/Info.plist Contents/MacOS Contents/MacOS/dmhost Contents/Resources Contents/Resources/zh-Hans.lproj Contents/Resources/zh-Hans.lproj/RemoteCompanion.strings; do
    [[ ! -L "$source_app/$relative_path" ]] || fail "Update targets must be regular bundle paths, not symbolic links."
done
read_info() { /usr/libexec/PlistBuddy -c "Print :$1" "$source_info"; }
[[ "$(read_info CFBundleIdentifier)" == org.nxnative.01006f8002326000.lan ]] || fail "This update requires the AnimalDuo Mac LAN build."
[[ "$(read_info DMTitleID)" == 01006F8002326000 && "$(read_info CFBundleShortVersionString)" == 3.0.3 ]] || fail "The game resource version is incompatible."
source_build="$(read_info CFBundleVersion)"
case "$source_build" in
    3.0.78|3.0.79|3.0.80) ;;
    *) fail "Supported source app builds are 3.0.78, 3.0.79 and 3.0.80." ;;
esac
[[ -x "$source_app/Contents/MacOS/dmhost" && -x "$source_app/Contents/MacOS/nxnative" ]] || fail "The source application is incomplete."
/usr/bin/codesign --verify --deep --strict "$source_app" || fail "The source application's signature is invalid."

target_app="${source_app:h}/AnimalCrossing-3.0.81-zh-Hans-Mac-M2.app"
[[ ! -e "$target_app" ]] || fail "The 3.0.81 destination already exists; move it aside before retrying."
staging=$(/usr/bin/mktemp -d "${source_app:h}/.animalduo-3081.XXXXXX")
trap '/bin/rm -rf -- "$staging"' EXIT
staged_app="$staging/AnimalDuo.app"
print -- "Creating a new application; the original app and external saves are retained."
# APFS clones share immutable game resources. Other volumes use a normal copy.
if ! /bin/cp -cR "$source_app" "$staged_app" 2>/dev/null; then
    /bin/rm -rf -- "$staged_app"
    /usr/bin/ditto "$source_app" "$staged_app"
fi
/bin/cp "$payload_dir/dmhost" "$staged_app/Contents/MacOS/dmhost"
/bin/chmod 755 "$staged_app/Contents/MacOS/dmhost"
/bin/mkdir -p "$staged_app/Contents/Resources/zh-Hans.lproj"
/bin/cp "$payload_dir/RemoteCompanion.strings" "$staged_app/Contents/Resources/zh-Hans.lproj/RemoteCompanion.strings"
/usr/libexec/PlistBuddy -c 'Set :CFBundleVersion 3.0.81' "$staged_app/Contents/Info.plist"
/usr/bin/codesign --force --sign - "$staged_app/Contents/MacOS/dmhost"
/usr/bin/codesign --force --sign - "$staged_app"
/usr/bin/codesign --verify --deep --strict "$staged_app"
/bin/mv -n "$staged_app" "$target_app"
[[ ! -e "$staged_app" ]] || fail "The destination appeared during the update; it was left unchanged."
print -- "Updated app: $target_app"
print -- "Quit the old game normally, then launch the new app. Saves and pairing use the same application identity."
if [[ "${ANIMALDUO_UPDATE_NO_UI:-0}" != 1 ]]; then /usr/bin/open -R "$target_app"; fi
