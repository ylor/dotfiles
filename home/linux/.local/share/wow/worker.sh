# One wow up job. xargs passes the check flag and one validated manifest row.
set -eu
here=$(dirname "$0")
# shellcheck source=install.sh
. "$here/install.sh"
check=$1
read -r addon project prefix repo <<EOF
$2
EOF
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

if [ "$project" != local ]; then
    install_addon
    exit 0
fi

src=${XDG_DATA_HOME:-$HOME/.local/share}/wow-addons/$addon
dest=$addons_dir/$addon
declares_interface "$src/$addon.toc" || fail "$addon: expected Interface $interface"
[ ! -L "$dest" ] || fail "Refusing to sync into symlink: $dest"
# Follow symlinks into the dotfiles. Use the same comparison for checks and syncs.
set -- -aLc --delete --itemize-changes
[ "$check" -eq 0 ] || set -- "$@" --dry-run
changes=$(rsync "$@" -- "$src/" "$dest/")
if [ -z "$changes" ]; then
    status ok "$(toc_field "$src/$addon.toc" Version)"
elif [ "$check" -eq 1 ]; then
    status available changed
else
    status updated copied
fi
