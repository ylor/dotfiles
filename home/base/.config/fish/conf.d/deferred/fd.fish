command -q fd || return # https://github.com/sharkdp/fd - modern find

alias fd="fd --hidden"
