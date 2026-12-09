function ssh-copy-id --description 'ssh-copy-id, prompting for which public keys to copy'
    # Pass through untouched when keys were chosen explicitly, help was
    # requested, or there's no one to prompt.
    if contains -- -i $argv; or string match -qr -- '^-(i.+|h|\?)$' $argv; or not status is-interactive; or not isatty stdin
        command ssh-copy-id $argv
        return
    end

    set -l keys ~/.ssh/*.pub
    if test (count $keys) -le 1
        command ssh-copy-id $argv
        return
    end

    set -l selected (gum choose --no-limit --header "Keys to copy:" -- $keys)
    or return 1
    test -n "$selected"; or return 1

    for key in $selected
        command ssh-copy-id -i $key $argv; or return
    end
end
