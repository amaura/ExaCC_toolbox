#!/usr/bin/env bash

_exatb_help() {
    cat <<'EOF'
ExaCC/ExaCS Oracle VM toolbox

Usage: exatb <command> [arguments]

Commands:
  help | commands | version       Show help, inventory, or version
  dbs                             List database env files on this VM
  nodes                           List cluster nodes, scope, and status
  env                             Validate and display the loaded DB env
  doctor                          Check toolbox, Oracle, and cluster prerequisites
  use <CDB>                       Load <CDB>.env (requires sourced shell/init.bash)
  alert path | tail [--lines N] | cd
                                  Locate, follow, or enter the alert directory
  alert tail-all [--lines N]      Follow alert logs on every active cluster node
  dg lag                          Run dgmgrl / "show configuration lag"
  sqlplus | sqlcl | oratop        Start the SYSDBA tool; forward extra arguments
  db status [--all|CDB]           Show CRS database status
  services [--all|CDB]            Show CRS service status
  adr homes | problems | incidents
                                  Query ADR without changing it
  patches [--db|--grid]           List DB-home and/or Grid-home patches

Source shell/init.bash to activate shortcuts and caller-mutating use/cd actions.
All toolbox operations are read-only with respect to Oracle, CRS, and ADR.
EOF
}

_exatb_print_sql_metadata() {
    local user_sql=${EXATB_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/exatb}/sql
    local dir file line name description license basename
    local -A seen=()
    printf '\nSQL scripts (user directory precedes packaged SQLPATH):\n'
    for dir in "$user_sql" "$EXATB_ROOT/sql"; do
        [[ -d $dir ]] || continue
        while IFS= read -r file; do
            name='' description='' license=''
            while IFS= read -r line; do
                case $line in
                    '-- exatb-name:'*) name=${line#-- exatb-name:}; name=${name# } ;;
                    '-- exatb-description:'*) description=${line#-- exatb-description:}; description=${description# } ;;
                    '-- exatb-license:'*) license=${line#-- exatb-license:}; license=${license# } ;;
                esac
            done < "$file"
            [[ -n $name ]] || continue
            name=${name#@}
            basename=${file##*/}; basename=${basename%.sql}
            case $name in
                ''|*[!A-Za-z0-9_.-]*)
                    _exatb_warn "ignoring invalid SQL metadata name '$name' in $file"
                    continue
                    ;;
            esac
            if [[ $name != "$basename" ]]; then
                _exatb_warn "ignoring SQL metadata mismatch in $file (declares $name)"
                continue
            fi
            name=@$name
            [[ ${seen[$name]+present} ]] && continue
            seen[$name]=1
            printf '  %-18s %-50s [%s; %s]\n' "$name" "${description:-No description}" \
                "${license:-license not declared}" "${file#"$EXATB_ROOT"/}"
        done < <(find "$dir" -maxdepth 1 -type f -name '*.sql' -print | LC_ALL=C sort)
    done
}

_exatb_commands() {
    local name
    _exatb_help
    printf '\nActivated/configured aliases:\n'
    if _exatb_load_alias_registry "$EXATB_ROOT"; then
        while IFS= read -r name; do
            printf '  %-18s %-28s %s\n' "$name" "${_EXATB_STAGE_ALIAS_COMMAND[$name]}" \
                "${_EXATB_STAGE_ALIAS_DESCRIPTION[$name]}"
        done < <(printf '%s\n' "${!_EXATB_STAGE_ALIAS_COMMAND[@]}" | LC_ALL=C sort)
    else
        _exatb_warn 'alias inventory could not be loaded'
    fi
    _exatb_unload_alias_registry
    _exatb_print_sql_metadata
}

_exatb_cmd_dbs() {
    local env_dir file base values unq sid home _ invalid=0 count=0
    env_dir=$(_exatb_env_dir)
    if [[ ! -d $env_dir ]]; then
        _exatb_error "database environment directory does not exist: $env_dir"
        return 1
    fi
    printf '%-20s %-28s %-16s %s\n' CDB ORACLE_UNQNAME ORACLE_SID ORACLE_HOME
    while IFS= read -r file; do
        count=$((count + 1))
        base=${file##*/}; base=${base%.env}
        if values=$(_exatb_read_env_file "$file"); then
            IFS=$'\t' read -r unq sid home _ <<< "$values"
            printf '%-20s %-28s %-16s %s\n' "$base" "$unq" "$sid" "$home"
        else
            printf '%-20s %-28s %-16s %s\n' "$base" '<invalid env file>' '-' '-'
            invalid=1
        fi
    done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print | LC_ALL=C sort)
    if (( count == 0 )); then
        _exatb_warn "no *.env database files found in $env_dir"
    fi
    return "$invalid"
}

_exatb_cmd_nodes() {
    local olsnodes local_node output line node status scope rc=0 count=0
    olsnodes=$(_exatb_olsnodes) || return
    local_node=$(_exatb_local_node) || return
    if ! output=$("$olsnodes" -s); then
        _exatb_error 'olsnodes -s failed'
        return 1
    fi
    printf '%-32s %-8s %s\n' NODE SCOPE STATUS
    while IFS= read -r line; do
        read -r node status _ <<< "$line"
        [[ -n $node ]] || continue
        _exatb_validate_node_name "$node" || { rc=1; continue; }
        count=$((count + 1))
        if [[ ${node,,} == "${local_node,,}" ]]; then scope=local; else scope=remote; fi
        [[ -n $status ]] || status=unknown
        printf '%-32s %-8s %s\n' "$node" "$scope" "$status"
    done <<< "$output"
    if (( count == 0 )); then
        _exatb_error 'olsnodes -s returned no nodes'
        rc=1
    fi
    return "$rc"
}

_exatb_cmd_env() {
    local name
    _exatb_validate_loaded_env || return
    for name in ORACLE_UNQNAME ORACLE_SID ORACLE_HOME TNS_ADMIN ORACLE_BASE; do
        printf '%-18s %s\n' "$name" "${!name}"
    done
}

_exatb_cmd_use_external() {
    local cdb=${1-} file quoted
    [[ $# -eq 1 ]] || { _exatb_usage_error 'usage: exatb use <CDB>'; return 2; }
    file=$(_exatb_resolve_env_file "$cdb") || return
    _exatb_validate_env_file "$file" || return
    quoted=$(_exatb_shell_quote "$file")
    _exatb_error 'use must run in the shell activated by source shell/init.bash'
    printf 'NOT EXECUTED — run in the current shell:\n  source %s\n' "$quoted" >&2
    return 1
}

_exatb_cmd_use_resolve() {
    local cdb=${1-} file
    [[ $# -eq 1 ]] || { _exatb_usage_error 'usage: exatb use --resolve <CDB>'; return 2; }
    file=$(_exatb_resolve_env_file "$cdb") || return
    _exatb_validate_env_file "$file" || return
    printf '%s\n' "$file"
}

_exatb_cmd_alert_path() {
    [[ $# -eq 0 ]] || { _exatb_usage_error 'usage: exatb alert path'; return 2; }
    _exatb_alert_dir
}

_exatb_tail_lines() {
    local lines=${EXATB_TAIL_LINES:-100}
    case $# in
        0) ;;
        2)
            [[ $1 == --lines ]] || {
                _exatb_usage_error 'expected --lines N'
                return 2
            }
            lines=$2
            ;;
        *)
            _exatb_usage_error 'expected no arguments or --lines N'
            return 2
            ;;
    esac
    if [[ ! $lines =~ ^[0-9]+$ ]] || (( lines > 1000000 )); then
        _exatb_usage_error "invalid alert-log line count: $lines"
        return 2
    fi
    printf '%s\n' "$lines"
}

_exatb_cmd_alert_tail() {
    local file tail_cmd lines
    lines=$(_exatb_tail_lines "$@") || return
    file=$(_exatb_alert_file) || return
    if [[ -e $file && ! -r $file ]]; then
        _exatb_error "alert log is not readable: $file"
        return 1
    fi
    tail_cmd=$(_exatb_resolve_tool tail EXATB_TAIL '') || return
    "$tail_cmd" -n "$lines" -F "$file"
}

_exatb_cmd_alert_cd_external() {
    [[ $# -eq 0 ]] || { _exatb_usage_error 'usage: exatb alert cd'; return 2; }
    _exatb_validate_loaded_env || return
    _exatb_error 'alert cd must run in the shell activated by source shell/init.bash'
    return 1
}

_exatb_prefix_stream() {
    local node=$1 line
    while IFS= read -r line || [[ -n $line ]]; do
        printf '[%s] %s\n' "$node" "$line"
    done
}

_exatb_tailall_cleanup() {
    local pid
    trap - EXIT INT TERM HUP
    for pid in "${_EXATB_TAILALL_PIDS[@]}"; do
        [[ -n $pid ]] || continue
        kill "$pid" 2>/dev/null || true
    done
    for pid in "${_EXATB_TAILALL_PIDS[@]}"; do
        [[ -n $pid ]] || continue
        wait "$pid" 2>/dev/null || true
    done
}

_exatb_cmd_remote_alert_tail() {
    local target=${1-} env_dir file values unq sid home _ match='' count=0 lines
    [[ $# -ge 1 ]] || { _exatb_usage_error 'usage: exatb _remote alert-tail UNIQUE_NAME [--lines N]'; return 2; }
    shift
    lines=$(_exatb_tail_lines "$@") || return
    case $target in
        ''|.|..|*[!A-Za-z0-9_.\$#-]*)
            _exatb_usage_error "unsafe DB_UNIQUE_NAME: $target"
            return 2
            ;;
    esac
    env_dir=$(_exatb_env_dir)
    [[ -d $env_dir ]] || { _exatb_error "database environment directory does not exist: $env_dir"; return 1; }
    while IFS= read -r file; do
        values=$(_exatb_read_env_file "$file") || continue
        IFS=$'\t' read -r unq sid home _ <<< "$values"
        if [[ ${unq,,} == "${target,,}" ]]; then
            count=$((count + 1))
            match=$file
        fi
    done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print | LC_ALL=C sort)
    if (( count != 1 )); then
        _exatb_error "expected one env matching ORACLE_UNQNAME=$target on $(hostname -s 2>/dev/null || hostname); found $count"
        return 1
    fi
    (
        builtin source "$match" >/dev/null || exit 1
        _exatb_validate_loaded_env || exit 1
        [[ ${ORACLE_UNQNAME,,} == "${target,,}" ]] || exit 1
        _exatb_cmd_alert_tail --lines "$lines"
    )
}

_exatb_cmd_alert_tail_all() (
    local file local_node node tail_cmd ssh_cmd remote_inner remote_command q_target
    local connect_timeout=${EXATB_SSH_CONNECT_TIMEOUT:-10} pid rc=0 lines output alive i status
    local -a nodes=() labels=()
    _EXATB_TAILALL_PIDS=()
    lines=$(_exatb_tail_lines "$@") || return
    _exatb_validate_loaded_env || return
    file=$(_exatb_alert_file) || return
    local_node=$(_exatb_local_node) || return
    output=$(_exatb_active_nodes) || return
    while IFS= read -r node; do [[ -n $node ]] && nodes+=("$node"); done <<< "$output"
    if (( ${#nodes[@]} == 0 )); then
        _exatb_error 'no active cluster nodes found'
        return 1
    fi
    tail_cmd=$(_exatb_resolve_tool tail EXATB_TAIL '') || return
    ssh_cmd=$(_exatb_resolve_tool ssh EXATB_SSH '') || return

    q_target=$(_exatb_shell_quote "$ORACLE_UNQNAME")
    remote_inner="exatb _remote alert-tail $q_target --lines $lines"
    remote_command="bash -lc $(_exatb_shell_quote "$remote_inner")"

    trap '_exatb_tailall_cleanup; exit 130' INT TERM HUP
    trap '_exatb_tailall_cleanup' EXIT
    for node in "${nodes[@]}"; do
        printf 'Following %s alert log on %s (%s)\n' "$ORACLE_UNQNAME" "$node" \
            "$([[ ${node,,} == "${local_node,,}" ]] && printf local || printf remote)" >&2
        if [[ ${node,,} == "${local_node,,}" ]]; then
            if [[ -e $file && ! -r $file ]]; then
                _exatb_warn "local alert log is not readable: $file"
                continue
            fi
            "$tail_cmd" -n "$lines" -F "$file" > >(_exatb_prefix_stream "$node") 2>&1 &
        else
            "$ssh_cmd" -n -o BatchMode=yes -o StrictHostKeyChecking=yes \
                -o NumberOfPasswordPrompts=0 -o "ConnectTimeout=$connect_timeout" -- \
                "$node" "$remote_command" > >(_exatb_prefix_stream "$node") 2>&1 &
        fi
        pid=$!
        _EXATB_TAILALL_PIDS+=("$pid")
        labels+=("$node")
    done
    if (( ${#_EXATB_TAILALL_PIDS[@]} == 0 )); then
        _exatb_error 'no alert-log streams could be started'
        trap - EXIT INT TERM HUP
        return 1
    fi
    while :; do
        alive=0
        for (( i=0; i<${#_EXATB_TAILALL_PIDS[@]}; i++ )); do
            pid=${_EXATB_TAILALL_PIDS[$i]}
            [[ -n $pid ]] || continue
            if kill -0 "$pid" 2>/dev/null; then
                alive=1
                continue
            fi
            status=0
            wait "$pid" || status=$?
            _EXATB_TAILALL_PIDS[i]=
            if (( status != 0 )); then
                _exatb_warn "alert stream for ${labels[$i]} exited with status $status"
                rc=$status
            else
                _exatb_warn "alert stream for ${labels[$i]} ended unexpectedly"
                rc=1
            fi
        done
        (( alive )) || break
        sleep 0.2
    done
    trap - EXIT INT TERM HUP
    _exatb_tailall_cleanup
    return "$rc"
)

_exatb_cmd_dg_lag() {
    local dgmgrl
    [[ $# -eq 0 ]] || { _exatb_usage_error 'usage: exatb dg lag'; return 2; }
    _exatb_validate_loaded_env || return
    dgmgrl=$(_exatb_resolve_exact_tool dgmgrl EXATB_DGMGRL "$ORACLE_HOME/bin/dgmgrl") || return
    "$dgmgrl" / 'show configuration lag'
}

_exatb_cmd_sqlplus() {
    local sqlplus
    _exatb_validate_loaded_env || return
    sqlplus=$(_exatb_resolve_exact_tool sqlplus EXATB_SQLPLUS "$ORACLE_HOME/bin/sqlplus") || return
    "$sqlplus" / as sysdba "$@"
}

_exatb_cmd_sqlcl() {
    local sqlcl
    _exatb_validate_loaded_env || return
    sqlcl=$(_exatb_resolve_tool sql EXATB_SQLCL bin/sql) || return
    "$sqlcl" / as sysdba "$@"
}

_exatb_cmd_oratop() {
    local oratop
    _exatb_validate_loaded_env || return
    oratop=$(_exatb_resolve_exact_tool oratop EXATB_ORATOP "$ORACLE_HOME/suptools/oratop/oratop") || return
    "$oratop" -f -r / as sysdba "$@"
}

_exatb_selected_databases() {
    local selector=${1-} env_dir file base values unq sid home _ count=0
    case $# in
        0)
            _exatb_validate_loaded_env || return
            printf '%s\t%s\n' '<current>' "$ORACLE_UNQNAME"
            ;;
        1)
            if [[ $selector == --all ]]; then
                env_dir=$(_exatb_env_dir)
                [[ -d $env_dir ]] || { _exatb_error "database environment directory does not exist: $env_dir"; return 1; }
                while IFS= read -r file; do
                    base=${file##*/}; base=${base%.env}
                    values=$(_exatb_read_env_file "$file") || {
                        _exatb_warn "skipping invalid or untrusted environment file: $file"
                        continue
                    }
                    IFS=$'\t' read -r unq sid home _ <<< "$values"
                    printf '%s\t%s\n' "$base" "$unq"
                    count=$((count + 1))
                done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print | LC_ALL=C sort)
                (( count > 0 )) || { _exatb_error 'no valid database env files found'; return 1; }
            else
                file=$(_exatb_resolve_env_file "$selector") || return
                values=$(_exatb_read_env_file "$file") || {
                    _exatb_error "invalid or untrusted environment file: $file"
                    return 1
                }
                IFS=$'\t' read -r unq sid home _ <<< "$values"
                base=${file##*/}; base=${base%.env}
                printf '%s\t%s\n' "$base" "$unq"
            fi
            ;;
        *)
            _exatb_usage_error 'expected no selector, --all, or one CDB name'
            return 2
            ;;
    esac
}

_exatb_cmd_db_status() {
    local srvctl selected cdb unq rc=0 q_srvctl q_unq
    selected=$(_exatb_selected_databases "$@") || return
    srvctl=$(_exatb_srvctl) || return
    while IFS=$'\t' read -r cdb unq; do
        [[ -n $unq ]] || continue
        printf '\n== Database %s (%s) ==\n' "$cdb" "$unq"
        LC_ALL=C "$srvctl" status database -db "$unq" -detail || rc=$?
        q_srvctl=$(_exatb_shell_quote "$srvctl")
        q_unq=$(_exatb_shell_quote "$unq")
        printf 'NOT EXECUTED — reviewed CRS commands:\n'
        printf '  %s start database -db %s\n' "$q_srvctl" "$q_unq"
        printf '  %s stop database -db %s -stopoption immediate\n' "$q_srvctl" "$q_unq"
    done <<< "$selected"
    return "$rc"
}

_exatb_cmd_services() {
    local srvctl selected cdb unq rc=0 q_srvctl q_unq
    selected=$(_exatb_selected_databases "$@") || return
    srvctl=$(_exatb_srvctl) || return
    while IFS=$'\t' read -r cdb unq; do
        [[ -n $unq ]] || continue
        printf '\n== Services for %s (%s) ==\n' "$cdb" "$unq"
        LC_ALL=C "$srvctl" status service -db "$unq" || rc=$?
        q_srvctl=$(_exatb_shell_quote "$srvctl")
        q_unq=$(_exatb_shell_quote "$unq")
        printf 'NOT EXECUTED — service command templates:\n'
        printf '  %s start service -db %s -service <SERVICE_NAME>\n' "$q_srvctl" "$q_unq"
        printf '  %s stop service -db %s -service <SERVICE_NAME>\n' "$q_srvctl" "$q_unq"
    done <<< "$selected"
    return "$rc"
}

_exatb_adr_home() {
    local value="diag/rdbms/${ORACLE_UNQNAME,,}/$ORACLE_SID"
    if [[ $value == *';'* || $value == *$'\n'* ]]; then
        _exatb_error 'unsafe value in derived ADR home'
        return 1
    fi
    printf '%s\n' "$value"
}

_exatb_cmd_adr() {
    local action=$1 adrci home rc=0 q_adrci q_home
    shift
    [[ $# -eq 0 ]] || { _exatb_usage_error "usage: exatb adr $action"; return 2; }
    case $action in
        homes)
            if _exatb_validate_loaded_env >/dev/null 2>&1; then
                adrci=$(_exatb_resolve_exact_tool adrci EXATB_ADRCI "$ORACLE_HOME/bin/adrci") || return
            else
                adrci=$(_exatb_resolve_tool adrci EXATB_ADRCI '') || return
            fi
            "$adrci" exec='show homes' || rc=$?
            ;;
        problems)
            _exatb_validate_loaded_env || return
            adrci=$(_exatb_resolve_exact_tool adrci EXATB_ADRCI "$ORACLE_HOME/bin/adrci") || return
            home=$(_exatb_adr_home) || return
            "$adrci" "exec=set homepath $home; show problem" || rc=$?
            q_adrci=$(_exatb_shell_quote "$adrci")
            q_home=$(_exatb_shell_quote "$home")
            printf '\nNOT EXECUTED — ADRCI command templates:\n'
            printf '  %s "exec=set homepath %s; ips create package problem <PROBLEM_ID>"\n' "$q_adrci" "$q_home"
            printf '  %s "exec=set homepath %s; purge -age <MINUTES> -type TRACE"\n' "$q_adrci" "$q_home"
            ;;
        incidents)
            _exatb_validate_loaded_env || return
            adrci=$(_exatb_resolve_exact_tool adrci EXATB_ADRCI "$ORACLE_HOME/bin/adrci") || return
            home=$(_exatb_adr_home) || return
            "$adrci" "exec=set homepath $home; show incident" || rc=$?
            q_adrci=$(_exatb_shell_quote "$adrci")
            q_home=$(_exatb_shell_quote "$home")
            printf '\nNOT EXECUTED — ADRCI command template:\n'
            printf '  %s "exec=set homepath %s; ips create package incident <INCIDENT_ID>"\n' "$q_adrci" "$q_home"
            ;;
    esac
    return "$rc"
}

_exatb_cmd_patches() {
    local mode=both db_opatch grid_home grid_opatch rc=0 q_tool q_home
    case $# in
        0) ;;
        1)
            case $1 in
                --db) mode=db ;;
                --grid) mode=grid ;;
                *) _exatb_usage_error 'usage: exatb patches [--db|--grid]'; return 2 ;;
            esac
            ;;
        *) _exatb_usage_error 'usage: exatb patches [--db|--grid]'; return 2 ;;
    esac

    if [[ $mode == both || $mode == db ]]; then
        _exatb_validate_loaded_env || return
        printf 'Database home: %s\n' "$ORACLE_HOME"
        db_opatch=$(_exatb_resolve_exact_tool 'DB-home OPatch' EXATB_OPATCH "$ORACLE_HOME/OPatch/opatch") || rc=$?
        if [[ -n $db_opatch ]]; then
            "$db_opatch" lspatches || rc=$?
            q_tool=$(_exatb_shell_quote "$db_opatch")
            q_home=$(_exatb_shell_quote "$ORACLE_HOME")
            printf 'NOT EXECUTED — detailed inventory command:\n  %s lsinventory -detail -oh %s\n' "$q_tool" "$q_home"
        fi
    fi

    if [[ $mode == both || $mode == grid ]]; then
      if grid_home=$(_exatb_grid_home); then
        printf '\nGrid home: %s\n' "$grid_home"
        grid_opatch=$grid_home/OPatch/opatch
        if [[ -x $grid_opatch ]]; then
            "$grid_opatch" lspatches || rc=$?
            q_tool=$(_exatb_shell_quote "$grid_opatch")
            q_home=$(_exatb_shell_quote "$grid_home")
            printf 'NOT EXECUTED — detailed inventory command:\n  %s lsinventory -detail -oh %s\n' "$q_tool" "$q_home"
        else
            _exatb_error "Grid OPatch is not executable: $grid_opatch"
            rc=127
        fi
      else
        rc=1
      fi
    fi
    return "$rc"
}

_exatb_cmd_doctor() {
    local failures=0 grid_home env_dir file_count=0 invalid_files=0 file source_cmd
    local user_sql expected_sql_prefix tool local_node nodes_output node ssh_cmd remote_check
    printf 'ExaCC toolbox doctor\n'
    printf '  PASS  Bash %s\n' "$BASH_VERSION"
    if [[ -n ${EXATB_ACTIVE_ROOT-} && $EXATB_ACTIVE_ROOT == "$EXATB_ROOT" ]]; then
        printf '  PASS  shell activation: %s\n' "$EXATB_ACTIVE_ROOT"
    else
        printf '  WARN  shell/init.bash is not active in this shell\n'
    fi
    if _exatb_load_alias_registry "$EXATB_ROOT" >/dev/null 2>&1; then
        printf '  PASS  alias registry and local overlay\n'
    else
        printf '  FAIL  alias registry or local overlay\n'
        failures=1
    fi
    _exatb_unload_alias_registry

    user_sql=${EXATB_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/exatb}/sql
    expected_sql_prefix=$user_sql:$EXATB_ROOT/sql
    if [[ ${SQLPATH-} == "$expected_sql_prefix" || ${SQLPATH-} == "$expected_sql_prefix":* ]]; then
        printf '  PASS  SQLPATH user/package precedence\n'
    else
        printf '  WARN  SQLPATH is not activated with user/package precedence\n'
    fi

    env_dir=$(_exatb_env_dir)
    if [[ -d $env_dir ]]; then
        while IFS= read -r file; do
            file_count=$((file_count + 1))
            _exatb_validate_env_file "$file" >/dev/null 2>&1 || invalid_files=$((invalid_files + 1))
        done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print | LC_ALL=C sort)
        if (( invalid_files == 0 )); then
            printf '  PASS  database env directory: %s (%d trusted file(s))\n' "$env_dir" "$file_count"
        else
            printf '  FAIL  database env directory: %d of %d file(s) invalid or untrusted\n' "$invalid_files" "$file_count"
            failures=1
        fi
    else
        printf '  FAIL  database env directory missing: %s\n' "$env_dir"
        failures=1
    fi
    if _exatb_validate_loaded_env >/dev/null 2>&1; then
        printf '  PASS  loaded Oracle env: %s / %s\n' "$ORACLE_UNQNAME" "$ORACLE_SID"
        for tool in "$ORACLE_HOME/bin/sqlplus" "$ORACLE_HOME/bin/dgmgrl" \
                    "$ORACLE_HOME/bin/adrci" "$ORACLE_HOME/suptools/oratop/oratop" \
                    "$ORACLE_HOME/OPatch/opatch"; do
            if [[ -x $tool ]]; then
                printf '  PASS  executable: %s\n' "$tool"
            else
                printf '  FAIL  executable missing: %s\n' "$tool"
                failures=1
            fi
        done
        if [[ -x $ORACLE_HOME/bin/sql ]] || command -v sql >/dev/null 2>&1; then
            printf '  PASS  SQLcl executable\n'
        else
            printf '  FAIL  SQLcl executable not found in ORACLE_HOME or PATH\n'
            failures=1
        fi
        if [[ -d $TNS_ADMIN ]]; then
            printf '  PASS  TNS_ADMIN: %s\n' "$TNS_ADMIN"
        else
            printf '  FAIL  TNS_ADMIN directory missing: %s\n' "$TNS_ADMIN"
            failures=1
        fi
        if _exatb_alert_dir >/dev/null 2>&1; then
            printf '  PASS  alert trace directory\n'
        else
            printf '  FAIL  alert trace directory resolution\n'
            failures=1
        fi
    else
        printf '  WARN  no valid Oracle database env is loaded\n'
    fi
    if grid_home=$(_exatb_grid_home 2>/dev/null); then
        printf '  PASS  Grid home: %s\n' "$grid_home"
        if [[ -x $grid_home/bin/srvctl ]]; then
            printf '  PASS  Grid-home srvctl\n'
        else
            printf '  FAIL  Grid-home srvctl missing\n'
            failures=1
        fi
        if local_node=$(_exatb_local_node 2>/dev/null) && nodes_output=$(_exatb_active_nodes 2>/dev/null); then
            printf '  PASS  Clusterware node discovery (local: %s)\n' "$local_node"
            if ssh_cmd=$(_exatb_resolve_tool ssh EXATB_SSH '' 2>/dev/null); then
                remote_check="bash -lc $(_exatb_shell_quote 'command -v exatb >/dev/null 2>&1 && exatb version >/dev/null 2>&1')"
                while IFS= read -r node; do
                    [[ -n $node ]] || continue
                    [[ ${node,,} == "${local_node,,}" ]] && continue
                    if "$ssh_cmd" -o BatchMode=yes -o StrictHostKeyChecking=yes \
                        -o NumberOfPasswordPrompts=0 -o "ConnectTimeout=${EXATB_SSH_CONNECT_TIMEOUT:-10}" \
                        -- "$node" "$remote_check" </dev/null >/dev/null 2>&1; then
                        printf '  PASS  strict SSH and remote exatb: %s\n' "$node"
                    else
                        printf '  FAIL  strict SSH or remote exatb unavailable: %s\n' "$node"
                        failures=1
                    fi
                done <<< "$nodes_output"
            else
                printf '  FAIL  ssh executable not found\n'
                failures=1
            fi
        else
            printf '  FAIL  Clusterware node discovery\n'
            failures=1
        fi
    else
        printf '  FAIL  Grid home/olsnodes discovery\n'
        failures=1
    fi

    printf '\nNOT EXECUTED — suggested shell commands:\n'
    source_cmd=$(_exatb_shell_quote "$EXATB_ROOT/shell/init.bash")
    if [[ -z ${EXATB_ACTIVE_ROOT-} || $EXATB_ACTIVE_ROOT != "$EXATB_ROOT" ]]; then
        printf '  source %s\n' "$source_cmd"
    fi
    if ! _exatb_validate_loaded_env >/dev/null 2>&1; then
        if (( file_count == 1 && invalid_files == 0 )); then
            while IFS= read -r file; do
                tool=${file##*/}; tool=${tool%.env}
                printf '  exatb use %s\n' "$(_exatb_shell_quote "$tool")"
            done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print)
        else
            printf '  # Repair/select a trusted env file, then run: exatb use <CDB>\n'
        fi
    fi
    return "$failures"
}
