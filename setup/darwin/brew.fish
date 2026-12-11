# brew bundle takes about a second even with nothing to do, so run it only when the Brewfile or profile changed.
set brewfile $DOTFILES/setup/darwin/Brewfile
set key "profile=$DOTFILES_PROFILE" (string collect <$brewfile)
if not dfs-unchanged brew $key
    brew bundle --quiet --no-upgrade --file $brewfile; or return
    dfs-stamp brew $key
end
dfs-success "Packages"
