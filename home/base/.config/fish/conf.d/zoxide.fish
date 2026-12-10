command -q zoxide || return

# Defines z (jump) and zi (interactive), with zoxide's own completions.
zoxide init fish | source

# Drop fish's bundled autojump completion for j, before --wraps adds z's.
complete --erase --command j

# Show where a fuzzy jump landed; `j`, `j -` and `j <dir>` stay quiet like cd.
function j --wraps z --description 'Jump to a directory with zoxide'
    set -l args $argv
    test "$args[1]" = -- && set --erase args[1]
    if not set --query args[1]; or test "$args" = -; or begin
            not set --query args[2]; and path is --type=dir -- $args[1]
        end
        z $argv
    else
        z $argv || return
        set -l dir (string replace --regex -- '^'(string escape --style=regex $HOME)'(?=/|$)' '~' $PWD)
        echo (set_color normal)✓(set_color --bold) $dir(set_color normal)
    end
end

alias h=j
alias ji=zi

# Experimental: cd falls back to a zoxide jump. Interactive only, so a
# mistyped path in a script fails instead of jumping somewhere else.
if status is-interactive
    complete --erase --command cd
    alias cd=j
    alias cdi=zi
end
