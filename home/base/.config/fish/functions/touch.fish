function touch
    command mkdir -p -- (path dirname -- $argv); or return
    command touch $argv
end
