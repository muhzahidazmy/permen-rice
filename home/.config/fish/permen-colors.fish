# Keep syntax highlighting stable when the desktop changes color scheme.
function __permen_terminal_colors --on-variable fish_terminal_color_theme
    set -g fish_color_normal EEF0EC
    set -g fish_color_command EEF0EC
    set -g fish_color_param EEF0EC
    set -g fish_color_option 8FB3D1
    set -g fish_color_keyword 8FB3D1
    set -g fish_color_quote D4FF3F
    set -g fish_color_error FF7A8A
    set -g fish_color_autosuggestion 4D5B68
    set -g fish_color_comment 9FB2C4
    set -g fish_color_operator 8FB3D1
    set -g fish_color_redirection FF7A2D
    set -g fish_color_escape 8FF0E0
    set -g fish_color_end D4FF3F
    set -g fish_color_valid_path --underline
    set -g fish_color_selection 0E1620 --background=8FB3D1
    set -g fish_color_search_match 0E1620 --background=D4FF3F
    set -g fish_color_cancel FF7A8A
    set -g fish_color_cwd 8FB3D1
    set -g fish_color_cwd_root FF7A2D
    set -g fish_color_user D4FF3F
    set -g fish_color_host 8FB3D1
    set -g fish_color_host_remote FF7A2D
    set -g fish_color_status FF7A8A
    set -g fish_pager_color_completion EEF0EC
    set -g fish_pager_color_description 9FB2C4
    set -g fish_pager_color_prefix 8FB3D1 --bold
    set -g fish_pager_color_background --background=0E1620
    set -g fish_pager_color_progress D4FF3F --background=1B2B3A
    set -g fish_pager_color_selected_background --background=8FB3D1
    set -g fish_pager_color_selected_completion 0E1620
    set -g fish_pager_color_selected_description 0E1620
    set -g fish_pager_color_selected_prefix 0E1620 --bold
    set -gx BAT_THEME ansi
end
__permen_terminal_colors