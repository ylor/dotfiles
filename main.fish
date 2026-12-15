#!/usr/bin/env fish
# Configure the system and manage linked files.
# Layer scripts in setup/<layer>/*.fish run in this process and can use the functions below.
# Each runs until it first succeeds, then never again until `dfs reset`.

# Use this checkout, not whatever DOTFILES the shell inherited.
set -gx DOTFILES (path resolve (status dirname))
set -g dfs_state $HOME/.local/state/dotfiles
set -g dfs_done $dfs_state/done
set -g dfs_layers base (string lower (uname -s))
test $dfs_layers[2] = linux; and test -r /etc/os-release
and set -a dfs_layers (string match --groups-only --regex '^ID="?([^"]+)' </etc/os-release)

function dfs-success
    printf '[OK] %s\n' (string lower -- "$argv")
end

function dfs-failure
    printf '[ERR] %s\n' (string lower -- "$argv") >&2
end

function dfs-art
    string collect --no-trim-newlines <$DOTFILES/art.txt
end

function dfs-help
    dfs-art
    printf '%s\n' '' 'Usage: dfs [-h] [-v] [apply|reset|link|layers|help]' '' \
        '  -v      Print script paths during setup' '' \
        '  apply   Configure system, then link (default)' \
        '  reset   Forget finished scripts, then apply' \
        '  link    Update managed symlinks' \
        '  layers  List layers in application order'
end

function dfs-layers
    printf '%s\n' $dfs_layers
end

function dfs-link
    # setup/<layer>/link/*.fish run before every link, e.g. to generate files in home/.
    for script in $DOTFILES/setup/$dfs_layers/link/*.fish
        dfs-source $script; or dfs-failure "Script failed: $script"
    end

    set fixed 0
    # One fd for every layer: each process costs milliseconds, and no two layers hold the same path.
    set homes (path filter -d $DOTFILES/home/$dfs_layers)
    set home_regex '^'(string escape --style=regex $DOTFILES)'/home/[^/]+/'
    set files (fd --hidden --absolute-path --type file --type symlink . $homes)
    set links $HOME/(string replace --regex -- $home_regex '' $files)
    # Builtins over whole lists: when every link already resolves to its file, nothing loops at all.
    set have (path resolve -- $links)
    set want (path resolve -- $files)
    if test "$have" != "$want"
        for i in (seq (count $links))
            test $have[$i] = $want[$i]; and continue
            command mkdir -p (path dirname $links[$i])
            command ln -sf $files[$i] $links[$i]
            set fixed (math $fixed + 1)
        end
    end

    # Links made by earlier runs, so ones whose file left home/ can be removed.
    set manifest $dfs_state/manifest
    test -d $dfs_state; or command mkdir -p $dfs_state

    set removed 0
    set links (path sort -u -- $links)
    set old
    test -r $manifest; and set old (string split \n <$manifest)
    # Unchanged since the last run: nothing can be stale, and nothing needs writing.
    if test "$old" != "$links"
        for link in $old
            contains -- $link $links; and continue
            # Only while it is still our link: not a real file, not another tool's link.
            string match -q "$DOTFILES/*" (readlink $link 2>/dev/null); or continue
            command rm $link
            set removed (math $removed + 1)

            # rmdir refuses folders that are not empty, so the walk up stops at the first one still in use.
            set dir (path dirname $link)
            while test $dir != $HOME; and command rmdir $dir 2>/dev/null
                set dir (path dirname $dir)
            end
        end
        printf '%s\n' $links >$manifest
    end

    set -l summary (count $links)
    test $fixed -gt 0; and set summary "$summary, +$fixed"
    test $removed -gt 0; and set summary "$summary, −$removed"
    dfs-success "Dotfiles ($summary)"
end

# One password prompt per run, and none unless something needs root. A background loop waits for a sudo
# in this session (from a layer script, or a tool it runs, like pacman under omarchy) without running sudo
# itself; from then on `sudo -n -v`, which never prompts, keeps the password fresh until the run ends.
function dfs-sudo-keepalive
    set -q dfs_sudo_keepalive; and return
    fish --no-config -c '
        while not pgrep -s 0 -x sudo >/dev/null
            kill -0 $argv[1]; or exit
            sleep 1
        end
        while kill -0 $argv[1]
            command sudo -n -v
            sleep 30
        end
    ' $fish_pid >/dev/null 2>&1 &
    set -g dfs_sudo_keepalive $last_pid
end

function dfs-stop-sudo-keepalive --on-event fish_exit
    set -q dfs_sudo_keepalive; and kill $dfs_sudo_keepalive 2>/dev/null
end

# A `return` in a sourced script leaves the calling function, so source layer scripts here to keep dfs-apply running its failure check.
function dfs-source
    source $argv[1]
end

function dfs-apply
    test -f $DOTFILES/.env; and source $DOTFILES/.env
    printf '\e[H\e[2J'
    dfs-art

    set -l failed
    for name in $dfs_layers
        for script in $DOTFILES/setup/$name/*.fish
            set -l done $dfs_done/$name/(path basename $script)
            set -l shown (string lower -- (string replace -- $HOME '~' $script))
            if test -e $done
                set -q dfs_verbose; and echo "[SKIP] $shown"
                continue
            end
            set -q dfs_verbose; and echo "[RUN] $shown"
            dfs-sudo-keepalive
            if dfs-source $script
                command mkdir -p (path dirname $done)
                command touch $done
            else
                set -a failed "$script (exit $status)"
            end
        end
    end

    # Link after the layers: a command that rewrites a config by replacing the file (e.g. the shell saving
    # shell.json after `omarchy plugin add --enable`) leaves a real file that ln -sf puts back.
    dfs-link

    printf '\n%sSEE YOU SPACE COWBOY%s\n\n' (set_color --bold) (set_color normal)

    if set -q failed[1]
        dfs-failure "Failed scripts:"
        printf '  %s\n' $failed
        return 1
    end
end

argparse h/help v/verbose -- $argv; or exit 2
set -q _flag_help; and set argv help
set -q _flag_verbose; and set -g dfs_verbose

switch "$argv"
    case '' apply
        dfs-apply
    case reset
        command rm -rf $dfs_done
        dfs-apply
    case layers link help
        dfs-$argv
    case '*'
        dfs-failure "Unknown command: $argv"
        dfs-help
        exit 2
end
