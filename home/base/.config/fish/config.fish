status is-interactive || return

fish_add_path --prepend --move "$HOME/.local/bin"
fish_vi_key_bindings

set fish_color_command normal
set fish_color_param normal
set fish_color_operator normal
set fish_color_variable normal
set fish_color_autosuggestion brblack
set fish_cursor_default block
set fish_cursor_insert line
set fish_cursor_replace_one underscore
# set fish_cursor_visual block

set fish_greeting
set -l os (uname)
set -x KERNEL (uname | string lower)
set -x EDITOR nvim
set -x VISUAL nvim
set -x XDG_CACHE_HOME "$HOME/.cache"
set -x XDG_CONFIG_HOME "$HOME/.config"
set -x XDG_DATA_HOME "$HOME/.local/share"
set -x XDG_STATE_HOME "$HOME/.local/state"

# abbreviations
abbr d docker
abbr g git
abbr o open
abbr s sudo

if test "$os" = Linux
    abbr pc pacman
end

# aliases
alias mac="test (uname) = Darwin"
alias linux="test (uname) = Linux"
alias re="exec fish"
alias tch=touch
alias mvi=rename
alias rn=rename

# for module in $__fish_config_dir/conf.d/{$KERNEL}/*.fish
for module in $__fish_config_dir/conf.d/{$KERNEL,prompt}/*.fish
    source $module
end
