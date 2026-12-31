#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")"
[[ $(uname -s) == Darwin && $UID -ne 0 ]] || { echo '请在 macOS 下以普通用户双击安装'; exit 1; }
if ! xcrun --find clang >/dev/null 2>&1; then
    echo '请安装 Xcode Command Line Tools，完成后重新双击安装。'
    xcode-select --install || true
    exit 1
fi
idname=io.scluzlep.ShengLight
agent="$HOME/Library/LaunchAgents/$idname.plist"
app="$HOME/Applications/ShengLight.app"
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
if [[ -e "$app" || -L "$app" ]]; then
    if [[ -L "$app" || $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null) != "$idname" ]]; then
        echo "目标位置已有其他应用，停止安装"; exit 1
    fi
fi
tmp=$(mktemp -d "$HOME/Applications/.shenglight.XXXXXXXX")
bundle="$tmp/ShengLight.app"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
xcrun clang -Wall -O2 test.c -o "$tmp/test"
"$tmp/test"
xcrun clang -O2 -fobjc-arc -framework Cocoa -framework Carbon main.m -o "$bundle/Contents/MacOS/ShengLight"
cp Info.plist "$bundle/Contents/"
cp LICENSE "$bundle/Contents/Resources/"
codesign --force --sign - "$bundle"
codesign --verify --strict --verbose=2 "$bundle"
echo '需要管理员权限检查背光接口，并为本账户添加仅限键盘亮度的 sudoers 规则。'
key=kern.unixnu_kb_backlight
sudo /usr/sbin/sysctl -n "$key" || { echo '当前内核无法读取键盘背光，安装已停止'; exit 1; }
rule="/private/etc/sudoers.d/shenglight-$UID"
if sudo test -e "$rule" && ! sudo grep -qx '# ShengLight managed v1' "$rule"; then
    echo "已有其他同名规则，停止安装"; exit 1
fi
{
    echo '# ShengLight managed v1'
    printf '#%s ALL=(root) NOPASSWD: /usr/sbin/sysctl -n kern.unixnu_kb_backlight\n' "$UID"
    for ((i=0;i<=100;i++)); do
        printf '#%s ALL=(root) NOPASSWD: /usr/sbin/sysctl -w kern.unixnu_kb_backlight\\=%d\n' "$UID" "$i"
    done
} > "$tmp/rules"
sudo /usr/sbin/visudo -cf "$tmp/rules"
sudo /usr/bin/install -o root -g wheel -m 0440 "$tmp/rules" "$rule"
if ! level=$(sudo -n -k /usr/sbin/sysctl -n "$key") || ! [[ "$level" =~ ^([0-9]|[1-9][0-9]|100)$ ]] || ! sudo -n -k /usr/sbin/sysctl -w "$key=$level" >/dev/null; then
    sudo rm -f "$rule"
    echo '本机未加载 sudoers.d 规则，已撤销。'; exit 1
fi
plutil -create xml1 "$tmp/agent.plist"
plutil -insert Label -string "$idname" "$tmp/agent.plist"
plutil -insert ProgramArguments -json '[]' "$tmp/agent.plist"
plutil -insert ProgramArguments.0 -string "$app/Contents/MacOS/ShengLight" "$tmp/agent.plist"
plutil -insert RunAtLoad -bool YES "$tmp/agent.plist"
plutil -lint "$tmp/agent.plist"
if [[ -f "$agent" ]]; then cp "$agent" "$tmp/old.plist"; fi
launchctl bootout "gui/$UID/$idname" 2>/dev/null || true
backup="$HOME/Applications/.ShengLight-previous-$$.app"
if [[ -e "$backup" || -L "$backup" ]]; then exit 1; fi
if [[ -d "$app" ]]; then mv "$app" "$backup"; fi
if ! mv "$bundle" "$app" || ! cp "$tmp/agent.plist" "$agent" || ! launchctl bootstrap "gui/$UID" "$agent"; then
    echo "启动失败，正在恢复之前的应用和登录项"
    if [[ -d "$app" ]]; then mv "$app" "$tmp/failed.app"; fi
    if [[ -d "$backup" ]]; then mv "$backup" "$app"; fi
    if [[ -f "$tmp/old.plist" ]]; then
        cp "$tmp/old.plist" "$agent"
        launchctl bootstrap "gui/$UID" "$agent" || true
    else
        rm -f "$agent"
    fi
    exit 1
fi
if [[ -d "$backup" ]]; then rm -rf "$backup"; fi
echo '已启动 ShengLight，请点击菜单栏的键盘图标。'
/usr/sbin/sysctl -n kern.unixnu_als_diag 2>/dev/null | head -n 1 || echo '未检测到光感接口，可用手动模式。'
