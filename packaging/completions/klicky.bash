# shellcheck shell=bash
# Static completions for Klicky's Linux/macOS CLI. Never invoke Klicky from here.
# Keep this compatible with Bash 3.2, which macOS ships as /bin/bash.

# Set `children` to the subcommands of the command path in $1.
_klicky_children() {
    case $1 in
        '') children='quiet paths audio update start stop list validate-pack switch volume status pause resume service help' ;;
        quiet) children='status toggle-pause snooze cancel-snooze help' ;;
        audio) children='status outputs select follow-default retry help' ;;
        service) children='autostart enable disable start stop status help' ;;
        'service autostart') children='enable disable help' ;;
        *) children= ;;
    esac
}

# Suggest directories only. Readline quotes names itself when compopt is available.
_klicky_directories() {
    local directory partial=$1 quoted=
    if type compopt >/dev/null 2>&1; then
        compopt -o dirnames
        return
    fi
    # Bash 3.2 has no compopt, so quote each name here.
    case $partial in
        [\"\']*) quoted=1 partial=${partial#?} ;;
        *) partial=${partial//\\/} ;;
    esac
    while IFS= read -r directory; do
        [[ $quoted ]] || printf -v directory %q "$directory"
        COMPREPLY+=("$directory/")
    done < <(compgen -d -- "$partial")
}

_klicky() {
    local IFS=$' \t\n'
    local children command='' current='' ended='' helping='' line=$COMP_LINE
    local index operands=0 pending='' seen=' ' word
    local -a words
    words=()
    COMPREPLY=()

    # Bash 4 and newer split words at COMP_WORDBREAKS, such as the colon in an
    # opaque ID. Rejoin the pieces that have no whitespace between them.
    for ((index = 0; index <= COMP_CWORD; index++)); do
        word=${COMP_WORDS[index]}
        if [[ $index -gt 0 && $line != [[:space:]]* && ( -n $line || -z $word ) ]]; then
            words[${#words[@]}-1]+=$word
        else
            line=${line#"${line%%[![:space:]]*}"}
            words+=("$word")
        fi
        line=${line#"$word"}
    done

    for ((index = 1; index < ${#words[@]} - 1; index++)); do
        word=${words[index]}
        if [[ $pending ]]; then
            # A value can itself be --id, --backend or --.
            pending=
        elif [[ $ended ]]; then
            operands=$((operands + 1))
        elif [[ $word == -- ]]; then
            ended=1
        elif [[ $word == -* ]]; then
            seen+="${word%%=*} "
            [[ $command == 'audio select' && ( $word == --backend || $word == --id ) ]] && pending=$word
        else
            _klicky_children "$command"
            if [[ $operands -eq 0 && " $children " == *" $word "* ]]; then
                if [[ $word != help ]]; then
                    command="${command:+$command }$word"
                elif [[ $helping ]]; then
                    return
                else
                    helping=1
                fi
            else
                operands=$((operands + 1))
            fi
        fi
    done
    current=${words[${#words[@]}-1]}

    # Klicky prints help or its version and ignores the rest.
    case $seen in *' -h '* | *' --help '* | *' -V '* | *' --version '*) return ;; esac

    local options='' candidates=''
    if [[ $command == 'audio select' && ! $ended && ! $pending && $current == --backend=* ]]; then
        pending=--backend
        current=${current#*=}
    fi
    if [[ $pending ]]; then
        [[ $pending == --backend ]] || return
        case $OSTYPE in
            linux*) candidates=pulse-audio ;;
            darwin*) candidates=core-audio ;;
        esac
    else
        if [[ $command == validate-pack && ! $helping && $operands -eq 0 && ( $ended || $current != -* ) ]]; then
            _klicky_directories "$current"
            return
        fi
        [[ $ended ]] && return
        if [[ $operands -eq 0 ]]; then
            _klicky_children "$command"
            candidates=$children
        fi
        if [[ ! $helping && ( $current == -* || ( ! $candidates && $operands -eq 0 ) ) ]]; then
            case $command in
                paths | status) options=--json ;;
                start) options=--benchmark ;;
                validate-pack) options=--bounded ;;
                'audio select') options='--backend --id' ;;
                update)
                    options=--check
                    # --json requires --check and conflicts with --yes.
                    [[ $seen == *' --check '* && $seen != *' --yes '* ]] && options+=' --json'
                    [[ $seen == *' --json '* ]] || options+=' --yes'
                    ;;
            esac
            [[ $current == -* ]] && options+=' -h --help'
            [[ $current == -* && ! $command ]] && options+=' -V --version'
        fi
    fi

    for word in $candidates $options; do
        [[ $word == "$current"* && $seen != *" $word "* ]] && COMPREPLY+=("$word")
    done
}

complete -F _klicky klicky
