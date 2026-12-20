# One wow up job. xargs passes the dry-run flag and one validated manifest row.
set -eu
here=$(dirname "$0")
# shellcheck source=lib.sh
. "$here/lib.sh"
# up shows these errors beside the addon's name, so they need no prefix.
prog=
check=$1
read_row "$2"
tmp=$tmp/$addon
mkdir "$tmp"
exec 2>"$tmp/log"

status() {
    if [ "$1" = busy ]; then
        printf '%s %s\n' "$addon" "$2" >"$tmp/busy"
    else
        printf '%s %s\n' "$1" "$2" >"$tmp/result"
    fi
}
# An empty result marks a failed job as finished for the spinner.
trap 'rm -f "$tmp/busy"; touch "$tmp/result"' EXIT
# Busy from the start, so the spinner can name this addon while it is checked.
status busy Checking

if [ "$project" != local ]; then
    install_addon
    exit 0
fi

src=$here/addons/$addon
dest=$addons_dir/$addon
declares_interface "$src/$addon.toc" || fail "$addon: expected Interface $interface"
[ ! -L "$dest" ] || fail "Refusing to sync into symlink: $dest"
fresh=0
[ -d "$dest" ] || fresh=1
# Follow symlinks into the dotfiles. Compare contents, not folder times, which relinking resets.
# Use the same comparison for checks and syncs.
set -- -aLcO --delete --itemize-changes
[ "$check" -eq 0 ] || set -- "$@" --dry-run
changes=$(rsync "$@" -- "$src/" "$dest/")
version=$(toc_field "$src/$addon.toc" Version)
version=${version:-unversioned}
if [ -z "$changes" ]; then
    status ok "$version"
elif [ "$fresh" -eq 1 ]; then
    status new "$version"
elif [ "$check" -eq 1 ]; then
    status updated 'files changed'
else
    status updated 'files synced'
fi
