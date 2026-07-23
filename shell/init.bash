# Source this file from Bash 4.2+ to activate the ExaCC toolbox.

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    printf 'exatb: ERROR: source this file; do not execute it\n' >&2
    exit 1
fi

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 2) )); then
    printf 'exatb: ERROR: Bash 4.2 or newer is required\n' >&2
    return 1
fi

_exatb_init_dir=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd) || {
    printf 'exatb: ERROR: cannot resolve shell/init.bash\n' >&2
    return 1
}
_exatb_candidate_root=$(cd -P "$_exatb_init_dir/.." 2>/dev/null && pwd) || {
    printf 'exatb: ERROR: cannot resolve toolbox root\n' >&2
    return 1
}

# Re-sourcing an already active checkout is deliberately a no-op. This keeps
# activation idempotent and never overwrites aliases/functions changed later in
# the interactive session; open a new shell to apply registry changes.
if [[ ${EXATB_ACTIVE_ROOT-} == "$_exatb_candidate_root" ]] && declare -F exatb >/dev/null 2>&1; then
    unset _exatb_init_dir _exatb_candidate_root
    return 0
fi

# Load only the staging support required to calculate the final shortcut set.
# No PATH, SQLPATH, canonical function, or alias is changed before every
# collision check succeeds.
source "$_exatb_candidate_root/lib/common.bash" || return 1
source "$_exatb_candidate_root/lib/registry.bash" || return 1

_exatb_cleanup_support() {
    _exatb_unload_alias_registry 2>/dev/null || true
    unset -f _exatb_error _exatb_warn _exatb_usage_error _exatb_shell_quote _exatb_lower
    unset -f _exatb_env_dir _exatb_validate_env_value _exatb_validate_loaded_env
    unset -f _exatb_assert_trusted_env_file _exatb_validate_env_file _exatb_read_env_file
    unset -f _exatb_resolve_env_file _exatb_resolve_tool _exatb_resolve_exact_tool
    unset -f _exatb_alert_dir _exatb_alert_file
    unset -f _exatb_load_alias_registry _exatb_unload_alias_registry _exatb_cleanup_support
}

if ! _exatb_load_alias_registry "$_exatb_candidate_root"; then
    _exatb_cleanup_support
    unset _exatb_init_dir _exatb_candidate_root
    return 1
fi
unset -f exatb_alias exatb_unalias 2>/dev/null || true

_exatb_same_root=0
[[ ${EXATB_ACTIVE_ROOT-} == "$_exatb_candidate_root" ]] && _exatb_same_root=1
_exatb_collision=0

_exatb_was_managed_alias() {
    [[ $'\n'${EXATB_MANAGED_ALIASES-}$'\n' == *$'\n'"$1"$'\n'* ]]
}

_exatb_check_collision() {
    local name=$1 kind='' path=''

    if (( _exatb_same_root )); then
        if [[ $name == exatb ]] && declare -F exatb >/dev/null 2>&1; then
            return 0
        fi
        if _exatb_was_managed_alias "$name" && alias "$name" >/dev/null 2>&1; then
            return 0
        fi
    fi

    if alias "$name" >/dev/null 2>&1; then
        kind='alias'
    elif declare -F "$name" >/dev/null 2>&1; then
        kind=function
    else
        kind=$(type -t "$name" 2>/dev/null || true)
        path=$(type -P "$name" 2>/dev/null || true)
        [[ -n $path ]] && kind="executable ($path)"
    fi
    if [[ -n $kind ]]; then
        printf 'exatb: ERROR: shortcut collision: %s is already a %s\n' "$name" "$kind" >&2
        _exatb_collision=1
    fi
}

if [[ -n ${_EXATB_STAGE_ALIAS_COMMAND[exatb]+set} ]]; then
    printf 'exatb: ERROR: alias registry cannot redefine reserved command exatb\n' >&2
    _exatb_collision=1
fi
_exatb_check_collision exatb
while IFS= read -r _exatb_name; do
    [[ -n $_exatb_name ]] && _exatb_check_collision "$_exatb_name"
done < <(printf '%s\n' "${!_EXATB_STAGE_ALIAS_COMMAND[@]}" | LC_ALL=C sort)

if (( _exatb_collision )); then
    _exatb_cleanup_support
    unset -f _exatb_was_managed_alias _exatb_check_collision
    unset _exatb_init_dir _exatb_candidate_root _exatb_same_root _exatb_collision _exatb_name
    return 1
fi

_exatb_prepend_unique() {
    local prefix current item result
    prefix=$1
    current=${2-}
    result=$prefix
    while :; do
        item=${current%%:*}
        if [[ -n $item && $item != "$prefix" ]]; then
            result=$result:$item
        fi
        [[ $current == *:* ]] || break
        current=${current#*:}
    done
    printf '%s\n' "$result"
}

_exatb_user_config=${EXATB_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/exatb}
_exatb_new_path=$(_exatb_prepend_unique "$_exatb_candidate_root/bin" "${PATH-}")
_exatb_new_sqlpath=$(_exatb_prepend_unique "$_exatb_candidate_root/sql" "${SQLPATH-}")
_exatb_new_sqlpath=$(_exatb_prepend_unique "$_exatb_user_config/sql" "$_exatb_new_sqlpath")

# Remove shortcuts from a prior same-root activation that the overlay has since
# removed. All collision checks have completed, so mutation starts here.
if (( _exatb_same_root )); then
    while IFS= read -r _exatb_name; do
        [[ -n $_exatb_name ]] || continue
        if [[ -z ${_EXATB_STAGE_ALIAS_COMMAND[$_exatb_name]+set} ]]; then
            unalias "$_exatb_name" 2>/dev/null || true
        fi
    done <<< "${EXATB_MANAGED_ALIASES-}"
fi

EXATB_ROOT=$_exatb_candidate_root
EXATB_ACTIVE_ROOT=$_exatb_candidate_root
EXATB_VERSION=0.1.0
PATH=$_exatb_new_path
SQLPATH=$_exatb_new_sqlpath
export EXATB_ROOT EXATB_ACTIVE_ROOT EXATB_VERSION PATH SQLPATH

# The canonical function delegates normal operations to bin/exatb and performs
# the two actions that must affect the current shell itself.
exatb() {
    local _exatb_action=${1-} _exatb_subaction=${2-} _exatb_file _exatb_dir
    local _exatb_var _exatb_failed=0
    local -a _exatb_oracle_vars=(ORACLE_UNQNAME ORACLE_SID ORACLE_HOME TNS_ADMIN ORACLE_BASE)
    local -A _exatb_old_set=() _exatb_old_value=()
    if [[ $_exatb_action == use && $# -eq 2 ]]; then
        _exatb_file=$(command "$EXATB_ACTIVE_ROOT/bin/exatb" use --resolve "$2") || return
        for _exatb_var in "${_exatb_oracle_vars[@]}"; do
            if [[ -v $_exatb_var ]]; then
                _exatb_old_set[$_exatb_var]=1
                _exatb_old_value[$_exatb_var]=${!_exatb_var}
            else
                _exatb_old_set[$_exatb_var]=0
            fi
        done
        builtin source "$_exatb_file" || _exatb_failed=1
        if (( !_exatb_failed )); then
            command "$EXATB_ACTIVE_ROOT/bin/exatb" env >/dev/null || _exatb_failed=1
        fi
        if (( _exatb_failed )); then
            for _exatb_var in "${_exatb_oracle_vars[@]}"; do
                if [[ ${_exatb_old_set[$_exatb_var]} == 1 ]]; then
                    printf -v "$_exatb_var" '%s' "${_exatb_old_value[$_exatb_var]}"
                    export "${_exatb_var?}"
                else
                    unset "$_exatb_var"
                fi
            done
            printf 'exatb: ERROR: environment load failed; Oracle variables were restored\n' >&2
            return 1
        fi
        export ORACLE_UNQNAME ORACLE_SID ORACLE_HOME TNS_ADMIN ORACLE_BASE
        printf 'Loaded Oracle environment: %s (%s)\n' "$ORACLE_UNQNAME" "$ORACLE_SID"
        return 0
    fi
    if [[ $_exatb_action == alert && $_exatb_subaction == cd && $# -eq 2 ]]; then
        _exatb_dir=$(command "$EXATB_ACTIVE_ROOT/bin/exatb" alert path) || return
        builtin cd -- "$_exatb_dir" || return
        return
    fi
    command "$EXATB_ACTIVE_ROOT/bin/exatb" "$@"
}

EXATB_MANAGED_ALIASES=
while IFS= read -r _exatb_name; do
    [[ -n $_exatb_name ]] || continue
    # Registry values are intentionally expanded when each alias is defined.
    # shellcheck disable=SC2139
    alias "$_exatb_name=${_EXATB_STAGE_ALIAS_COMMAND[$_exatb_name]}"
    if [[ -z $EXATB_MANAGED_ALIASES ]]; then
        EXATB_MANAGED_ALIASES=$_exatb_name
    else
        EXATB_MANAGED_ALIASES=$EXATB_MANAGED_ALIASES$'\n'$_exatb_name
    fi
done < <(printf '%s\n' "${!_EXATB_STAGE_ALIAS_COMMAND[@]}" | LC_ALL=C sort)
export EXATB_MANAGED_ALIASES

if [[ -r $EXATB_ROOT/completion/exatb.bash ]]; then
    source "$EXATB_ROOT/completion/exatb.bash"
fi
hash -r 2>/dev/null || true

_exatb_cleanup_support
unset -f _exatb_was_managed_alias _exatb_check_collision _exatb_prepend_unique
unset _exatb_init_dir _exatb_candidate_root _exatb_same_root _exatb_collision _exatb_name
unset _exatb_user_config _exatb_new_path _exatb_new_sqlpath _exatb_action _exatb_subaction
