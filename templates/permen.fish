# Permen terminal theme for fish, added by the Permen installer.
# Safe to delete; your own config.fish is left untouched.
if status is-interactive
    set -l dir (status dirname)/..
    test -f $dir/permen-colors.fish; and source $dir/permen-colors.fish
    # Prompt: only start Starship here if config.fish did not already.
    # conf.d runs before config.fish, so skip if config.fish starts Starship itself.
    if command -q starship; and not grep -qs 'starship init' $__fish_config_dir/config.fish
        starship init fish | source
    end
    test -f $dir/permen-terminal.fish; and source $dir/permen-terminal.fish
end
