# The commands read what this sets (SC2034) and set $here before sourcing it (SC2154).
# shellcheck disable=SC2034,SC2154
# Shared helpers for the wow commands, including addon installation. Sourced, not run.

prog="wow ${0##*/}"
forever=
arg=
# Each command sets these before parsing: its synopsis and description for
# --help, extra option lines and its argument's name.
synopsis=
about=
options=
arg_name=

# A command with options of its own redefines this to handle them,
# returning 1 for any it doesn't know.
opt() { return 1; }

usage() {
    printf 'Usage: wow %s\n\n%s\n\nOptions:\n' "$synopsis" "$about"
    [ -z "$options" ] || printf '%s\n' "$options"
    printf '%s\n' \
        '  --forever-dir PATH   Use this Forever install (default: auto-detect)' \
        '  -h, --help           Show this help'
}

fail() {
    printf '%s%s\n' "${prog:+$prog: }" "$*" >&2
    exit 1
}

usage_error() {
    printf '%s: %s\nRun '"'"'%s --help'"'"' for usage.\n' "$prog" "$*" "$prog" >&2
    exit 2
}

# Gum draws on the terminal, so it needs one even when stdout is piped.
need_prompt() {
    if ! [ -t 2 ] || ! (: </dev/tty) 2>/dev/null; then
        usage_error "$1"
    fi
    command -v gum >/dev/null || fail 'Required command not found: gum'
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

# Parses the options every command shares, and passes the rest to opt.
# Sets $forever and $arg.
parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --forever-dir)
                [ "$#" -ge 2 ] || usage_error '--forever-dir needs a path'
                forever=$2
                shift
                ;;
            --forever-dir=*) forever=${1#*=} ;;
            -h | --help)
                usage
                exit 0
                ;;
            -*) opt "$1" || usage_error "Unknown option: $1" ;;
            *)
                [ -n "$arg_name" ] || usage_error "Unexpected argument: $1"
                [ -z "$arg" ] || usage_error "Only one $arg_name can be given"
                arg=$1
                ;;
        esac
        shift
    done
}

# Sets $forever to the game's _forever_ folder unless --forever-dir gave it.
find_forever() {
    if [ -n "$forever" ]; then
        [ -d "$forever" ] || fail "No Forever install at $forever"
        return 0
    fi
    set --
    for game in "$HOME"/Games/*/drive_c/Program\ Files*/World\ of\ Warcraft/_forever_ \
        "$HOME"/.wine/drive_c/Program\ Files*/World\ of\ Warcraft/_forever_; do
        [ ! -d "$game" ] || set -- "$@" "$game"
    done
    [ "$#" -gt 0 ] || fail 'No Forever install found; use --forever-dir'
    if [ "$#" -gt 1 ]; then
        printf '%s\n' "$@" >&2
        fail 'Multiple Forever installs found; use --forever-dir with one of the above'
    fi
    forever=$1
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

# Split one manifest row into $addon, $project, $prefix and $repo.
read_row() {
    read -r addon project prefix repo <<EOF
$1
EOF
}

# Look up by folder (rm) or project ID (add).
lookup_addon() {
    read_row "$(manifest_rows "$manifest" "$@")"
    [ -n "$addon" ]
}

term_lines() {
    tput lines 2>/dev/null || echo 24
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

# TOCs may have a UTF-8 BOM and Windows line endings.
toc_field() {
    awk -v key="## $2:" '
        NR == 1 { sub(/^\357\273\277/, "") }
        index($0, key) == 1 {
            sub(/\r$/, ""); sub(/^[^:]*:[[:space:]]*/, ""); print; exit
        }
    ' "$1"
}

# Show each installation once. A module belongs to the addon that recorded
# it, even when it has a TOC of its own.
installed_addons() {
    names=$(jq -r '.[].name' "$manifest")
    set --
    {
        for path in "$addons_dir"/*; do
            [ -d "$path" ] && [ ! -L "$path" ] || continue
            addon_paths "${path##*/}"
            [ -f "$toc" ] || continue
            printf '+%s\n' "${path##*/}"
            [ -f "$folders_file" ] && [ ! -L "$folders_file" ] || continue
            case "
$names
" in
                *"
${path##*/}
"*) set -- "$@" "$folders_file" ;;
            esac
        done
        # The record sits in the main folder, so its parent names the main addon.
        [ "$#" -eq 0 ] ||
            awk '{ n = split(FILENAME, part, "/"); if ($0 != part[n - 1]) print "-" $0 }' "$@"
    } | awk '
        { name = substr($0, 2) }
        /^-/ { module[name] = 1; next }
        { installed[name] = 1 }
        END { for (name in installed) if (!module[name]) print name }
    ' | sort -f
}

# Release lookup and installation, used by wow add and wow up.
# shellcheck source=/dev/null
[ ! -f "$here/.env" ] || . "$here/.env"
check=0
game_version=1.60.1
interface=16001
init_install() {
    init_addons "$@"
    for tool in curl unzip; do
        command -v "$tool" >/dev/null || fail "Required command not found: $tool"
    done
    # Keep staging on the game's filesystem so moving voice packs is a rename.
    mkdir -p "$addons_dir"
    tmp=$(mktemp -d "$addons_dir/../.wow.XXXXXX")
}

fetch() {
    curl --fail --silent --show-error --location --retry 2 --compressed \
        --connect-timeout 3 --speed-limit 1024 --speed-time 60 "$@"
}

# Pass the key on stdin, not in the process list.
curseforge() {
    printf 'x-api-key: %s\n' "$CURSEFORGE_TOKEN" |
        fetch "https://api.curseforge.com/v1/mods/$1" --header @- -o "$tmp/release.json"
}

# Print the newest stable Forever release as "ID URL". Some projects omit
# downloadUrl, so construct the CDN path from the file ID.
latest_release() {
    jq -er --arg ver "$game_version" '
        [.data[]?, .files[]?] |
        map(select((.releaseType == 1 or .type == "release") and
                   any((.gameVersions // .versions)[]; startswith($ver)))) |
        max_by(.id) // error("No release for \($ver)") |
        "\(.id) https://mediafilez.forgecdn.net/files/\(.id / 1000 | floor)/\(.id % 1000)/\(.fileName // .name)"
    ' "$tmp/release.json"
}

find_release() {
    if [ -n "${CURSEFORGE_TOKEN:-}" ]; then
        curseforge "$1/files?gameVersion=$game_version&pageSize=50" && latest_release && return
        printf 'CurseForge API failed; trying cfwidget\n' >&2
    fi
    fetch "https://api.cfwidget.com/$1" -o "$tmp/release.json" && latest_release && return
    [ -n "${2:-}" ] || return 1
    printf 'cfwidget failed; trying GitHub\n' >&2
    base=https://github.com/$2/releases/latest/download
    fetch "$base/release.json" -o "$tmp/release.json" &&
        jq -er --arg base "$base" '
            first(.releases[] | select(any(.metadata[]; .flavor == "forever"))) |
            "\(.version) \($base)/\(.filename)"
        ' "$tmp/release.json"
}

declares_interface() {
    toc_field "$1" Interface | grep -Eq "(^|[^0-9])$interface([^0-9]|\$)"
}

download() {
    status busy "Downloading ${url##*/}"
    fetch "$url" -o "$tmp/addon.zip"
    unzip -Z1 "$tmp/addon.zip" >"$tmp/files"
}

# One install path for existing and newly discovered addons. For a new
# project wow add already downloaded the archive to discover its main TOC.
install_addon() {
    addon_paths "$addon"
    [ ! -L "$dir" ] && [ ! -L "$folders_file" ] && [ ! -L "$url_file" ] ||
        fail "$addon: linked addon or installation record"
    installed=new
    if [ -f "$toc" ]; then
        installed=$(toc_field "$toc" Version)
        installed=${installed:-unversioned}
    fi
    if [ ! -f "$tmp/files" ]; then
        release=$(find_release "$project" "$repo")
        url=${release#* }
        if [ "$installed" != new ] && grep -Fxq -- "$url" "$url_file" 2>/dev/null; then
            status ok "$installed"
            return
        fi
        if [ "$check" -eq 1 ]; then
            if [ "$installed" = new ]; then
                status new "${url##*/}"
            else
                status updated "$installed → ${url##*/}"
            fi
            return
        fi
        download
    fi

    # Every folder must share the expected prefix. Omit debug and non-English
    # locale packs from the ownership record and from the installation.
    awk -F/ -v prefix="$prefix" '
        /^\// || /\\/ || /(^|\/)\.\.(\/|$)/ || index($0, prefix) != 1 { exit 1 }
        NF > 1 && $1 !~ /_Debug$/ && ($1 !~ /_[a-z][a-z][A-Z][A-Z]$/ || $1 ~ /_en(US|GB)$/) &&
            !seen[$1]++ { print $1 }
    ' "$tmp/files" >"$tmp/folders" || fail "$addon: unsafe archive paths"
    grep -Fxq -- "$addon" "$tmp/folders" || fail "$addon: no installable main folder"
    toc=$addon/${addon}_Camelot.toc
    grep -Fxq -- "$toc" "$tmp/files" || toc=$addon/$addon.toc
    unzip -p "$tmp/addon.zip" "$toc" >"$tmp/addon.toc" 2>/dev/null || fail "$toc not in archive"
    declares_interface "$tmp/addon.toc" || fail "$addon: release does not declare Interface $interface support"
    latest=$(toc_field "$tmp/addon.toc" Version)
    latest=${latest:-file ${release%% *}}

    if [ "$installed" != "$latest" ]; then
        status busy "Installing $latest"
        unpack
    fi
    rm -f "$tmp/addon.zip"
    mv "$tmp/folders" "$folders_file"
    printf '%s\n' "$url" >"$url_file"
    case "$installed" in
        "$latest") status ok "$latest" ;;
        new) status new "$latest" ;;
        *) status updated "$installed → $latest" ;;
    esac
}

unpack() {
    unzip -q "$tmp/addon.zip" -d "$tmp/staging"
    # Battle.net refuses to update the game if addon files are read-only.
    chmod -R u+rwX,go+rX "$tmp/staging"
    [ -z "$(find "$tmp/staging" -type l -print -quit)" ] || fail "$addon: symlink in archive"
    # Check all destinations before removing anything. Save the old record
    # because replacing the main folder also replaces its metadata.
    LC_ALL=C sort -u -o "$tmp/folders" "$tmp/folders"
    : >"$tmp/old"
    [ ! -f "$folders_file" ] || LC_ALL=C sort -u "$folders_file" >"$tmp/old"
    LC_ALL=C comm -23 "$tmp/old" "$tmp/folders" >"$tmp/obsolete"
    for path in "$tmp/staging"/*/; do
        path=${path%/}
        name=${path##*/}
        owns_folder "$addon" "$prefix" "$name" || fail "Cannot replace folder: $name"
        if [ "$name" != "$addon" ] && [ -e "$addons_dir/$name" ]; then
            grep -Fxq -- "$name" "$tmp/old" || fail "Folder already in use: $name"
        fi
    done
    for path in "$tmp/staging"/*/; do
        path=${path%/}
        name=${path##*/}
        rm -rf "${addons_dir:?}/$name"
        ! grep -Fxq -- "$name" "$tmp/folders" || mv "$path" "$addons_dir/"
    done
    while IFS= read -r name; do
        owns_folder "$addon" "$prefix" "$name" || continue
        rm -rf "${addons_dir:?}/$name"
    done <"$tmp/obsolete"
}
