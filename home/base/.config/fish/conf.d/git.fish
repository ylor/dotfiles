status is-interactive && command -q git || return

function git
    set -l cmd $argv[1]
    set -l args $argv[2..]

    switch $cmd
        case b branch co checkout
            # A single branch name switches to it, creating it if needed.
            if test (count $args) -eq 1; and not string match -q -- '-*' $args
                command git switch $args 2>/dev/null; or command git switch -c $args
                return
            end
            contains $cmd b branch; and set cmd branch; or set cmd checkout
            command git $cmd $args

        case c clone
            set -l spec $args[1]
            if test -z "$spec"; or string match -q -- '-*' $spec
                command git clone $args
                return
            end

            # Anything without ':' is a GitHub "[owner/]repo" shorthand; try SSH, then HTTPS.
            set -l urls $spec
            if not string match -q -- '*:*' $spec
                string match -q -- '*/*' $spec; or set spec ylor/$spec
                set urls git@github.com:$spec.git https://github.com/$spec
            end

            set -l dir (path basename -- $urls[1] | string replace -r '\.git$' '')
            for url in $urls
                if command git clone $url $args[2..]
                    cd $dir
                    return
                end
            end
            return 1

        case lol
            set -l msg (curl -sf https://whatthecommit.com/index.txt); or begin
                echo "git lol: couldn't fetch a commit message." >&2
                return 1
            end
            command git add -A; and command git commit -qm "$msg"; and command git push

        case ssh
            set -l branch (command git branch --show-current 2>/dev/null)
            set -l remote (command git config branch.$branch.remote 2>/dev/null; or echo origin)
            set -l url (command git remote get-url $remote); or return

            if string match -qr '^(git@|ssh://)' -- $url
                echo "$remote already uses SSH: $url"
                return
            end

            set -l new (string replace -r '^https://([^/]+)/(.+?)(\.git)?/?$' 'git@$1:$2.git' -- $url); or begin
                echo "$remote is not an https remote: $url" >&2
                return 1
            end
            command git remote set-url $remote $new; and echo "Set $remote to: $new"

        case root
            set -l top (command git rev-parse --show-toplevel 2>/dev/null); or begin
                echo "git repo not found" >&2
                return 1
            end
            cd $top

        case '*'
            command git $argv
    end
end

abbr g git
abbr ga git add
abbr gb git branch
abbr gc git clone
abbr gd git diff
abbr gcm git commit
abbr gco git checkout
abbr gf git fetch
abbr gl git lol
abbr gm git merge
abbr gp git pull
abbr gpu git push
abbr gst git status
