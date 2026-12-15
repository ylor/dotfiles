# Release lookup and installation shared by wow add and wow up.
# shellcheck source=lib.sh
. "$here/lib.sh"
# shellcheck source=/dev/null
[ ! -f "$here/.env" ] || . "$here/.env"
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

# TOCs may have a UTF-8 BOM and Windows line endings.
toc_field() {
    awk -v key="## $2:" '
        NR == 1 { sub(/^\357\273\277/, "") }
        index($0, key) == 1 {
            sub(/\r$/, ""); sub(/^[^:]*:[[:space:]]*/, ""); print; exit
        }
    ' "$1"
}

declares_interface() {
    toc_field "$1" Interface | grep -Eq "(^|[^0-9])$interface([^0-9]|\$)"
}

download() {
    status busy "downloading ${url##*/}"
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
            status available "$installed -> ${url##*/}"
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
        status busy "installing $latest"
        unpack
    fi
    rm -f "$tmp/addon.zip"
    mv "$tmp/folders" "$folders_file"
    printf '%s\n' "$url" >"$url_file"
    case "$installed" in
        "$latest") status ok "$latest" ;;
        new) status new "$latest" ;;
        *) status updated "$installed -> $latest" ;;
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
