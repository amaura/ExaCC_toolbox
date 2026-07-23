# Bash completion for the exatb shell function and executable.
# COMPREPLY intentionally consumes the word list produced by compgen.
# shellcheck disable=SC2207

_exatb_completion() {
    local cur env_dir file base candidates=
    COMPREPLY=()
    cur=${COMP_WORDS[COMP_CWORD]}

    if (( COMP_CWORD == 1 )); then
        COMPREPLY=( $(compgen -W 'help commands version dbs nodes env doctor use alert dg sqlplus sqlcl oratop db services adr patches' -- "$cur") )
        return 0
    fi

    case ${COMP_WORDS[1]} in
        alert)
            if (( COMP_CWORD == 2 )); then
                COMPREPLY=( $(compgen -W 'path tail cd tail-all' -- "$cur") )
            elif (( COMP_CWORD == 3 )) && [[ ${COMP_WORDS[2]} == tail || ${COMP_WORDS[2]} == tail-all ]]; then
                COMPREPLY=( $(compgen -W '--lines' -- "$cur") )
            fi
            ;;
        dg)
            (( COMP_CWORD == 2 )) && COMPREPLY=( $(compgen -W 'lag' -- "$cur") )
            ;;
        db)
            (( COMP_CWORD == 2 )) && COMPREPLY=( $(compgen -W 'status' -- "$cur") )
            if (( COMP_CWORD == 3 )) && [[ ${COMP_WORDS[2]} == status ]]; then
                candidates=--all
                env_dir=${EXATB_ENV_DIR:-/home/oracle}
                if [[ -d $env_dir ]]; then
                    while IFS= read -r file; do
                        base=${file##*/}; base=${base%.env}
                        candidates="$candidates $base"
                    done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print | LC_ALL=C sort)
                fi
                COMPREPLY=( $(compgen -W "$candidates" -- "$cur") )
            fi
            ;;
        adr)
            (( COMP_CWORD == 2 )) && COMPREPLY=( $(compgen -W 'homes problems incidents' -- "$cur") )
            ;;
        use)
            if (( COMP_CWORD == 2 )); then
                env_dir=${EXATB_ENV_DIR:-/home/oracle}
                if [[ -d $env_dir ]]; then
                    while IFS= read -r file; do
                        base=${file##*/}; base=${base%.env}
                        candidates="$candidates $base"
                    done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print | LC_ALL=C sort)
                fi
                COMPREPLY=( $(compgen -W "$candidates" -- "$cur") )
            fi
            ;;
        services)
            if (( COMP_CWORD == 2 )); then
                candidates=--all
                env_dir=${EXATB_ENV_DIR:-/home/oracle}
                if [[ -d $env_dir ]]; then
                    while IFS= read -r file; do
                        base=${file##*/}; base=${base%.env}
                        candidates="$candidates $base"
                    done < <(find "$env_dir" -maxdepth 1 -type f -name '*.env' -print | LC_ALL=C sort)
                fi
                COMPREPLY=( $(compgen -W "$candidates" -- "$cur") )
            fi
            ;;
        patches)
            (( COMP_CWORD == 2 )) && COMPREPLY=( $(compgen -W '--db --grid' -- "$cur") )
            ;;
    esac
}

complete -F _exatb_completion exatb 2>/dev/null || true
