# z4u10 Live Task: commands that run 3 s or longer appear in the notch.
# Only the program name and folder are shown; arguments can carry secrets.
typeset -g _z4u10_task_bin=${commands[z4u10-activity]:-$HOME/.local/share/z4u10-host-notch/bin/z4u10-activity}
[[ -x $_z4u10_task_bin ]] || return 0
zmodload zsh/datetime
autoload -Uz add-zsh-hook
typeset -ga _z4u10_task_skip=(vim nvim vi nano less more man ssh top htop btop tmux zellij claude fish zsh bash watch fg)
typeset -g _z4u10_task_name= _z4u10_task_timer= _z4u10_task_start=0

_z4u10_task_preexec() {
  local -a words=(${(z)1})
  _z4u10_task_name=${words[1]:t}
  if (( ${_z4u10_task_skip[(Ie)$_z4u10_task_name]} )); then _z4u10_task_name=; return; fi
  _z4u10_task_start=$EPOCHSECONDS
  sh -c 'sleep 3 && exec "$0" task running terminal "$1" "$2" "$3" "$4"' $_z4u10_task_bin $$ $_z4u10_task_name ${PWD:t} $_z4u10_task_start >/dev/null 2>&1 &!
  _z4u10_task_timer=$!
}

_z4u10_task_precmd() {
  local code=$?
  [[ -n $_z4u10_task_name ]] || return 0
  kill $_z4u10_task_timer 2>/dev/null
  if (( EPOCHSECONDS - _z4u10_task_start >= 3 )); then
    local phase=done; (( code )) && phase=error
    $_z4u10_task_bin task $phase terminal $$ $_z4u10_task_name "${PWD:t} · exit $code" $_z4u10_task_start >/dev/null 2>&1
  fi
  _z4u10_task_name=
}

add-zsh-hook preexec _z4u10_task_preexec
add-zsh-hook precmd _z4u10_task_precmd
