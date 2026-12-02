import Foundation

/// The shells whose prompt we can hook. Anything else runs as a classic terminal.
public enum ShellKind: String, CaseIterable, Sendable {
    case zsh, bash, fish

    /// From the program's file name (`/opt/homebrew/bin/fish`, `-zsh`).
    public init?(program: String) {
        var name = (program as NSString).lastPathComponent
        if name.hasPrefix("-") { name.removeFirst() }
        self.init(rawValue: name)
    }
}

/// The shell integration that makes the shell report its prompt (OSC 133 A/B/C/D), its folder and its context with the
/// session's token. Each shell is reached its own way, and the person's own startup files all still load:
/// - zsh starts with `ZDOTDIR` pointing at our folder; our `.zshenv` hands `ZDOTDIR` back, loads theirs, then the hooks.
/// - bash starts with our file as its `--rcfile`; it loads what a login shell would (`/etc/profile`, then the first of
///   `~/.bash_profile`, `~/.bash_login`, `~/.profile`), then the hooks. bash is then not a login shell (`logout`
///   does not work; `exit` does): the trick that keeps it one (`--posix` with `ENV`) does nothing in macOS's bash 3.2.
/// - fish finds our folder first in `XDG_DATA_DIRS` and loads its `vendor_conf.d` script before the person's config;
///   the script takes the folder back out and hooks fish's own events, so it works whatever the config does after.
public enum ShellIntegration {
    /// Writes the scripts for `shell` into `directory` (created if needed) and returns the environment it needs.
    /// `token` is the session's secret for context reports; the hook moves it out of the environment at once.
    /// `styleFile` is where the session writes its style (`writeStyle`); the hook reads it on every prompt.
    /// bash also needs `bashArguments(in:)`.
    public static func install(_ shell: ShellKind = .zsh, in directory: URL, environment: [String: String],
                               token: String? = nil, styleFile: URL? = nil) throws -> [String: String] {
        let folder = directory.appendingPathComponent(shell.rawValue, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        removeStaleStyleFiles(in: folder)
        var env = environment
        switch shell {
        case .zsh:
            try zshenv.write(to: folder.appendingPathComponent(".zshenv"), atomically: true, encoding: .utf8)
            try hooks.write(to: folder.appendingPathComponent("carrier.zsh"), atomically: true, encoding: .utf8)
            if let own = environment["ZDOTDIR"] { env["CARRIER_TERM_USER_ZDOTDIR"] = own }
            env["ZDOTDIR"] = folder.path
        case .bash:
            try bashHooks.write(to: folder.appendingPathComponent(bashRCName), atomically: true, encoding: .utf8)
        case .fish:
            let vendor = folder.appendingPathComponent("fish/vendor_conf.d", isDirectory: true)
            try FileManager.default.createDirectory(at: vendor, withIntermediateDirectories: true)
            try fishHooks.write(to: vendor.appendingPathComponent("carrier.fish"), atomically: true, encoding: .utf8)
            // Unset means fish's defaults; they stay searched after ours, and the script unsets it again.
            let own = environment["XDG_DATA_DIRS"].flatMap { $0.isEmpty ? nil : $0 }
            env["XDG_DATA_DIRS"] = ([folder.path] + [own ?? fishDefaultDataDirs]).joined(separator: ":")
            env["CARRIER_TERM_FISH_DIR"] = folder.path
            if own == nil { env["CARRIER_TERM_FISH_XDG_UNSET"] = "1" }
        }
        if let token { env["CARRIER_TERM_TOKEN"] = token }
        if let styleFile { env["CARRIER_TERM_STYLE_FILE"] = styleFile.path }
        return env
    }

    /// What bash is started with, instead of the login dash: our rcfile, which loads the person's files itself.
    public static func bashArguments(in directory: URL) -> [String] {
        ["--rcfile", directory.appendingPathComponent("bash/\(bashRCName)").path]
    }

    static let bashRCName = "carrier.bash"
    /// Where fish looks when `XDG_DATA_DIRS` is unset.
    static let fishDefaultDataDirs = "/usr/local/share:/usr/share"

    /// A session's style file is `style-<app pid>-<session id>`.
    static let styleFilePrefix = "style-"

    /// Style files a session could not remove (the app quit, or crashed): those of apps no longer running, and older
    /// ones without a pid. Another app's live sessions keep theirs.
    static func removeStaleStyleFiles(in folder: URL) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix(styleFilePrefix) {
            let owner = name.dropFirst(styleFilePrefix.count).split(separator: "-").first.flatMap { pid_t($0) }
            if let owner, kill(owner, 0) == 0 || errno == EPERM { continue }
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// Tells the session's shell which style it runs in; it applies from the next prompt.
    static func writeStyle(_ style: TerminalStyle, to file: URL) throws {
        try style.rawValue.write(to: file, atomically: true, encoding: .utf8)
    }

    static let zshenv = #"""
    # Carrier terminal: give ZDOTDIR back, load the person's .zshenv, then the hooks.
    if [[ -n "${CARRIER_TERM_USER_ZDOTDIR-}" ]]; then
      ZDOTDIR="$CARRIER_TERM_USER_ZDOTDIR"
    else
      unset ZDOTDIR
    fi
    unset CARRIER_TERM_USER_ZDOTDIR
    _carrier_hooks="${${(%):-%x}:A:h}/carrier.zsh"
    [[ -f "${ZDOTDIR:-$HOME}/.zshenv" ]] && source "${ZDOTDIR:-$HOME}/.zshenv"
    [[ -o interactive && -f "$_carrier_hooks" ]] && source "$_carrier_hooks"
    unset _carrier_hooks

    """#

    static let hooks = #"""
    # Carrier terminal shell integration: OSC 133 prompt marks and OSC 7 working directory.
    [[ -n "${_carrier_loaded-}" ]] && return
    typeset -g _carrier_loaded=1 _carrier_running=
    # The session's secret stays in this shell only: no command it runs inherits it.
    typeset -g _carrier_token=${CARRIER_TERM_TOKEN-}
    unset CARRIER_TERM_TOKEN
    typeset -gA _carrier_reported
    typeset -g _carrier_style_file=${CARRIER_TERM_STYLE_FILE-}
    unset CARRIER_TERM_STYLE_FILE
    typeset -g _carrier_mark_b=$'%{\e]133;B\a%}' _carrier_user_ps1= _carrier_user_rps1= _carrier_hidden=

    # Percent-encodes byte by byte, so any UTF-8 survives.
    _carrier_urlencode() {
      emulate -L zsh
      setopt no_multibyte
      local LC_ALL=C str=$1 out= c hex i
      for (( i = 1; i <= ${#str}; i++ )); do
        c=${str[i]}
        if [[ $c == [a-zA-Z0-9._~/-] ]]; then
          out+=$c
        else
          printf -v hex '%%%02X' "'$c"
          out+=$hex
        fi
      done
      print -rn -- "$out"
    }

    # The variables the terminal reads (the context chips, the history file, the folder), sent only when they changed
    # (empty: unset). The folder goes this way too, with the token: an OSC 7 can come from any output.
    _carrier_report() {
      emulate -L zsh
      [[ -n $_carrier_token ]] || return
      local name value
      for name in PATH VIRTUAL_ENV CONDA_DEFAULT_ENV AWS_PROFILE KUBECONFIG HISTFILE PWD; do
        value=${(P)name-}
        [[ ${_carrier_reported[$name]-__never__} == "$value" ]] && continue
        _carrier_reported[$name]=$value
        [[ $value == *[$'\a\e']* ]] && continue
        print -rn -- $'\e]6973;'"${_carrier_token};${name}=${value}"$'\a'
      done
    }

    # Every hook runs under zsh's default options (emulate -L), whatever the person's dotfiles set: ksh_arrays would
    # make arrays read as their first element, err_exit would end the shell on a failed command.
    _carrier_precmd() {
      local ret=$?
      emulate -L zsh
      if [[ -n $_carrier_running ]]; then
        print -n "\e]133;D;$ret\a"
        _carrier_running=
      fi
      print -n "\e]7;file://${HOST}$(_carrier_urlencode "$PWD")\a"
      _carrier_report
      print -n "\e]133;A\a"
    }

    # Last in precmd, after the theme built its prompt. In the carrier style the terminal draws its own prompt, so the
    # shell's is set aside (only in this shell: the dotfiles are untouched) and given back in the classic style.
    # Either way B marks where typing starts.
    _carrier_prompt() {
      emulate -L zsh
      local style=classic
      [[ -n $_carrier_style_file && -r $_carrier_style_file ]] && style=$(<$_carrier_style_file)
      if [[ $style == carrier ]]; then
        if [[ $PS1 != $_carrier_mark_b ]]; then
          _carrier_user_ps1=$PS1
          _carrier_user_rps1=${RPROMPT-}
        fi
        PS1=$_carrier_mark_b
        RPROMPT=
        _carrier_hidden=1
      else
        if [[ -n $_carrier_hidden ]]; then
          PS1=$_carrier_user_ps1
          RPROMPT=$_carrier_user_rps1
          _carrier_hidden=
        fi
        [[ $PS1 == *$'\e]133;B'* ]] || PS1+=$_carrier_mark_b
      fi
    }

    # The command goes twice: with the token (so the terminal knows it is the shell's and not some output's), then in
    # the OSC 133 C every terminal reads.
    _carrier_preexec() {
      emulate -L zsh
      _carrier_running=1
      local url=$(_carrier_urlencode "$1")
      [[ -n $_carrier_token ]] && print -rn -- $'\e]6973;'"${_carrier_token};CMD=${url}"$'\a'
      print -n "\e]133;C;cmdline_url=${url}\a"
    }

    # The first prompt only: zsh runs that prompt's precmd functions from a copy of the list taken before ours was
    # set up, so a theme's precmd runs after `_carrier_prompt` and its PS1 wins. Applied again once the line editor
    # starts, and the prompt redrawn if that changed it. It stays hooked and does nothing after: removing the last
    # line-init hook leaves zsh's dispatcher returning 1, which ends a shell with err_exit set.
    typeset -g _carrier_first_line_done=
    _carrier_first_line() {
      emulate -L zsh
      [[ -n $_carrier_first_line_done ]] && return 0
      _carrier_first_line_done=1
      local before=$PS1
      _carrier_prompt
      [[ $PS1 == $before ]] || zle reset-prompt
      return 0
    }

    # Runs once, after the person's .zshrc: our precmd goes first so `$?` is still the command's.
    _carrier_first_precmd() {
      local ret=$?
      emulate -L zsh
      precmd_functions=(${precmd_functions:#_carrier_first_precmd})
      precmd_functions=(_carrier_precmd $precmd_functions _carrier_prompt)
      preexec_functions+=(_carrier_preexec)
      if autoload -Uz add-zle-hook-widget 2>/dev/null; then
        zle -N _carrier_first_line
        add-zle-hook-widget line-init _carrier_first_line
      fi
      (exit $ret)
      _carrier_precmd
      _carrier_prompt
    }
    precmd_functions+=(_carrier_first_precmd)

    """#

    static let bashHooks = #"""
    # Carrier terminal: bash starts with this as its rcfile (`--rcfile`). It loads what a login shell would, then the
    # hooks: OSC 133 prompt marks, OSC 7 and the token-checked reports. Written for bash 3.2 (macOS) and later.
    if [ -r /etc/profile ]; then . /etc/profile; fi
    for _carrier_file in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
      if [ -r "$_carrier_file" ]; then . "$_carrier_file"; break; fi
    done
    unset _carrier_file

    if [[ -z "${_carrier_loaded-}" && $- == *i* ]]; then
    _carrier_loaded=1
    _carrier_running=
    _carrier_ready=
    # The session's secret stays in this shell only: no command it runs inherits it.
    _carrier_token=${CARRIER_TERM_TOKEN-}
    unset CARRIER_TERM_TOKEN
    _carrier_style_file=${CARRIER_TERM_STYLE_FILE-}
    unset CARRIER_TERM_STYLE_FILE
    _carrier_mark_b='\[\e]133;B\a\]'
    _carrier_user_ps1=
    _carrier_hidden=
    # What goes out with the next prompt (D, OSC 7, the reports, A), waiting until bash draws it.
    _carrier_marks=

    # Percent-encodes byte by byte, so any UTF-8 survives; runs of safe characters go out at once. A long line goes to
    # perl (macOS has it): in bash each step copies the rest of the line. bash 3.2 reads a byte above 127 as negative.
    _carrier_urlencode() {
      local LC_ALL=C str=$1 out= safe c hex n
      if (( ${#str} > 2048 )) && command -v perl >/dev/null 2>&1; then
        perl -e 'print join "", map { /[A-Za-z0-9._~\/-]/ ? $_ : sprintf("%%%02X", ord) } split //, $ARGV[0]' -- "$str"
        return
      fi
      while [[ -n $str ]]; do
        safe=${str%%[!a-zA-Z0-9._~/-]*}
        out+=$safe
        str=${str:${#safe}}
        [[ -n $str ]] || break
        c=${str:0:1}
        str=${str:1}
        printf -v n '%d' "'$c"
        (( n < 0 )) && (( n += 256 ))
        printf -v hex '%%%02X' "$n"
        out+=$hex
      done
      printf '%s' "$out"
    }

    # The variables the terminal reads, sent only when they changed (empty: unset), with the token: added to
    # _carrier_marks, since the terminal takes them only once the command has ended.
    _carrier_report() {
      [[ -n $_carrier_token ]] || return 0
      local name value seen report
      for name in PATH VIRTUAL_ENV CONDA_DEFAULT_ENV AWS_PROFILE KUBECONFIG HISTFILE PWD; do
        value=${!name-}
        seen=_carrier_seen_$name
        [[ ${!seen-__never__} == "$value" ]] && continue
        printf -v "$seen" '%s' "$value"
        [[ $value == *[$'\a\e']* ]] && continue
        printf -v report '\e]6973;%s;%s=%s\a' "$_carrier_token" "$name" "$value"
        _carrier_marks+=$report
      done
    }

    # First in PROMPT_COMMAND: the command's end, the folder, the reports and the prompt's start, all printed with the
    # prompt. bash also runs PROMPT_COMMAND between the lines of a command of several lines, without drawing a prompt:
    # nothing is printed then, and the terminal takes the next line's C, with no A before it, as the same command. `$?` is handed on to the person's own PROMPT_COMMAND.
    _carrier_precmd() {
      local ret=$? marks=
      _carrier_ready=
      _carrier_marks=
      if [[ -n $_carrier_running ]]; then
        printf -v _carrier_marks '\e]133;D;%s\a' "$ret"
        _carrier_running=
      fi
      printf -v marks '\e]7;file://%s%s\a' "${HOSTNAME-}" "$(_carrier_urlencode "$PWD")"
      _carrier_marks+=$marks
      _carrier_report
      _carrier_marks+=$'\e]133;A\a'
      return $ret
    }

    # Last in PROMPT_COMMAND, after a theme built PS1. In the carrier style the terminal draws its own prompt, so the
    # shell's is set aside (in this shell only) and given back in the classic style. Either way B marks where typing
    # starts. Then the next command read is the person's.
    _carrier_prompt() {
      local ret=$? style=classic own
      [[ -n $_carrier_style_file && -r $_carrier_style_file ]] && style=$(<"$_carrier_style_file")
      # The person's prompt, without what we put in it last time (wherever it went: a venv puts "(venv) " before it).
      own=${PS1//"$_carrier_lead"/}
      own=${own//"$_carrier_mark_b"/}
      if [[ $style == carrier ]]; then
        [[ -z $_carrier_hidden ]] && _carrier_user_ps1=$own
        own=
        _carrier_hidden=1
      elif [[ -n $_carrier_hidden ]]; then
        own=$_carrier_user_ps1
        _carrier_hidden=
      fi
      if shopt -q promptvars; then
        PS1=$_carrier_lead$own$_carrier_mark_b
      else
        # Without promptvars the prompt cannot carry the marks: printed now, which a command of several lines splits.
        printf '%s' "$_carrier_marks"
        PS1=$own$_carrier_mark_b
      fi
      [[ -n $_carrier_own_trap ]] && _carrier_wrap_prompt_command
      _carrier_ready=1
      return $ret
    }
    # The waiting marks, printed with the prompt (and again if it is redrawn, which marks nothing new).
    _carrier_lead='\[${_carrier_marks}\]'

    # The number of history's newest entry, empty without one.
    _carrier_history_number() {
      local entry
      entry=$(HISTTIMEFORMAT= builtin history 1 2>/dev/null)
      entry=${entry#"${entry%%[![:space:]]*}"}
      printf '%s' "${entry%%[!0-9]*}"
    }
    _carrier_histnum=$(_carrier_history_number)

    # The command line about to run is history's new entry: what was typed, whole. With no new entry (history off, or a
    # line it skips: one starting with a space, a repeat) there is only what bash is about to run, which may be part of
    # the line: that one goes in the C, but is not reported as the shell's, so it is neither remembered nor run again.
    _carrier_preexec() {
      local line=$1 entry number url trusted=
      number=$(_carrier_history_number)
      if [[ -n $number && $number != "$_carrier_histnum" ]]; then
        _carrier_histnum=$number
        entry=$(HISTTIMEFORMAT= builtin history 1 2>/dev/null)
        entry=${entry#"${entry%%[![:space:]]*}"}
        entry=${entry#"$number"}
        line=${entry#"${entry%%[![:space:]]*}"}
        trusted=1
      fi
      _carrier_running=1
      url=$(_carrier_urlencode "$line")
      [[ -n $_carrier_token && -n $trusted ]] && printf '\e]6973;%s;CMD=%s\a' "$_carrier_token" "$url"
      printf '\e]133;C;cmdline_url=%s\a' "$url"
    }

    # Runs before every command bash runs. Only the first one after a prompt is the person's: PROMPT_COMMAND's own
    # commands and completion functions are not. Always returns 0: with extdebug a failing trap skips the command.
    _carrier_debug() {
      [[ -n $_carrier_ready && -z ${COMP_LINE-} ]] || return 0
      # With functrace (set -T, extdebug) the trap also runs inside functions, ours included: only the top level counts.
      (( ${#FUNCNAME[@]} > 1 )) && return 0
      _carrier_ready=
      [[ $BASH_COMMAND == _carrier_precmd* ]] && return 0
      _carrier_preexec "$BASH_COMMAND"
      return 0
    }

    # Ours first and last in PROMPT_COMMAND (a string, or bash 5.1's array), the person's in between: again on each prompt,
    # since something sourced later (direnv, a profile read twice) can put its own before ours. Lines, not `;`: a
    # PROMPT_COMMAND that ends in `;` or in a comment stays valid.
    _carrier_wrap_prompt_command() {
      if [[ "$(declare -p PROMPT_COMMAND 2>/dev/null)" == "declare -a"* ]]; then
        local last=$(( ${#PROMPT_COMMAND[@]} - 1 )) part own=()
        [[ ${PROMPT_COMMAND[0]-} == _carrier_precmd && ${PROMPT_COMMAND[last]-} == _carrier_prompt ]] && return 0
        for part in "${PROMPT_COMMAND[@]}"; do
          [[ $part == _carrier_precmd || $part == _carrier_prompt ]] || own+=("$part")
        done
        PROMPT_COMMAND=(_carrier_precmd ${own[@]+"${own[@]}"} _carrier_prompt)
      else
        local nl=$'\n' own=${PROMPT_COMMAND-}
        [[ $own == "_carrier_precmd${nl}"*"${nl}_carrier_prompt" ]] && return 0
        own=${own//"_carrier_precmd${nl}"/}
        own=${own//"${nl}_carrier_prompt"/}
        PROMPT_COMMAND="_carrier_precmd${nl}${own}${nl}_carrier_prompt"
      fi
    }

    # bash-preexec (atuin, starship's transient prompts) already owns the DEBUG trap: join its lists instead.
    _carrier_own_trap=
    if [[ -n ${bash_preexec_imported-}${__bp_imported-} ]]; then
      _carrier_bp_preexec() { _carrier_preexec "$1"; }
      precmd_functions=(_carrier_precmd ${precmd_functions[@]+"${precmd_functions[@]}"} _carrier_prompt)
      preexec_functions+=(_carrier_bp_preexec)
    else
      _carrier_own_trap=1
      # A trap the person had runs after ours; `trap -p` quotes it, and only eval reads that back exactly.
      eval "_carrier_trap_words=($(trap -p DEBUG))"
      _carrier_user_trap=${_carrier_trap_words[2]-}
      unset _carrier_trap_words
      if [[ -n $_carrier_user_trap ]]; then
        trap '_carrier_debug; eval "$_carrier_user_trap"' DEBUG
      else
        trap '_carrier_debug' DEBUG
      fi
      _carrier_wrap_prompt_command
    fi
    fi

    """#

    static let fishHooks = #"""
    # Carrier terminal shell integration for fish: OSC 133 prompt marks, OSC 7 and the token-checked reports.
    # fish loads this from vendor_conf.d, before the person's config, because our folder was put first in XDG_DATA_DIRS.
    # Our folder out of XDG_DATA_DIRS again, so nothing this shell starts sees it; first, so a fish that is not
    # interactive (a script) cleans up too.
    if set -q CARRIER_TERM_FISH_DIR
        if set -q CARRIER_TERM_FISH_XDG_UNSET
            set -e XDG_DATA_DIRS
        else
            set -l dirs
            for dir in (string split : -- "$XDG_DATA_DIRS")
                test "$dir" = "$CARRIER_TERM_FISH_DIR"; or set -a dirs $dir
            end
            set -gx XDG_DATA_DIRS (string join : -- $dirs)
        end
        set -e CARRIER_TERM_FISH_DIR
        set -e CARRIER_TERM_FISH_XDG_UNSET
    end

    # The session's secret stays in this shell only: no command it runs inherits it.
    set -g _carrier_token "$CARRIER_TERM_TOKEN"
    set -e CARRIER_TERM_TOKEN
    set -g _carrier_style_file "$CARRIER_TERM_STYLE_FILE"
    set -e CARRIER_TERM_STYLE_FILE

    status is-interactive; or exit
    set -q _carrier_loaded; and exit
    set -g _carrier_loaded 1
    set -g _carrier_running
    set -g _carrier_last_status 0

    function _carrier_urlencode
        string escape --style=url -- $argv[1]
    end

    function _carrier_style
        if test -n "$_carrier_style_file" -a -r "$_carrier_style_file"
            read -l style <"$_carrier_style_file"
            echo $style
        else
            echo classic
        end
    end

    # fish keeps its history in a file of its own; the editor reads it from here.
    function _carrier_history_file
        test -n "$fish_history"; or set -l fish_history fish
        test "$fish_history" = default; and set fish_history fish
        set -l data ~/.local/share
        set -q XDG_DATA_HOME; and test -n "$XDG_DATA_HOME"; and set data $XDG_DATA_HOME
        echo "$data/fish/$fish_history"_history
    end

    # The variables the terminal reads, sent only when they changed (empty: unset), with the token.
    function _carrier_report
        test -n "$_carrier_token"; or return 0
        for name in PATH VIRTUAL_ENV CONDA_DEFAULT_ENV AWS_PROFILE KUBECONFIG HISTFILE PWD
            set -l value
            switch $name
                case PATH
                    set value (string join : -- $PATH)
                case HISTFILE
                    set value (_carrier_history_file)
                case '*'
                    set -q $name; and set value (string join ' ' -- $$name)
            end
            set -l seen _carrier_seen_$name
            set -q $seen; and test "$$seen" = "$value"; and continue
            set -g $seen "$value"
            string match -q -r '[\x07\x1b]' -- "$value"; and continue
            printf '\e]6973;%s;%s=%s\a' "$_carrier_token" $name "$value"
        end
    end

    function _carrier_postexec --on-event fish_postexec
        set -g _carrier_last_status $status
    end

    # The command goes twice: with the token (so the terminal knows it is the shell's), then in the OSC 133 C.
    function _carrier_preexec --on-event fish_preexec
        set -g _carrier_running 1
        set -l url (_carrier_urlencode "$argv[1]")
        test -n "$_carrier_token"; and printf '\e]6973;%s;CMD=%s\a' "$_carrier_token" "$url"
        printf '\e]133;C;cmdline_url=%s\a' "$url"
    end

    function _carrier_return
        return $argv[1]
    end

    # Before each prompt: the command's end, the folder, the reports, the prompt's start. The first time, after the
    # person's config has defined its prompt, ours goes around it: in the carrier style the terminal draws its own prompt,
    # so theirs is not drawn (and given back in the classic style). Either way B marks where typing starts.
    function _carrier_on_prompt --on-event fish_prompt
        if test -n "$_carrier_running"
            printf '\e]133;D;%s\a' $_carrier_last_status
            set -g _carrier_running
        end
        printf '\e]7;file://%s%s\a' "$hostname" (_carrier_urlencode "$PWD")
        _carrier_report
        printf '\e]133;A\a'
        set -q _carrier_wrapped; and return
        set -g _carrier_wrapped 1
        functions -q fish_prompt; and functions -c fish_prompt _carrier_user_prompt
        functions -q fish_right_prompt; and functions -c fish_right_prompt _carrier_user_right_prompt
        function fish_prompt
            set -l last $status
            if test (_carrier_style) != carrier; and functions -q _carrier_user_prompt
                _carrier_return $last
                _carrier_user_prompt
            end
            printf '\e]133;B\a'
        end
        function fish_right_prompt
            set -l last $status
            if test (_carrier_style) != carrier; and functions -q _carrier_user_right_prompt
                _carrier_return $last
                _carrier_user_right_prompt
            end
        end
    end

    """#
}
