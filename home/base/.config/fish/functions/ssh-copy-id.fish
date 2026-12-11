function ssh-copy-id --description 'ssh-copy-id, prompting for which public keys to copy'
    # Pass through untouched when keys were chosen explicitly, help was
    # requested, or there's no one to prompt.
    if string match -qr -- '^-(i.*|h|\?)$' $argv; or not status is-interactive; or not isatty stdin
        command ssh-copy-id $argv
        return
    end

    # Agent keys, then keys on disk that aren't already listed: a key in both
    # keeps the agent's name (a 1Password item title) over a file name.
    set -l records
    set -l agent_keys (ssh-add -L)
    and set -a records (__ssh_copy_id_record Agent Untitled $agent_keys)
    or printf '%s\n' $agent_keys >&2
    for file in ~/.ssh/*.pub
        for line in (cat $file)
            string match -q -- "* $(string split -f2 ' ' -- $line)*" $records
            or set -a records (__ssh_copy_id_record Local (path basename -E $file) $line)
        end
    end

    if not set -q records[1]
        echo "ssh-copy-id: no public keys in ~/.ssh or the agent" >&2
        return 1
    end

    # Pad with the headings so they line up with the rows.
    set records (printf '%s\n' $records | sort -f)
    set -l name (string pad -r -- Name (string split -f1 \t -- $records))
    set -l type (string pad -r -- Type (string split -f2 \t -- $records))
    set -l source (string split -f3 \t -- $records)
    set -l line (string split -f4 \t -- $records)

    set -l off (set_color normal)
    set -l heading "    $(set_color --bold)$name[1]  $type[1]  Source$off"
    set -e name[1] type[1]

    set -l options
    for i in (seq (count $records))
        set -a options "$name[$i]  $(set_color brblack)$type[$i]  $source[$i]$off"\t$line[$i]
    end

    # The 4-space indent lines the headings up with gum's default "> " cursor and
    # "• " marks; gum can't align header text with its rows by itself.
    set -l selected (gum choose --no-limit --label-delimiter \t \
        --header $heading \
        -- $options)
    or return

    # -f: the temp file has no private key beside it. It also skips ssh-copy-id's
    # already-installed check, so re-copying a key duplicates it on the host.
    command ssh-copy-id -f -i (printf '%s\n' $selected | psub -f -s .pub) $argv
end

# Key lines -> "name<TAB>type<TAB>source<TAB>line"; unnamed keys get $untitled,
# types lose ssh-/@openssh.com.
function __ssh_copy_id_record --argument-names source untitled
    for line in $argv[3..]
        set -l field (string split -m2 ' ' -- $line)
        set -q field[3]; or set field[3] $untitled
        printf '%s\t%s\t%s\t%s\n' $field[3] (string replace -ra -- '^ssh-|@openssh\.com$' '' $field[1]) $source $line
    end
end
