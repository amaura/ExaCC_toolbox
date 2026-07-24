#!/usr/bin/env bash

# Compare the unique bug fixes installed in two Oracle Homes.
# Exit codes: 0 = all old fixes are present, 1 = fixes are missing, 2 = error.

set -u

PROGRAM_NAME=${0##*/}

usage() {
    printf 'Usage: %s OLD_ORACLE_HOME NEW_ORACLE_HOME\n' "$PROGRAM_NAME" >&2
}

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    exit 2
}

validate_oracle_home() {
    label=$1
    home=$2

    if [ ! -d "$home" ]; then
        fail "$label Oracle Home is not a directory: $home"
    fi
    if [ ! -x "$home/OPatch/opatch" ]; then
        fail "$label OPatch executable was not found or is not executable: $home/OPatch/opatch"
    fi
}

# Convert an OPatch bugs-fixed table into sorted, unique BUG<TAB>DESCRIPTION rows.
# The Description column is discovered from the table header so localized date
# widths and different OPatch releases do not affect description extraction.
parse_inventory() {
    input_file=$1
    output_file=$2
    unsorted_file=$output_file.unsorted

    awk '
        function trim(value) {
            sub(/^[[:space:]]+/, "", value)
            sub(/[[:space:]]+$/, "", value)
            return value
        }

        function append_description(value) {
            value = trim(value)
            if (value == "")
                return
            if (description == "")
                description = value
            else
                description = description " " value
        }

        function flush_bug() {
            if (current_bug == "")
                return
            if (!(current_bug in emitted)) {
                gsub(/[[:space:]]+/, " ", description)
                gsub(/\t/, " ", description)
                print current_bug "\t" trim(description)
                emitted[current_bug] = 1
            }
            current_bug = ""
            description = ""
        }

        {
            if ($0 ~ /[^[:space:]]/)
                last_nonblank = $0

            if ($0 == "List of Bugs fixed by Installed Patches:") {
                found_section = 1
                in_section = 1
                next
            }

            if (in_section && !found_header &&
                $0 ~ /^[[:space:]]*Bug[[:space:]]+/ &&
                index($0, "Description") > 0) {
                description_column = index($0, "Description")
                found_header = 1
                next
            }

            if (in_section && found_header && !found_separator) {
                if ($0 ~ /^[[:space:]-]+$/ && index($0, "-") > 0)
                    found_separator = 1
                next
            }

            if (!in_section || !found_separator || finished_table)
                next

            if ($0 ~ /^-+[[:space:]]*$/) {
                flush_bug()
                finished_table = 1
                next
            }

            # Bug IDs occupy the first column. Requiring column 1 prevents an
            # indented continuation such as "19.28 ..." from becoming a bug.
            if ($0 ~ /^[0-9]+[[:space:]]+/) {
                flush_bug()
                match($0, /^[0-9]+/)
                current_bug = substr($0, RSTART, RLENGTH)
                current_bug = trim(current_bug)
                description = ""
                append_description(substr($0, description_column))
                found_data_or_empty_table = 1
                next
            }

            if (current_bug != "" && length($0) >= description_column) {
                prefix = substr($0, 1, description_column - 1)
                if (prefix ~ /^[[:space:]]*$/)
                    append_description(substr($0, description_column))
            }
        }

        END {
            flush_bug()
            if (!found_section || !found_header || !found_separator ||
                !finished_table || last_nonblank !~ /^OPatch succeeded\.[[:space:]]*$/)
                exit 2
        }
    ' "$input_file" > "$unsorted_file"
    parse_status=$?

    if [ "$parse_status" -ne 0 ]; then
        rm -f "$unsorted_file" "$output_file"
        return 2
    fi

    LC_ALL=C sort -n -k1,1 "$unsorted_file" > "$output_file"
    sort_status=$?
    rm -f "$unsorted_file"
    return "$sort_status"
}

write_error_report() {
    report_file=$1
    old_command_status=$2
    new_command_status=$3
    old_parse_status=$4
    new_parse_status=$5

    {
        printf '%s\n' 'Oracle Home Bug-Fix Comparison'
        printf '%s\n' '================================'
        printf 'Result              : ERROR\n'
        printf 'Old Oracle Home     : %s\n' "$OLD_ORACLE_HOME"
        printf 'New Oracle Home     : %s\n' "$NEW_ORACLE_HOME"
        printf 'Artifacts directory : %s\n' "$ARTIFACT_DIR"
        printf '\n'
        printf 'Old OPatch exit     : %s\n' "$old_command_status"
        printf 'New OPatch exit     : %s\n' "$new_command_status"
        printf 'Old parse status    : %s\n' "$old_parse_status"
        printf 'New parse status    : %s\n' "$new_parse_status"
        printf '\nAt least one inventory could not be collected or parsed safely.\n'
        printf 'Review old_opatch.out and new_opatch.out in the artifacts directory.\n'
    } > "$report_file"
}

if [ "$#" -ne 2 ]; then
    usage
    exit 2
fi

OLD_ORACLE_HOME=$1
NEW_ORACLE_HOME=$2

validate_oracle_home "Old" "$OLD_ORACLE_HOME"
validate_oracle_home "New" "$NEW_ORACLE_HOME"

ARTIFACT_DIR=$(mktemp -d /tmp/opatch_compare.XXXXXX) ||
    fail "could not create a temporary artifacts directory under /tmp"

OLD_RAW=$ARTIFACT_DIR/old_opatch.out
NEW_RAW=$ARTIFACT_DIR/new_opatch.out
OLD_BUGS=$ARTIFACT_DIR/old_bugs.tsv
NEW_BUGS=$ARTIFACT_DIR/new_bugs.tsv
REPORT=$ARTIFACT_DIR/comparison_report.txt

printf 'Artifacts directory: %s\n' "$ARTIFACT_DIR"
printf 'Collecting old Oracle Home inventory...\n'
ORACLE_HOME=$OLD_ORACLE_HOME "$OLD_ORACLE_HOME/OPatch/opatch" \
    lsinventory -bugs_fixed > "$OLD_RAW" 2>&1
OLD_OPATCH_STATUS=$?

printf 'Collecting new Oracle Home inventory...\n'
ORACLE_HOME=$NEW_ORACLE_HOME "$NEW_ORACLE_HOME/OPatch/opatch" \
    lsinventory -bugs_fixed > "$NEW_RAW" 2>&1
NEW_OPATCH_STATUS=$?

OLD_PARSE_STATUS=skipped
NEW_PARSE_STATUS=skipped

if [ "$OLD_OPATCH_STATUS" -eq 0 ]; then
    parse_inventory "$OLD_RAW" "$OLD_BUGS"
    OLD_PARSE_STATUS=$?
fi
if [ "$NEW_OPATCH_STATUS" -eq 0 ]; then
    parse_inventory "$NEW_RAW" "$NEW_BUGS"
    NEW_PARSE_STATUS=$?
fi

if [ "$OLD_OPATCH_STATUS" -ne 0 ] || [ "$NEW_OPATCH_STATUS" -ne 0 ] ||
   [ "$OLD_PARSE_STATUS" != 0 ] || [ "$NEW_PARSE_STATUS" != 0 ]; then
    write_error_report "$REPORT" "$OLD_OPATCH_STATUS" "$NEW_OPATCH_STATUS" \
        "$OLD_PARSE_STATUS" "$NEW_PARSE_STATUS"
    cat "$REPORT"
    exit 2
fi

awk -v old_file="$OLD_BUGS" \
    -v new_file="$NEW_BUGS" \
    -v old_home="$OLD_ORACLE_HOME" \
    -v new_home="$NEW_ORACLE_HOME" \
    -v artifact_dir="$ARTIFACT_DIR" '
    function load_file(file, values, descriptions, order,    line, tab, id, text, count) {
        count = 0
        while ((getline line < file) > 0) {
            tab = index(line, "\t")
            if (tab > 0) {
                id = substr(line, 1, tab - 1)
                text = substr(line, tab + 1)
            } else {
                id = line
                text = ""
            }
            if (!(id in values)) {
                values[id] = 1
                descriptions[id] = text
                order[++count] = id
            }
        }
        close(file)
        return count
    }

    BEGIN {
        old_count = load_file(old_file, old, old_description, old_order)
        new_count = load_file(new_file, new, new_description, new_order)

        missing_count = 0
        for (i = 1; i <= old_count; i++) {
            id = old_order[i]
            if (!(id in new))
                missing[++missing_count] = id
        }

        new_only_count = 0
        for (i = 1; i <= new_count; i++) {
            id = new_order[i]
            if (!(id in old))
                new_only_count++
        }

        result = (missing_count == 0 ? "PASS" : "FAIL")

        print "Oracle Home Bug-Fix Comparison"
        print "================================"
        printf "Result              : %s\n", result
        printf "Old Oracle Home     : %s\n", old_home
        printf "New Oracle Home     : %s\n", new_home
        printf "Artifacts directory : %s\n", artifact_dir
        print ""
        printf "Unique bugs in old  : %d\n", old_count
        printf "Unique bugs in new  : %d\n", new_count
        printf "Additional in new   : %d\n", new_only_count
        printf "Missing from new    : %d\n", missing_count
        printf "Net count change    : %+d\n", new_count - old_count

        if (missing_count == 0) {
            print ""
            print "The new Oracle Home contains every bug fix found in the old Oracle Home."
            exit 0
        }

        print ""
        print "Bugs missing from the new Oracle Home:"
        print ""
        print "BUG ID | DESCRIPTION"
        print "-------+------------"
        for (i = 1; i <= missing_count; i++) {
            id = missing[i]
            text = old_description[id]
            if (text == "")
                text = "[no description provided]"
            printf "%s | %s\n", id, text
        }
        exit 1
    }
' > "$REPORT"
COMPARISON_STATUS=$?

cat "$REPORT"
exit "$COMPARISON_STATUS"
