#!/usr/bin/env bash

# Load the packaged alias registry and the optional user overlay into staged
# associative arrays. Callers must unset the temporary API functions afterward.
_exatb_load_alias_registry() {
    local root package_file user_file
    root=$1
    package_file=$root/config/aliases.bash
    user_file=${EXATB_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/exatb}/aliases.bash

    unset _EXATB_STAGE_ALIAS_COMMAND _EXATB_STAGE_ALIAS_DESCRIPTION
    _EXATB_REGISTRY_ERROR=0
    declare -gA _EXATB_STAGE_ALIAS_COMMAND=()
    declare -gA _EXATB_STAGE_ALIAS_DESCRIPTION=()

    # Invoked indirectly by the sourced package/user registry files.
    # shellcheck disable=SC2329
    exatb_alias() {
        local name=${1-} expansion=${2-} description=${3-}
        if [[ $# -ne 3 ]]; then
            _exatb_error 'exatb_alias requires NAME, COMMAND, and DESCRIPTION'
            _EXATB_REGISTRY_ERROR=1
            return 2
        fi
        case $name in
            ''|[!A-Za-z_]*|*[!A-Za-z0-9_-]*)
                _exatb_error "invalid alias name in registry: $name"
                _EXATB_REGISTRY_ERROR=1
                return 2
                ;;
        esac
        if [[ -z $expansion || -z $description || $expansion == *$'\n'* || $description == *$'\n'* ]]; then
            _exatb_error "invalid alias definition for $name"
            _EXATB_REGISTRY_ERROR=1
            return 2
        fi
        if [[ ${_EXATB_STAGE_ALIAS_COMMAND[$name]+present} ]]; then
            _exatb_error "duplicate alias definition for $name; call exatb_unalias first to replace it"
            _EXATB_REGISTRY_ERROR=1
            return 2
        fi
        _EXATB_STAGE_ALIAS_COMMAND[$name]=$expansion
        _EXATB_STAGE_ALIAS_DESCRIPTION[$name]=$description
    }

    # shellcheck disable=SC2329
    exatb_unalias() {
        local name=${1-}
        if [[ $# -ne 1 ]]; then
            _exatb_error 'exatb_unalias requires NAME'
            _EXATB_REGISTRY_ERROR=1
            return 2
        fi
        unset '_EXATB_STAGE_ALIAS_COMMAND[$name]'
        unset '_EXATB_STAGE_ALIAS_DESCRIPTION[$name]'
    }

    if [[ ! -r $package_file ]]; then
        _exatb_error "packaged alias registry is not readable: $package_file"
        return 1
    fi
    builtin source "$package_file" || return
    (( _EXATB_REGISTRY_ERROR == 0 )) || return 2
    if [[ -e $user_file ]]; then
        if [[ ! -r $user_file ]]; then
            _exatb_error "user alias registry is not readable: $user_file"
            return 1
        fi
        builtin source "$user_file" || {
            _exatb_error "could not load user alias registry: $user_file"
            return 1
        }
        (( _EXATB_REGISTRY_ERROR == 0 )) || return 2
    fi
}

_exatb_unload_alias_registry() {
    unset -f exatb_alias exatb_unalias 2>/dev/null || true
    unset _EXATB_STAGE_ALIAS_COMMAND _EXATB_STAGE_ALIAS_DESCRIPTION _EXATB_REGISTRY_ERROR
}
