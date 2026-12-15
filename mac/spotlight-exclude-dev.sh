#!/bin/bash
# Spotlight has no pattern exclusions, so each path goes into its Privacy list.
# usage: sudo ./spotlight-exclude-dev.sh [roots|node_modules]
#   roots         exclude every top-level home folder that holds a node_modules (default, also covers new worktrees)
#   node_modules  exclude each node_modules folder that exists now
set -euo pipefail

mode="${1:-roots}"
plist="/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist"
keep_indexed="Library|Documents|Desktop|Downloads|Pictures|Movies|Music|Applications|Public"

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo"; exit 1; }
[ -r "$plist" ] || { echo "Cannot read $plist. Give your terminal Full Disk Access, then try again."; exit 1; }

user_home=$(dscl . -read "/Users/${SUDO_USER:?run with sudo, not as root}" NFSHomeDirectory | awk '{print $2}')
fd_bin=$(command -v fd || echo /opt/homebrew/bin/fd)

node_modules_dirs=$("$fd_bin" -H -I -t d '^node_modules$' "$user_home" --prune -E Library -E .Trash 2>/dev/null | sed 's|/$||')

case "$mode" in
  roots)
    paths=$(echo "$node_modules_dirs" | sed "s|^$user_home/||" | cut -d/ -f1 | sort -u \
      | /usr/bin/grep -vxE "$keep_indexed" | sed "s|^|$user_home/|") ;;
  node_modules)
    paths="$node_modules_dirs" ;;
  *) echo "Usage: sudo $0 [roots|node_modules]"; exit 1 ;;
esac

/usr/libexec/PlistBuddy -c "Print :Exclusions" "$plist" >/dev/null 2>&1 \
  || /usr/libexec/PlistBuddy -c "Add :Exclusions array" "$plist"
existing=$(/usr/libexec/PlistBuddy -c "Print :Exclusions" "$plist" | sed 's/^ *//')

added=0
while IFS= read -r p; do
  [ -n "$p" ] || continue
  echo "$existing" | /usr/bin/grep -qxF "$p" && continue
  /usr/libexec/PlistBuddy -c "Add :Exclusions: string $p" "$plist"
  echo "excluded $p"
  added=$((added + 1))
done <<< "$paths"

killall mds 2>/dev/null || true
echo "Added $added exclusions ($mode). Spotlight restarted."
