# The vendor hook defines a mise function in this shell.
functions -q mise && return
command -q mise || return
mise activate fish | source
