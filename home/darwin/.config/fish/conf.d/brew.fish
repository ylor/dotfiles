set -gx HOMEBREW_NO_ANALYTICS 1
set -gx HOMEBREW_NO_ASK 1
set -gx HOMEBREW_NO_AUTO_UPDATE 1
set -gx HOMEBREW_NO_ENV_HINTS 1

test -x /opt/homebrew/bin/brew; and env SHELL=(status fish-path) /opt/homebrew/bin/brew shellenv | source

command -q brew && status is-interactive || return

for dir in $HOMEBREW_PREFIX/share/fish/{completions,vendor_completions.d}
    test -d $dir; and set -p fish_complete_path $dir
end

function brew
    set -l cmd $argv[1]
    set -l args $argv[2..]
    set -l fzf_opts --multi --preview 'HOMEBREW_COLOR=1 brew info {}' --query=(string join -- ' ' $args)

    switch $cmd
        case install i
            command brew install $args

        case reinstall re
            command brew reinstall $args

        case remove rm
            if command brew uninstall $args
                true
            else if command -q fzf
                set -l pkgs (begin; command brew leaves; command brew list --casks; end | fzf $fzf_opts)
                and command brew uninstall $pkgs
            end

        case search s
            if command -q fzf
                set -l pkgs (begin; brew formulae; brew casks; end | fzf $fzf_opts)
                and command brew install $pkgs
            else
                command brew search $args
            end

        case up
            command brew update; and command brew upgrade

        case '*'
            command brew $argv
    end
end

abbr b brew
abbr bs brew search
abbr brm brew rm
# alias up="brew up"
# alias bi="brew i"
# alias bls="brew ls"
# alias brm="brew rm"
# alias bs="brew s"
# alias bup="brew up"
