# Fish applies its cheap default bindings before the first prompt; switching
# here hands off to vi through fish's own fish_key_bindings handler.
set -g fish_key_bindings fish_vi_key_bindings
