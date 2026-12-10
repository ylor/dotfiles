function cdf
    set -l client (hyprctl clients -j | jq -r '
        map(select(.class == "folio" or .class == "com.thisisgm.flea"))
        | min_by(.focusHistoryID) // empty
        | "\(.class) \(.pid)"' | string split ' ')

    switch $client[1]
        case folio
            # folio runs every window in one process and chdirs to the folder of the focused one
            cd (path resolve /proc/$client[2]/cwd)
        case com.thisisgm.flea
            cd (flea --ui-state | jq -r .lastPath)
        case '*'
            echo "cdf: no file manager window" >&2
            return 1
    end
end
