#!/usr/bin/env bash

# Shared runtime helpers. This file is sourced by bin/exatb.

_exatb_error() {
    printf 'exatb: ERROR: %s\n' "$*" >&2
}

_exatb_warn() {
    printf 'exatb: WARNING: %s\n' "$*" >&2
}

_exatb_usage_error() {
    _exatb_error "$*"
    return 2
}

_exatb_shell_quote() {
    local quoted
    printf -v quoted '%q' "$1"
    printf '%s' "$quoted"
}

_exatb_lower() {
    printf '%s' "${1,,}"
}

_exatb_env_dir() {
    printf '%s\n' "${EXATB_ENV_DIR:-/home/oracle}"
}

_exatb_validate_env_value() {
    local name=$1 value=$2
    if [[ -z $value ]]; then
        _exatb_error "$name is not set; source /home/oracle/<CDB>.env first"
        return 1
    fi
    if [[ $value == *$'\n'* || $value == *$'\r'* ]]; then
        _exatb_error "$name contains a newline"
        return 1
    fi
    return 0
}

_exatb_validate_loaded_env() {
    local failed=0 name value expected_base=${EXATB_EXPECTED_ORACLE_BASE:-/u02/app/oracle}
    for name in ORACLE_UNQNAME ORACLE_SID ORACLE_HOME TNS_ADMIN ORACLE_BASE; do
        value=${!name-}
        _exatb_validate_env_value "$name" "$value" || failed=1
    done
    if [[ ${ORACLE_BASE-} != "$expected_base" ]]; then
        _exatb_error "ORACLE_BASE must be $expected_base (found ${ORACLE_BASE-<unset>})"
        failed=1
    fi
    for name in ORACLE_UNQNAME ORACLE_SID; do
        value=${!name-}
        case $value in
            ''|.|..|*[!A-Za-z0-9_.\$#-]*)
                _exatb_error "$name is not a safe Oracle path component: $value"
                failed=1
                ;;
        esac
    done
    for name in ORACLE_HOME TNS_ADMIN ORACLE_BASE; do
        value=${!name-}
        if [[ -n $value && $value != /* ]]; then
            _exatb_error "$name must be an absolute path: $value"
            failed=1
        fi
    done
    return "$failed"
}

_exatb_assert_trusted_env_file() {
    local file=$1 mode numeric
    if [[ ! -f $file || -L $file || ! -O $file ]]; then
        _exatb_error "environment file must be a regular, non-symlink file owned by the current user: $file"
        return 1
    fi
    if mode=$(stat -c '%a' "$file" 2>/dev/null); then
        :
    elif mode=$(stat -f '%Lp' "$file" 2>/dev/null); then
        :
    else
        _exatb_error "cannot inspect environment file permissions: $file"
        return 1
    fi
    case $mode in
        *[!0-7]*|'')
            _exatb_error "unexpected permission mode for environment file: $file ($mode)"
            return 1
            ;;
    esac
    numeric=$((8#$mode))
    if (( numeric & 0022 )); then
        _exatb_error "environment file must not be group- or world-writable: $file ($mode)"
        return 1
    fi
}

_exatb_validate_env_file() {
    local file=$1
    if [[ ! -f $file || ! -r $file ]]; then
        _exatb_error "environment file is not readable: $file"
        return 1
    fi
    _exatb_assert_trusted_env_file "$file" || return
    (
        unset ORACLE_UNQNAME ORACLE_SID ORACLE_HOME TNS_ADMIN ORACLE_BASE
        # ExaCC/ExaCS database env files under the trusted env directory are
        # intentionally sourced verbatim.
        builtin source "$file" >/dev/null || {
            _exatb_error "could not source environment file: $file"
            exit 1
        }
        _exatb_validate_loaded_env
    )
}

_exatb_read_env_file() {
    local file=$1
    _exatb_assert_trusted_env_file "$file" >/dev/null 2>&1 || return
    (
        unset ORACLE_UNQNAME ORACLE_SID ORACLE_HOME TNS_ADMIN ORACLE_BASE
        builtin source "$file" >/dev/null 2>&1 || exit 1
        _exatb_validate_loaded_env >/dev/null 2>&1 || exit 1
        printf '%s\t%s\t%s\t%s\t%s\n' \
            "$ORACLE_UNQNAME" "$ORACLE_SID" "$ORACLE_HOME" "$TNS_ADMIN" "$ORACLE_BASE"
    )
}

_exatb_resolve_env_file() {
    local requested=${1-} env_dir candidate file base requested_lower match='' had_nullglob=0
    env_dir=$(_exatb_env_dir)

    if [[ -z $requested ]]; then
        _exatb_usage_error 'use requires a CDB name'
        return 2
    fi
    requested=${requested%.env}
    case $requested in
        *[!A-Za-z0-9_.-]*|'')
            _exatb_usage_error "invalid CDB name: $requested"
            return 2
            ;;
    esac
    if [[ ! -d $env_dir ]]; then
        _exatb_error "database environment directory does not exist: $env_dir"
        return 1
    fi

    candidate=$env_dir/$requested.env
    if [[ -f $candidate ]]; then
        (cd -P "$env_dir" && printf '%s/%s.env\n' "$PWD" "$requested")
        return
    fi

    requested_lower=${requested,,}
    shopt -q nullglob && had_nullglob=1
    shopt -s nullglob
    for file in "$env_dir"/*.env; do
        base=${file##*/}
        base=${base%.env}
        if [[ ${base,,} == "$requested_lower" ]]; then
            if [[ -n $match ]]; then
                (( had_nullglob )) || shopt -u nullglob
                _exatb_error "CDB name is ambiguous (case-insensitive): $requested"
                return 1
            fi
            match=$file
        fi
    done
    (( had_nullglob )) || shopt -u nullglob
    if [[ -z $match ]]; then
        _exatb_error "no environment file found for CDB $requested in $env_dir"
        return 1
    fi
    base=${match##*/}
    (cd -P "$env_dir" && printf '%s/%s\n' "$PWD" "$base")
}

_exatb_resolve_tool() {
    local tool=$1 override_name=${2-} home_relative=${3-} override='' candidate=''
    if [[ -n $override_name ]]; then
        override=${!override_name-}
        if [[ -n $override ]]; then
            if [[ -x $override ]]; then
                printf '%s\n' "$override"
                return 0
            fi
            _exatb_error "$override_name is not executable: $override"
            return 127
        fi
    fi
    if [[ -n $home_relative && -n ${ORACLE_HOME-} ]]; then
        candidate=$ORACLE_HOME/$home_relative
        if [[ -x $candidate ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    fi
    if candidate=$(command -v "$tool" 2>/dev/null); then
        printf '%s\n' "$candidate"
        return 0
    fi
    _exatb_error "required executable not found: $tool"
    return 127
}

# Resolve only from the selected database home; never fall back to GI or PATH.
_exatb_srvctl() {
    local home=${1:-${ORACLE_HOME-}}
    if [[ $home != /* || ! -x $home/bin/srvctl ]]; then
        _exatb_error "DB-home srvctl is not executable: $home/bin/srvctl"
        return 127
    fi
    printf '%s/bin/srvctl\n' "$home"
}

_exatb_resolve_exact_tool() {
    local label=$1 override_name=$2 candidate=$3 override=
    override=${!override_name-}
    if [[ -n $override ]]; then
        if [[ -x $override ]]; then
            printf '%s\n' "$override"
            return 0
        fi
        _exatb_error "$override_name is not executable: $override"
        return 127
    fi
    if [[ -x $candidate ]]; then
        printf '%s\n' "$candidate"
        return 0
    fi
    _exatb_error "$label is not executable: $candidate"
    return 127
}

_exatb_alert_dir() {
    local direct base candidate='' count=0
    _exatb_validate_loaded_env || return
    direct=$ORACLE_BASE/diag/rdbms/${ORACLE_UNQNAME,,}/$ORACLE_SID/trace
    if [[ -d $direct ]]; then
        printf '%s\n' "$direct"
        return 0
    fi

    # Handle an ADR home whose database-name component was retained across a
    # rename. Never guess when more than one home contains the local SID.
    base=$ORACLE_BASE/diag/rdbms
    if [[ -d $base ]]; then
        while IFS= read -r candidate; do
            count=$((count + 1))
            direct=$candidate
        done < <(find "$base" -mindepth 3 -maxdepth 3 -type d \
            -path "*/$ORACLE_SID/trace" -print | LC_ALL=C sort)
    fi
    if (( count == 1 )); then
        _exatb_warn "expected ADR path was absent; using the unique SID match: $direct"
        printf '%s\n' "$direct"
        return 0
    fi
    if (( count > 1 )); then
        _exatb_error "multiple ADR trace directories match ORACLE_SID=$ORACLE_SID"
    else
        _exatb_error "alert trace directory does not exist: $direct"
    fi
    return 1
}

_exatb_alert_file() {
    local dir
    dir=$(_exatb_alert_dir) || return
    printf '%s/alert_%s.log\n' "$dir" "$ORACLE_SID"
}
