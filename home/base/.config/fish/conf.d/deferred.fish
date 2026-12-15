status is-interactive || return

# Modules in conf.d/deferred load just after the first prompt is drawn.
# Fish has no event for that, but a repaint queued at the first prompt runs
# once the prompt is on screen, and calls fish_prompt again. So fish_prompt is
# wrapped for two calls: the first draws the prompt and keeps its text; the
# second (the repaint) prints that text again, restores the original
# fish_prompt and loads the modules. The original runs first, so it sees the
# real $pipestatus, and only once.
#
# Modules are sourced inside a function: a bare `set` or `set -x` is local
# to it (use `set -g` / `set -gx`), and anything printed becomes prompt text.
# Each gets its own function, so its top-level `return` can't end the loop.
function __deferred_source
    source $argv[1]
end

function __deferred_arm --on-event fish_prompt
    functions -e __deferred_arm
    functions -c fish_prompt __deferred_prompt
    function fish_prompt
        set -g __deferred_text (__deferred_prompt $argv | string collect -N)
        printf %s $__deferred_text
        function fish_prompt
            printf %s $__deferred_text
            set -e __deferred_text
            functions -e fish_prompt
            functions -c __deferred_prompt fish_prompt
            functions -e __deferred_prompt
            for module in $__fish_config_dir/conf.d/deferred/*.fish
                __deferred_source $module
            end
        end
    end
    commandline -f repaint
end
