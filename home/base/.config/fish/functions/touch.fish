function touch --wraps touch --description 'touch, creating parent directories'
    set -l args $argv
    # Union of GNU coreutils and BSD/macOS touch options; the real touch rejects any it doesn't support.
    argparse A= a c/no-create d/date= f h/no-dereference m r/reference= t= time= help version -- $argv
    or return

    if set -q argv[1]; and not set -q _flag_no_create
        command mkdir -p -- (path dirname -- $argv); or return
    end
    command touch $args
end
