#!/usr/bin/env bash

_exatb_grid_home() {
    local home='' olr_loc=${EXATB_OLR_LOC:-/etc/oracle/olr.loc}
    local oratab=${EXATB_ORATAB:-/etc/oratab} line key value found='' candidate=''

    if [[ -n ${EXATB_GRID_HOME-} ]]; then
        home=$EXATB_GRID_HOME
        if [[ $home == /* && -x $home/bin/olsnodes ]]; then
            printf '%s\n' "$home"
            return 0
        fi
        _exatb_error "EXATB_GRID_HOME has no executable bin/olsnodes: $home"
        return 1
    fi

    if [[ -r $olr_loc ]]; then
        while IFS='=' read -r key value; do
            key=${key//[[:space:]]/}
            value=${value%$'\r'}
            value=${value#"${value%%[![:space:]]*}"}
            value=${value%"${value##*[![:space:]]}"}
            if [[ $key == crs_home && $value == /* && -x $value/bin/olsnodes ]]; then
                printf '%s\n' "$value"
                return 0
            fi
        done < "$olr_loc"
    fi

    if candidate=$(command -v olsnodes 2>/dev/null); then
        home=${candidate%/bin/olsnodes}
        if [[ $home != "$candidate" && -x $home/bin/olsnodes ]]; then
            printf '%s\n' "$home"
            return 0
        fi
    fi

    if [[ -r $oratab ]]; then
        while IFS= read -r line || [[ -n $line ]]; do
            [[ $line == +ASM*:* ]] || continue
            home=${line#*:}
            home=${home%%:*}
            [[ -x $home/bin/olsnodes ]] || continue
            if [[ -z $found ]]; then
                found=$home
            elif [[ $found != "$home" ]]; then
                _exatb_error "multiple Grid homes found in $oratab; set EXATB_GRID_HOME"
                return 1
            fi
        done < "$oratab"
    fi
    if [[ -n $found ]]; then
        printf '%s\n' "$found"
        return 0
    fi
    _exatb_error 'could not find Grid home (override, olr.loc, PATH, or unique +ASM oratab entry)'
    return 1
}

_exatb_olsnodes() {
    local grid_home
    grid_home=$(_exatb_grid_home) || return
    printf '%s/bin/olsnodes\n' "$grid_home"
}

_exatb_srvctl() {
    local grid_home
    grid_home=$(_exatb_grid_home) || return
    if [[ ! -x $grid_home/bin/srvctl ]]; then
        _exatb_error "Grid-home srvctl is not executable: $grid_home/bin/srvctl"
        return 127
    fi
    printf '%s/bin/srvctl\n' "$grid_home"
}

_exatb_validate_node_name() {
    case ${1-} in
        ''|.|..|*[!A-Za-z0-9_.-]*)
            _exatb_error "olsnodes returned an unsafe node name: ${1-<empty>}"
            return 1
            ;;
    esac
}

_exatb_local_node() {
    local olsnodes line
    olsnodes=$(_exatb_olsnodes) || return
    line=$("$olsnodes" -l 2>/dev/null) || {
        _exatb_error 'olsnodes -l failed'
        return 1
    }
    line=${line%%$'\n'*}
    line=${line%%[[:space:]]*}
    if [[ -z $line ]]; then
        _exatb_error 'olsnodes -l returned no local node'
        return 1
    fi
    _exatb_validate_node_name "$line" || return
    printf '%s\n' "$line"
}

_exatb_active_nodes() {
    local olsnodes line node status output
    olsnodes=$(_exatb_olsnodes) || return
    if ! output=$("$olsnodes" -s); then
        _exatb_error 'olsnodes -s failed'
        return 1
    fi
    while IFS= read -r line; do
        read -r node status _ <<< "$line"
        [[ -n $node ]] || continue
        _exatb_validate_node_name "$node" || return
        if [[ ${status,,} == active ]]; then
            printf '%s\n' "$node"
        fi
    done <<< "$output"
}
