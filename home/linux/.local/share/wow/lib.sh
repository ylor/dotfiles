# shellcheck disable=SC2034
# Shared helpers for the wow commands. Sourced, not run.

check=0
forever=

usage() {
    printf '%s\n' \
        'Usage: wow [play] [--forever-dir PATH]             Update addons, then launch through Battle.net' \
        '       wow up [--check] [--forever-dir PATH]      Install or update addons (--check previews)' \
        '       wow add [--forever-dir PATH]               Install an addon from a CurseForge URL' \
        '       wow ls [--forever-dir PATH]                List installed addons (alias: wow rm)' \
        '       wow rm [--forever-dir PATH]                Select an installed addon to remove' \
        '       wow toons [--forever-dir PATH]             List characters, copy to clipboard' \
        'After addons, run /reload in game to load updates. Addon settings are preserved.'
}

fail() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

# Keep a whole menu on one alternate screen, including its inline Gum prompts.
# Send terminal controls to stderr so captured selections stay clean.
fullscreen() (
    if [ -t 2 ] && tput smcup >&2 2>/dev/null; then
        trap 'tput rmcup >&2' EXIT
        tput home >&2
    fi
    "$@"
)

# Parses the flags every command shares. Sets $check and $forever.
parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --check)
                [ "${0##*/}" = up ] || fail '--check only applies to wow up'
                check=1
                ;;
            --forever-dir)
                [ "$#" -ge 2 ] || fail '--forever-dir needs a path'
                forever=$2
                shift
                ;;
            -h | --help)
                usage
                exit 0
                ;;
            *)
                usage >&2
                exit 2
                ;;
        esac
        shift
    done
}

# Sets $forever to the game's _forever_ folder unless --forever-dir gave it.
find_forever() {
    [ -z "$forever" ] || return 0
    found=
    for game in "$HOME"/Games/*/drive_c/Program\ Files*/World\ of\ Warcraft/_forever_ \
        "$HOME"/.wine/drive_c/Program\ Files*/World\ of\ Warcraft/_forever_; do
        [ -d "$game" ] || continue
        found="$found$game
"
        forever=$game
    done
    [ -n "$forever" ] || fail 'No Forever install found; use --forever-dir'
    if [ "$(printf '%s' "$found" | wc -l)" -gt 1 ]; then
        printf '%s' "$found" >&2
        fail 'Multiple Forever installs found; use --forever-dir with one of the above'
    fi
}

# The manifest is symlinked into the dotfiles. Replace the target, not the link.
init_addons() {
    parse_args "$@"
    find_forever
    addons_dir=$forever/Interface/AddOns
    manifest=$(readlink -f "$here/addons.json")
    manifest_rows "$manifest" >/dev/null || fail "Invalid addon manifest: $manifest"
}

addon_paths() {
    dir=$addons_dir/$1
    folders_file=$dir/.wow-addons-folders
    url_file=$dir/.wow-addons-url
    toc=$dir/${1}_Camelot.toc
    [ -f "$toc" ] || toc=$dir/$1.toc
}

# A recorded folder must belong to this addon, not a linked or separately
# managed installation. Used for obsolete folders as well as full removals.
owns_folder() {
    case "$3" in
        '' | . | .. | */*) return 1 ;;
        "$2"*) ;;
        *) return 1 ;;
    esac
    [ ! -L "$addons_dir/$3" ] || return 1
    [ "$3" = "$1" ] || { [ ! -e "$addons_dir/$3/.wow-addons-folders" ] && ! tracked "$3"; }
}

# Validate once before starting any jobs. The optional GitHub field goes last
# because shell read collapses consecutive tabs.
manifest_rows() {
    jq -sr --arg name "${2:-}" --arg id "${3:-}" '
        if length != 1 or (.[0] | type != "array") then error("Expected one addon array") end |
        .[0] |
        if length != (unique_by(.name) | length) then error("Duplicate addon name") end |
        .[] | . as $entry |
        if (.name | test("^[A-Za-z0-9_!][A-Za-z0-9_!+-]*\\z")) and
           (.prefix == null or (.prefix != "" and (.name | startswith($entry.prefix)))) and
           (.github == null or (.github | test("^[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+\\z"))) and
           ([.enabled, .local] | all(. == null or type == "boolean"))
        then . else error("Invalid addon fields: \(.)") end |
        (if .local == true and .curseforge == null then "local"
         elif .local != true and (.curseforge | type == "number" and . > 0 and . == floor)
         then .curseforge else error("Invalid source for \(.name)") end) as $source |
        select(($name == "" and $id == "" and .enabled != false) or
               .name == $name or ($source | tostring) == $id) |
        [.name, $source, (.prefix // .name), .github] | @tsv
    ' "$1"
}

# Look up by folder (rm) or project ID (add).
lookup_addon() {
    read -r addon project prefix repo <<EOF
$(manifest_rows "$manifest" "$@")
EOF
    [ -n "$addon" ]
}

tracked() {
    jq -e --arg name "$1" 'any(.name == $name)' "$manifest" >/dev/null
}

# Usage: update_manifest ACTION JQ_ARGS... Validate the proposed change first.
# The subshell owns the temporary file and publishes it only if ACTION succeeds.
update_manifest() (
    action=$1
    shift
    candidate=$(mktemp "$manifest.XXXXXX")
    trap 'rm -f "$candidate"' EXIT
    jq --arg name "$addon" "$@" "$manifest" >"$candidate"
    manifest_rows "$candidate" >/dev/null
    chmod --reference="$manifest" "$candidate"
    "$action"
    mv "$candidate" "$manifest"
)
