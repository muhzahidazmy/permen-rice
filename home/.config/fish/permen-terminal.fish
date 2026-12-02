if not status is-interactive
    return
end

set -gx TERMINAL ghostty
set -g fish_cursor_default block
set -g fish_cursor_insert block
set -g fish_cursor_visual block
set -g fish_cursor_replace_one underscore

function fish_title
    printf 'ghostty  %s' (prompt_pwd)
end

function fish_greeting --description 'Show the Permen system card in new terminals'
    # The greeting runs before Fish enters its interactive read loop.
    if not isatty stdout
        return
    end
    if set -q SSH_CONNECTION; or set -q SSH_TTY
        return
    end
    if not set -q GHOSTTY_RESOURCES_DIR; and test "$TERM" != xterm-ghostty
        return
    end
    if command -q fastfetch
        printf '\n'
        command fastfetch
        printf '\n'
    end
end