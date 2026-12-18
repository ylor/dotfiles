command -q zoxide || return

# Defines z (jump) and zi (interactive), with zoxide's own completions.
zoxide init fish | source

# Drop fish's bundled autojump completion for j, before --wraps adds z's.
complete --erase --command j

# Keep fish's own cd before cd is aliased below; the guard stops a re-source
# from copying the alias instead.
functions --query __j_cd; or functions --copy cd __j_cd

# Fish's own cd first, so history still works: no args, -, -L/-P, CDPATH and
# real paths behave like cd and stay quiet. Only when that fails does it jump
# with zoxide, and then it shows where it landed.
function j --wraps cd --wraps z --description 'cd, falling back to a zoxide jump'
    __j_cd $argv 2>/dev/null && return
    z $argv || return
    echo (set_color normal)✓(set_color --bold) (prompt_pwd -d 0)(set_color normal)
end

alias h=j
alias ji=zi

# Experimental. Deferred modules load only in interactive shells, so a mistyped
# path in a script still fails.
alias cd=j
alias cdi=zi
