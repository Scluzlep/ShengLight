#!/bin/bash
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
[[ $(uname -s) == Darwin && $UID -ne 0 ]] || exit 1
idname=io.scluzlep.ShengLight
rule="/private/etc/sudoers.d/shenglight-$UID"
if sudo grep -qx '# ShengLight managed v1' "$rule"; then sudo rm -f "$rule"; fi
launchctl bootout "gui/$UID/$idname" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$idname.plist"
app="$HOME/Applications/ShengLight.app"
if [[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null) == "$idname" ]]; then rm -rf "$app"; fi
defaults delete "$idname" 2>/dev/null || true
echo '已卸载，当前键盘亮度保持不变。'
