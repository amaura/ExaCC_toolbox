#!/usr/bin/env bash
# Dependency-free fixture tests for exatb. No Oracle installation is required.

set -u
set -o pipefail

if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 2))); then
  printf 'tests/run.sh requires Bash 4.2 or newer (found %s)\n' "$BASH_VERSION" >&2
  exit 2
fi

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
BASH_BIN=${BASH:-bash}
if [[ $BASH_BIN != */* ]]; then
  BASH_BIN=$(command -v "$BASH_BIN") || {
    printf 'cannot resolve Bash executable: %s\n' "$BASH_BIN" >&2
    exit 2
  }
fi
BASH_DIR=${BASH_BIN%/*}
CLEAN_PATH=$BASH_DIR:/usr/bin:/bin
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/exatb-tests.XXXXXX") || exit 1
PASS=0
FAIL=0
SKIP=0

cleanup() {
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT HUP INT TERM

diagnose() {
  printf '    %s\n' "$*" >&2
}

assert_contains() {
  local value=$1 expected=$2
  case "$value" in
    *"$expected"*) return 0 ;;
  esac
  diagnose "expected output to contain: $expected"
  diagnose "actual output: $value"
  return 1
}

assert_eq() {
  local expected=$1 actual=$2
  if [[ $expected == "$actual" ]]; then
    return 0
  fi
  diagnose "expected: $expected"
  diagnose "actual:   $actual"
  return 1
}

run_test() {
  local description=$1 test_function=$2 rc
  printf '%-62s' "$description"
  ( "$test_function" )
  rc=$?
  case $rc in
    0)
      PASS=$((PASS + 1))
      printf 'PASS\n'
      ;;
    77)
      SKIP=$((SKIP + 1))
      printf 'SKIP\n'
      ;;
    *)
      FAIL=$((FAIL + 1))
      printf 'FAIL\n'
      ;;
  esac
}

# Run a Bash process with only explicit, deterministic environment state.
# Usage: clean_bash HOME [NAME=value ...] -- bash-arguments...
clean_bash() {
  local home=$1
  shift
  local -a environment
  environment=(
    /usr/bin/env -i
    "HOME=$home" USER=oracle LOGNAME=oracle LANG=C LC_ALL=C TERM=dumb
    "PATH=$CLEAN_PATH" "TMPDIR=${TMPDIR:-/tmp}"
  )
  while (($#)) && [[ $1 != -- ]]; do
    environment+=("$1")
    shift
  done
  [[ ${1-} == -- ]] || {
    diagnose 'clean_bash is missing its -- separator'
    return 1
  }
  shift
  "${environment[@]}" "$BASH_BIN" --noprofile --norc "$@"
}

make_home() {
  local path=$1
  mkdir -p "$path/.config/exatb/sql"
}

write_env_file() {
  local path=$1 unique_name=$2 sid=$3 oracle_home=$4
  {
    printf 'export ORACLE_UNQNAME=%q\n' "$unique_name"
    printf 'export ORACLE_SID=%q\n' "$sid"
    printf 'export ORACLE_HOME=%q\n' "$oracle_home"
    printf 'export TNS_ADMIN=%q\n' "$oracle_home/network/admin"
    printf 'export ORACLE_BASE=/u02/app/oracle\n'
  } >"$path"
}

write_recorder() {
  local path=$1
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' 'set -u'
    printf '%s\n' ': "${EXATB_RECORD:?EXATB_RECORD is required}"'
    printf '%s\n' '{'
    printf '%s\n' '  for argument in "$@"; do printf "arg=%s\\n" "$argument"; done'
    printf '%s\n' '} >"$EXATB_RECORD"'
  } >"$path"
  chmod +x "$path"
}

write_append_recorder() {
  local path=$1
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' 'set -u'
    printf '%s\n' ': "${EXATB_RECORD:?EXATB_RECORD is required}"'
    printf '%s\n' '{'
    printf '%s\n' '  printf "call\\n"'
    printf '%s\n' '  for argument in "$@"; do printf "arg=%s\\n" "$argument"; done'
    printf '%s\n' '} >>"$EXATB_RECORD"'
  } >"$path"
  chmod +x "$path"
}

write_named_append_recorder() {
  local path=$1 label=$2
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' 'set -u'
    printf '%s\n' ': "${EXATB_RECORD:?EXATB_RECORD is required}"'
    printf '%s\n' '{'
    printf '  printf "tool=%%s\\n" %q\n' "$label"
    printf '%s\n' '  for argument in "$@"; do printf "arg=%s\\n" "$argument"; done'
    printf '%s\n' '} >>"$EXATB_RECORD"'
  } >"$path"
  chmod +x "$path"
}

test_shell_syntax() {
  local file first found=0
  while IFS= read -r -d '' file; do
    first=''
    IFS= read -r first <"$file" || true
    case "$file:$first" in
      *.bash:*|*.sh:*|*:'#!'*bash*)
        found=1
        "$BASH_BIN" -n "$file" || {
          diagnose "Bash syntax failed: $file"
          return 1
        }
        ;;
    esac
  done < <(find "$ROOT" -type f -print0)
  ((found == 1)) || {
    diagnose 'no shell files were found'
    return 1
  }
}

test_sql_metadata() {
  local -a expected=(p who pdbs sessions locks longops tbs fra dg rac awr awrrac ashrpt addm sqlmonrpt ash topsql sqlmon)
  local name file line key value metadata_name description license
  shopt -s nocasematch
  for name in "${expected[@]}"; do
    file="$ROOT/sql/$name.sql"
    [[ -r $file ]] || {
      diagnose "missing packaged SQL shortcut: $file"
      return 1
    }
    metadata_name= description= license=
    while IFS= read -r line || [[ -n $line ]]; do
      if [[ $line =~ ^[[:space:]]*--[[:space:]]*exatb-name:[[:space:]]*(.*[^[:space:]])[[:space:]]*$ ]]; then
        metadata_name=${BASH_REMATCH[1]}
      elif [[ $line =~ ^[[:space:]]*--[[:space:]]*exatb-description:[[:space:]]*(.*[^[:space:]])[[:space:]]*$ ]]; then
        description=${BASH_REMATCH[1]}
      elif [[ $line =~ ^[[:space:]]*--[[:space:]]*exatb-license:[[:space:]]*(.*[^[:space:]])[[:space:]]*$ ]]; then
        license=${BASH_REMATCH[1]}
      fi
    done <"$file"
    [[ $metadata_name == "$name" ]] || {
      diagnose "$file has exatb-name '$metadata_name', expected '$name'"
      return 1
    }
    [[ -n $description ]] || {
      diagnose "$file has no exatb-description metadata"
      return 1
    }
    [[ -n $license ]] || {
      diagnose "$file has no exatb-license metadata"
      return 1
    }
  done
}

test_activation_and_idempotence() {
  local home="$TMP_ROOT/activation-home"
  make_home "$home"
  clean_bash "$home" SQLPATH=legacy -- -c '
    set -u
    toolbox_root=$1
    shopt -s nullglob
    source "$toolbox_root/shell/init.bash"
    shopt -q nullglob
    [[ $(type -t exatb) == function ]]
    for name in dbs nodes tal cdal talall dglag sqlp sqlc otop dbuse dbstat dbstatall svcstatus adrproblems adrincidents patches; do
      alias "$name" >/dev/null 2>&1 || exit 20
    done
    [[ ${PATH%%:*} == "$toolbox_root/bin" ]]
    [[ $SQLPATH == "$HOME/.config/exatb/sql:$toolbox_root/sql:legacy" ]]
    first_path=$PATH
    first_sqlpath=$SQLPATH
    source "$toolbox_root/shell/init.bash"
    [[ $PATH == "$first_path" ]]
    [[ $SQLPATH == "$first_sqlpath" ]]
  ' _ "$ROOT"
}

test_alias_extensions() {
  local home="$TMP_ROOT/alias-extension-home"
  make_home "$home"
  {
    printf '%s\n' "exatb_unalias tal"
    printf '%s\n' "exatb_alias al200 'exatb alert tail --lines 200' 'Tail 200 alert lines'"
  } >"$home/.config/exatb/aliases.bash"
  {
    printf '%s\n' '-- exatb-name: mywaits'
    printf '%s\n' '-- exatb-description: Fixture wait report'
    printf '%s\n' '-- exatb-license: none'
    printf '%s\n' 'select 1 from dual;'
  } >"$home/.config/exatb/sql/mywaits.sql"
  clean_bash "$home" -- -c '
    source "$1/shell/init.bash"
    ! alias tal >/dev/null 2>&1
    alias al200 >/dev/null 2>&1
    output=$(exatb commands)
    [[ $output == *"al200"* ]]
    [[ $output == *"Tail 200 alert lines"* ]]
    [[ $output == *"@mywaits"* ]]
    [[ $output == *"Fixture wait report"* ]]
  ' _ "$ROOT"
}

test_alias_conflict_is_transactional() {
  local home="$TMP_ROOT/alias-conflict-home"
  make_home "$home"
  clean_bash "$home" SQLPATH=legacy -- -c '
    [[ -r "$1/shell/init.bash" ]] || exit 29
    alias tal="printf existing"
    nodes() { printf existing; }
    original_path=$PATH
    original_sqlpath=$SQLPATH
    if source "$1/shell/init.bash" >/dev/null 2>&1; then
      exit 30
    fi
    [[ $PATH == "$original_path" ]]
    [[ $SQLPATH == "$original_sqlpath" ]]
    [[ $(alias tal) == *"printf existing"* ]]
    declare -F nodes >/dev/null
    [[ $(nodes) == existing ]]
  ' _ "$ROOT"
}

test_duplicate_custom_alias_is_transactional() {
  local home="$TMP_ROOT/duplicate-alias-home"
  make_home "$home"
  {
    printf '%s\n' "exatb_alias mine 'printf first' 'First definition'"
    printf '%s\n' "exatb_alias mine 'printf second' 'Duplicate definition'"
  } >"$home/.config/exatb/aliases.bash"
  clean_bash "$home" SQLPATH=legacy -- -c '
    [[ -r "$1/shell/init.bash" ]] || exit 39
    original_path=$PATH
    original_sqlpath=$SQLPATH
    if source "$1/shell/init.bash" >/dev/null 2>&1; then
      exit 40
    fi
    [[ $PATH == "$original_path" ]]
    [[ $SQLPATH == "$original_sqlpath" ]]
    ! alias mine >/dev/null 2>&1
  ' _ "$ROOT"
}

test_help_commands_and_status() {
  local home="$TMP_ROOT/help-home" output status
  make_home "$home"
  output=$(clean_bash "$home" -- -c '
    source "$1/shell/init.bash"
    exatb commands
  ' _ "$ROOT") || return 1
  for status in dbs nodes doctor alert sqlplus sqlcl oratop services adr patches; do
    assert_contains "$output" "$status" || return 1
  done
  [[ $output != *'_exatb_p_'* ]] || {
    diagnose 'internal @p helper scripts leaked into the public command inventory'
    return 1
  }
  clean_bash "$home" -- -c '
    source "$1/shell/init.bash"
    shopt -s nullglob
    exatb commands >/dev/null
    shopt -q nullglob
    exatb >/dev/null
    exatb help >/dev/null
    exatb version | grep -Eq "[0-9]+\\.[0-9]+"
    exatb definitely-not-a-command >/dev/null 2>&1
    [[ $? -eq 2 ]]
  ' _ "$ROOT"
}

test_env_database_listing_and_use() {
  local fixture="$TMP_ROOT/env-fixture" home="$TMP_ROOT/env-home" fake_home="$TMP_ROOT/fake-db-home"
  local grid_home="$TMP_ROOT/env-grid-home" output
  mkdir -p "$fixture" "$fake_home/network/admin" "$grid_home/bin"
  make_home "$home"
  write_env_file "$fixture/FIN.env" FIN_UNQ FIN1 "$fake_home"
  write_env_file "$fixture/HR.env" HR_UNQ HR1 "$fake_home"
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' '[[ ${1-} == -l ]] && { printf "%s\\n" node-a; exit; }'
    printf '%s\n' 'printf "%s\\n" "node-a Active"'
  } >"$grid_home/bin/olsnodes"
  chmod +x "$grid_home/bin/olsnodes"
  output=$(clean_bash "$home" \
    EXATB_ENV_DIR="$fixture" EXATB_GRID_HOME="$grid_home" \
    EXATB_EXPECTED_ORACLE_BASE=/u02/app/oracle -- -c '
      export ORACLE_SID=CALLER_SENTINEL
      source "$1/shell/init.bash"
      shopt -s nullglob
      exatb dbs >"$3"
      shopt -q nullglob
      [[ $ORACLE_SID == CALLER_SENTINEL ]]
      exatb doctor >/dev/null
      shopt -q nullglob
      listing=$(<"$3")
      printf "%s\\n" "$listing"
      exatb use FIN >/dev/null
      [[ $ORACLE_UNQNAME == FIN_UNQ ]]
      [[ $ORACLE_SID == FIN1 ]]
      [[ $ORACLE_HOME == "$2" ]]
      [[ $ORACLE_BASE == /u02/app/oracle ]]
    ' _ "$ROOT" "$fake_home" "$TMP_ROOT/dbs-listing.out") || return 1
  assert_contains "$output" FIN || return 1
  assert_contains "$output" HR
}

test_node_discovery_and_roles() {
  local grid_home="$TMP_ROOT/fake-grid" home="$TMP_ROOT/nodes-home" output lower
  mkdir -p "$grid_home/bin"
  make_home "$home"
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' 'case " $* " in'
    printf '%s\n' '  *" -l "*) printf "%s\\n" node-a ;;'
    printf '%s\n' '  *" -s "*) printf "%s\\n" "node-a Active" "node-b Active" ;;'
    printf '%s\n' '  *) printf "%s\\n" node-a node-b ;;'
    printf '%s\n' 'esac'
  } >"$grid_home/bin/olsnodes"
  chmod +x "$grid_home/bin/olsnodes"
  output=$(clean_bash "$home" EXATB_GRID_HOME="$grid_home" -- -c '
    source "$1/shell/init.bash"
    exatb nodes
  ' _ "$ROOT") || return 1
  lower=${output,,}
  [[ $lower == *node-a*local* ]] || {
    diagnose "local node role missing from: $output"
    return 1
  }
  [[ $lower == *node-b*remote* ]] || {
    diagnose "remote node role missing from: $output"
    return 1
  }
}

test_alert_path_tail_lines_and_cd() {
  local home="$TMP_ROOT/alert-home" base="$TMP_ROOT/oracle-base" oracle_home="$TMP_ROOT/alert-oracle-home"
  local trace="$TMP_ROOT/oracle-base/diag/rdbms/fin_unq/FIN1/trace" fake_tail="$TMP_ROOT/fake-tail" log="$TMP_ROOT/tail.log" content
  make_home "$home"
  mkdir -p "$trace" "$oracle_home/network/admin"
  printf '%s\n' 'fixture alert line' >"$trace/alert_FIN1.log"
  write_recorder "$fake_tail"
  clean_bash "$home" \
    EXATB_EXPECTED_ORACLE_BASE="$base" EXATB_TAIL="$fake_tail" -- -c '
      toolbox_root=$1 base=$2 oracle_home=$3 expected_trace=$4 log=$5
      source "$toolbox_root/shell/init.bash"
      export ORACLE_UNQNAME=FIN_UNQ ORACLE_SID=FIN1 ORACLE_HOME="$oracle_home"
      export ORACLE_BASE="$base" TNS_ADMIN="$oracle_home/network/admin"
      [[ $(exatb alert path) == "$expected_trace" ]]
      original_dir=$PWD
      exatb alert cd >/dev/null
      [[ $PWD == "$expected_trace" ]]
      cd "$original_dir"
      EXATB_RECORD="$log" exatb alert tail --lines 17
      EXATB_RECORD="$log.zero" exatb alert tail --lines 0
      badlog=$log.invalid
      EXATB_RECORD="$badlog" exatb alert tail --lines -1 >/dev/null 2>&1
      [[ $? -eq 2 ]]
      [[ ! -e $badlog ]]
      EXATB_RECORD="$badlog" exatb alert tail --lines not-a-number >/dev/null 2>&1
      [[ $? -eq 2 ]]
      [[ ! -e $badlog ]]
    ' _ "$ROOT" "$base" "$oracle_home" "$trace" "$log" || return 1
  content=$(<"$log")
  assert_eq $'arg=-n\narg=17\narg=-F\narg='"$trace/alert_FIN1.log" "$content" || return 1
  content=$(<"$log.zero")
  assert_eq $'arg=-n\narg=0\narg=-F\narg='"$trace/alert_FIN1.log" "$content"
}

test_crs_status_selection_options() {
  local home="$TMP_ROOT/crs-home" env_dir="$TMP_ROOT/crs-env" oracle_home="$TMP_ROOT/crs-oracle-home"
  local hr_home="$TMP_ROOT/hr oracle home" grid_home="$TMP_ROOT/crs-grid-home"
  local log_dir="$TMP_ROOT/crs-logs" marker="$TMP_ROOT/grid-srvctl-used" content db_home
  make_home "$home"
  mkdir -p "$env_dir" "$oracle_home/network/admin" "$oracle_home/bin" \
    "$hr_home/network/admin" "$hr_home/bin" "$grid_home/bin" "$log_dir"
  write_env_file "$env_dir/FIN.env" FIN_UNQ FIN1 "$oracle_home"
  write_env_file "$env_dir/HR.env" HR_UNQ HR1 "$hr_home"
  chmod 770 "$env_dir/FIN.env" "$env_dir/HR.env"
  for db_home in "$oracle_home" "$hr_home"; do
    write_append_recorder "$db_home/bin/srvctl"
    # Verify that srvctl receives its own home even when another DB is loaded.
    printf '%s\n' '[[ $ORACLE_HOME == "${0%/bin/srvctl}" ]] || exit 98' >>"$db_home/bin/srvctl"
  done
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' 'printf used >"$EXATB_GRID_SRVCTL_MARKER"'
    printf '%s\n' 'exit 99'
  } >"$grid_home/bin/srvctl"
  chmod +x "$grid_home/bin/srvctl"
  clean_bash "$home" EXATB_ENV_DIR="$env_dir" EXATB_GRID_HOME="$grid_home" \
    EXATB_GRID_SRVCTL_MARKER="$marker" -- -c '
    set -e
    toolbox_root=$1 oracle_home=$2 log_dir=$3 hr_home=$4 grid_home=$5
    source "$toolbox_root/shell/init.bash"
    shopt -s expand_aliases
    if alias dbstatus >/dev/null 2>&1; then exit 1; fi
    export ORACLE_UNQNAME=FIN_UNQ ORACLE_SID=FIN1 ORACLE_HOME="$oracle_home"
    export ORACLE_BASE=/u02/app/oracle TNS_ADMIN="$oracle_home/network/admin"
    export PATH="$grid_home/bin:$PATH"
    EXATB_RECORD="$log_dir/db-default" dbstat >"$log_dir/db-default.out"
    EXATB_RECORD="$log_dir/db-one" exatb db status HR >"$log_dir/db-one.out"
    EXATB_RECORD="$log_dir/db-all" dbstatall >/dev/null
    EXATB_RECORD="$log_dir/svc-default" exatb services >/dev/null
    EXATB_RECORD="$log_dir/svc-one" exatb services HR >"$log_dir/svc-one.out"
    EXATB_RECORD="$log_dir/svc-all" exatb services --all >/dev/null
    [[ $ORACLE_UNQNAME == FIN_UNQ && $ORACLE_SID == FIN1 && $ORACLE_HOME == "$oracle_home" ]]
    if EXATB_RECORD="$log_dir/invalid" exatb db status HR extra >/dev/null 2>&1; then exit 1; else
      [[ $? -eq 2 && ! -e $log_dir/invalid ]]
    fi
    # A missing DB executable must never select GI or PATH; --all continues.
    rm "$oracle_home/bin/srvctl"
    if EXATB_RECORD="$log_dir/missing" exatb db status >/dev/null 2>"$log_dir/missing.err"; then exit 1; else
      [[ $? -eq 127 && ! -e $log_dir/missing ]]
    fi
    if EXATB_RECORD="$log_dir/missing-svc" exatb services >/dev/null 2>&1; then exit 1; else
      [[ $? -eq 127 && ! -e $log_dir/missing-svc ]]
    fi
    if EXATB_RECORD="$log_dir/partial" exatb db status --all >/dev/null 2>&1; then exit 1; else
      [[ $? -eq 127 ]]
    fi
  ' _ "$ROOT" "$oracle_home" "$log_dir" "$hr_home" "$grid_home" || return 1

  content=$(<"$log_dir/db-default")
  assert_eq $'call\narg=status\narg=database\narg=-d\narg=FIN_UNQ\narg=-v' "$content" || return 1
  content=$(<"$log_dir/db-one")
  assert_eq $'call\narg=status\narg=database\narg=-d\narg=HR_UNQ\narg=-v' "$content" || return 1
  content=$(<"$log_dir/db-all")
  assert_eq $'call\narg=status\narg=database\narg=-d\narg=FIN_UNQ\narg=-v\ncall\narg=status\narg=database\narg=-d\narg=HR_UNQ\narg=-v' "$content" || return 1
  content=$(<"$log_dir/svc-default")
  assert_eq $'call\narg=status\narg=service\narg=-db\narg=FIN_UNQ' "$content" || return 1
  content=$(<"$log_dir/svc-one")
  assert_eq $'call\narg=status\narg=service\narg=-db\narg=HR_UNQ' "$content" || return 1
  content=$(<"$log_dir/svc-all")
  assert_contains "$content" $'arg=-db\narg=FIN_UNQ' || return 1
  assert_contains "$content" $'arg=-db\narg=HR_UNQ' || return 1
  content=$(<"$log_dir/partial")
  assert_eq $'call\narg=status\narg=database\narg=-d\narg=HR_UNQ\narg=-v' "$content" || return 1
  content=$(<"$log_dir/missing.err")
  assert_contains "$content" 'DB-home srvctl is not executable' || return 1
  content=$(<"$log_dir/db-default.out")
  assert_eq $'\n== Database <current> (FIN_UNQ) ==' "$content" || return 1
  content=$(<"$log_dir/db-one.out")
  assert_eq $'\n== Database HR (HR_UNQ) ==' "$content" || return 1
  content=$(<"$log_dir/svc-one.out")
  assert_eq $'\n== Services for HR (HR_UNQ) ==' "$content" || return 1
  [[ ! -e $marker ]] || {
    diagnose 'CRS status used Grid-home srvctl instead of database-home srvctl'
    return 1
  }
}

test_patch_home_selection_options() {
  local home="$TMP_ROOT/patch-home" oracle_home="$TMP_ROOT/patch-db-home" grid_home="$TMP_ROOT/patch-grid-home"
  local log_dir="$TMP_ROOT/patch-logs" content
  make_home "$home"
  mkdir -p "$oracle_home/OPatch" "$oracle_home/network/admin" "$grid_home/OPatch" "$grid_home/bin" "$log_dir"
  write_named_append_recorder "$oracle_home/OPatch/opatch" db
  write_named_append_recorder "$grid_home/OPatch/opatch" grid
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' '[[ ${1-} == -l ]] && { printf "%s\\n" node-a; exit; }'
    printf '%s\n' 'printf "%s\\n" "node-a Active"'
  } >"$grid_home/bin/olsnodes"
  chmod +x "$grid_home/bin/olsnodes"
  clean_bash "$home" EXATB_GRID_HOME="$grid_home" -- -c '
    toolbox_root=$1 oracle_home=$2 log_dir=$3
    source "$toolbox_root/shell/init.bash"
    export ORACLE_UNQNAME=FIN_UNQ ORACLE_SID=FIN1 ORACLE_HOME="$oracle_home"
    export ORACLE_BASE=/u02/app/oracle TNS_ADMIN="$oracle_home/network/admin"
    EXATB_RECORD="$log_dir/db" exatb patches --db >/dev/null
    EXATB_RECORD="$log_dir/grid" exatb patches --grid >/dev/null
    EXATB_RECORD="$log_dir/both" exatb patches >/dev/null
    EXATB_RECORD="$log_dir/invalid" exatb patches --unknown >/dev/null 2>&1
    [[ $? -eq 2 && ! -e $log_dir/invalid ]]
  ' _ "$ROOT" "$oracle_home" "$log_dir" || return 1
  content=$(<"$log_dir/db")
  assert_eq $'tool=db\narg=lspatches' "$content" || return 1
  content=$(<"$log_dir/grid")
  assert_eq $'tool=grid\narg=lspatches' "$content" || return 1
  content=$(<"$log_dir/both")
  assert_contains "$content" $'tool=db\narg=lspatches' || return 1
  assert_contains "$content" $'tool=grid\narg=lspatches'
}

test_wrapper_argv_and_dgmgrl_input() {
  local home="$TMP_ROOT/wrapper-home" oracle_home="$TMP_ROOT/wrapper-oracle-home" fake_bin="$TMP_ROOT/wrapper-bin"
  local tool log content
  make_home "$home"
  mkdir -p "$oracle_home/bin" "$oracle_home/suptools/oratop" "$oracle_home/network/admin" "$fake_bin"
  for tool in sqlplus dgmgrl; do
    write_recorder "$oracle_home/bin/$tool"
  done
  write_recorder "$oracle_home/suptools/oratop/oratop"
  write_recorder "$fake_bin/sql"
  clean_bash "$home" PATH="$fake_bin:$CLEAN_PATH" -- -c '
    toolbox_root=$1 oracle_home=$2 log_dir=$3
    source "$toolbox_root/shell/init.bash"
    export ORACLE_UNQNAME=FIN_UNQ ORACLE_SID=FIN1 ORACLE_HOME="$oracle_home"
    export ORACLE_BASE=/u02/app/oracle TNS_ADMIN="$oracle_home/network/admin"
    EXATB_RECORD="$log_dir/sqlplus.log" exatb sqlplus "two words" --flag
    EXATB_RECORD="$log_dir/sqlcl.log" exatb sqlcl "two words" --flag
    EXATB_RECORD="$log_dir/oratop.log" exatb oratop "two words" --flag
    EXATB_RECORD="$log_dir/dgmgrl.log" exatb dg lag
  ' _ "$ROOT" "$oracle_home" "$TMP_ROOT" || return 1

  content=$(<"$TMP_ROOT/sqlplus.log")
  assert_eq $'arg=/\narg=as\narg=sysdba\narg=two words\narg=--flag' "$content" || return 1
  content=$(<"$TMP_ROOT/sqlcl.log")
  assert_eq $'arg=/\narg=as\narg=sysdba\narg=two words\narg=--flag' "$content" || return 1
  content=$(<"$TMP_ROOT/oratop.log")
  assert_eq $'arg=-f\narg=-r\narg=/\narg=as\narg=sysdba\narg=two words\narg=--flag' "$content" || return 1
  content=$(<"$TMP_ROOT/dgmgrl.log")
  assert_eq $'arg=/\narg=show configuration lag' "$content"
}

printf 'exatb fixture test suite (%s)\n\n' "$ROOT"
run_test 'Bash syntax (SQL is deliberately not Bash-parsed)' test_shell_syntax
run_test 'Packaged SQL names and metadata contract' test_sql_metadata
run_test 'Activation, aliases, PATH/SQLPATH, and idempotence' test_activation_and_idempotence
run_test 'Alias extension add/remove API and command inventory' test_alias_extensions
run_test 'Alias collision rolls activation back transactionally' test_alias_conflict_is_transactional
run_test 'Duplicate custom alias rolls activation back transactionally' test_duplicate_custom_alias_is_transactional
run_test 'Help/commands/version and usage exit status' test_help_commands_and_status
run_test 'Fixture env discovery is isolated; use mutates caller' test_env_database_listing_and_use
run_test 'Fake Grid home discovers local and remote node roles' test_node_discovery_and_roles
run_test 'Alert path/cd and validated --lines tail argv' test_alert_path_tail_lines_and_cd
run_test 'CRS status CDB/--all selection preserves caller env' test_crs_status_selection_options
run_test 'Patch inventory honors --db/--grid home selection' test_patch_home_selection_options
run_test 'Oracle wrappers preserve required argv and DG input' test_wrapper_argv_and_dgmgrl_input

printf '\nResult: %d passed, %d failed, %d skipped\n' "$PASS" "$FAIL" "$SKIP"
((FAIL == 0))
