# tools.fish — zoxide, fzf, atuin, yazi and direnv in fish.
#
# In conf.d rather than config.fish because the two laptops have different
# config.fish files (the Arch one loads CachyOS's and isn't in this repo).
# fish reads conf.d first, before either of them.
#
# Each tool is skipped if it isn't installed.

status is-interactive; or return

# conf.d runs before config.fish sets PATH.
test -d $HOME/.local/bin; and fish_add_path --path $HOME/.local/bin

# fzf: Ctrl+T inserts a file, Alt+C goes to a folder. Colours are the
# terminal's own 16, so they follow the wallpaper. Debian and Ubuntu call fd
# and bat "fdfind" and "batcat".
if command -q fzf
    set -l fd (command -s fd fdfind)[1]
    set -l bat (command -s bat batcat)[1]

    set -gx FZF_DEFAULT_OPTS "--color=16 --layout=reverse --border=rounded --info=inline-right --height=60%"
    if test -n "$fd"
        set -gx FZF_DEFAULT_COMMAND "$fd --type f --hidden --exclude .git"
        set -gx FZF_CTRL_T_COMMAND "$fd --hidden --exclude .git"
        set -gx FZF_ALT_C_COMMAND "$fd --type d --hidden --exclude .git"
    end
    if test -n "$bat"
        set -gx FZF_CTRL_T_OPTS "--preview 'test -d {} && ls -A {} || $bat --color=always --style=numbers --theme=ansi --line-range=:200 {}'"
    end

    # `fzf --fish` needs fzf 0.48+; an older one prints nothing to source.
    fzf --fish 2>/dev/null | source
end

# atuin: Ctrl+R searches the whole history. After fzf, which also binds
# Ctrl+R. The Up arrow stays fish's own.
if command -q atuin
    atuin init fish --disable-up-arrow | source
end

# zoxide: `z kredit` goes to a folder you've been in, `zi` picks from a list.
if command -q zoxide
    zoxide init fish | source
end

# direnv: loads a project's .envrc, once you've run `direnv allow` there.
if command -q direnv
    set -gx DIRENV_LOG_FORMAT ""
    direnv hook fish | source
end

# y: yazi, and the shell follows to the folder you quit in (Q stays put).
if command -q yazi
    function y --wraps=yazi --description "yazi, then cd to where you left it"
        set -l tmp (mktemp -t yazi-cwd.XXXXXX)
        command yazi $argv --cwd-file="$tmp"
        set -l cwd (string collect <$tmp)
        if test -n "$cwd"; and test "$cwd" != "$PWD"; and test -d "$cwd"
            builtin cd -- "$cwd"
        end
        command rm -f -- "$tmp"
    end
end
