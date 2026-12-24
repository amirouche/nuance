# Shared code for nuance. Sourced by ./nuance; POSIX sh only.
#
# Conventions:
# - Functions are named nuance_CLASS_NAME_VERB[_COMPLEMENT], e.g.
#   nuance_net_url_fetch.
# - No `local`: a function's temporaries are _nuance_CLASS_NAME_VAR
#   (or nuance_scheme_NAME_VAR in lib/schemes/NAME.sh) to avoid
#   clobbering. Upper case NUANCE_* variables are shared state.
# - Each scheme lives in lib/schemes/NAME.sh and defines, with NAME's
#   dashes turned into underscores, and the prefix nuance_scheme_NAME_:
#     stable              pinned stable version
#     requires            extra commands needed to build (optional)
#     install CHANNEL     build into $NUANCE_ROOT, cwd is the build dir
#     run ARGS...         run the implementation's main binary
#     exec ARGS...        run $NUANCE_PROGRAM with $NUANCE_DIRS
#     repl                start a REPL with $NUANCE_DIRS
#     version             print the implementation's version
#     explain_unsupported_channel CHANNEL
#                         optional: print why CHANNEL cannot be
#                         installed on this machine and return 0,
#                         or return 1 when it can

NUANCE_ISSUES=https://github.com/amirouche/nuance/issues
NUANCE_CHANNELS="stable git"
# Set by `nuance install --force` only, never from the environment.
NUANCE_FORCE=

nuance_ui_message_print() { printf '%s\n' "$*"; }
nuance_ui_error_print() { printf 'nuance: %s\n' "$*" >&2; }
nuance_ui_error_exit() { nuance_ui_error_print "$@"; exit 1; }

nuance_ui_usage_print() {
    cat <<EOF
usage:
  nuance shell [-- COMMAND ...]       start \$SHELL (or COMMAND) with nuance on PATH
  nuance available [--all | CHANNEL]  list the Schemes this machine supports
  nuance installed                    list installed Schemes
  nuance install [--force] SCHEME[@CHANNEL] ...
                                      build and install (CHANNEL: stable, git)
  nuance prefix                       print the install prefix
  nuance os                           print the detected OS family
  nuance deps [SCHEME ...]            print the system packages to build them
  nuance SCHEME[@CHANNEL] exec [DIRECTORY ...] PROGRAM [-- ARGUMENT ...]
  nuance SCHEME[@CHANNEL] repl [DIRECTORY ...]
  nuance SCHEME[@CHANNEL] check [DIRECTORY ...]
  nuance SCHEME[@CHANNEL] version
  nuance SCHEME[@CHANNEL] run [ARGUMENT ...]   run the raw implementation
  nuance all check [DIRECTORY ...]

environment:
  NUANCE_PREFIX   install prefix (default: \$HOME/.local/opt/nuance)
  NUANCE_JOBS     parallel build jobs (default: number of CPUs)
  NUANCE_VERBOSE  if set, show build output instead of only logging it
  NUANCE_KEEP_BUILD  if set, keep build trees under \$NUANCE_PREFIX/build
EOF
}

# --- environment -------------------------------------------------------

nuance_env_prefix_init() {
    : "${NUANCE_PREFIX:=${HOME:?HOME is not set}/.local/opt/nuance}"
    # Drop trailing slashes, refuse the root directory.
    while :; do
        case $NUANCE_PREFIX in
            */) NUANCE_PREFIX=${NUANCE_PREFIX%/} ;;
            *) break ;;
        esac
    done
    case $NUANCE_PREFIX in
        '') nuance_ui_error_exit "NUANCE_PREFIX must not be /" ;;
        /*) ;;
        *) nuance_ui_error_exit "NUANCE_PREFIX must be an absolute path: $NUANCE_PREFIX" ;;
    esac
    export NUANCE_PREFIX NUANCE_HOME NUANCE_SELF
}

nuance_scheme_all_list() { nuance_home_schemes_list; }

# nuance_scheme_spec_explain_unsupported SPEC: print why SPEC cannot be installed here and
# return 0, or return 1 when it can.
nuance_scheme_spec_explain_unsupported() (
    nuance_scheme_spec_select "$1"
    if command -v "nuance_scheme_${NUANCE_FN}_explain_unsupported_channel" >/dev/null 2>&1; then
        "nuance_scheme_${NUANCE_FN}_explain_unsupported_channel" "$NUANCE_CHANNEL"
    else
        return 1
    fi
)

# nuance available [--all | CHANNEL]: the Schemes whose CHANNEL
# (default: stable) can be installed on this machine, or all of them.
nuance_scheme_available_list() {
    _nuance_scheme_available_channel=${1:-stable}
    for _nuance_scheme_available_scheme in $(nuance_scheme_all_list); do
        if [ "$_nuance_scheme_available_channel" = --all ] \
                || ! nuance_scheme_spec_explain_unsupported "$_nuance_scheme_available_scheme@$_nuance_scheme_available_channel" >/dev/null; then
            printf '%s\n' "$_nuance_scheme_available_scheme"
        fi
    done
}

# Print the OS family used to pick system packages.
nuance_host_os_print() {
    case $(uname -s) in
        Linux)
            _nuance_host_os_ids=
            if [ -r /etc/os-release ]; then
                _nuance_host_os_ids=$(. /etc/os-release && printf '%s %s' "${ID:-}" "${ID_LIKE:-}")
            fi
            for _nuance_host_os_id in $_nuance_host_os_ids; do
                case $_nuance_host_os_id in
                    debian|ubuntu) echo debian; return ;;
                    fedora|rhel|centos) echo fedora; return ;;
                    alpine) echo alpine; return ;;
                    arch) echo arch; return ;;
                    opensuse*|suse|sles) echo suse; return ;;
                esac
            done
            echo linux ;;
        Darwin) echo macos ;;
        FreeBSD) echo freebsd ;;
        OpenBSD) echo openbsd ;;
        NetBSD) echo netbsd ;;
        *) uname -s | tr '[:upper:]' '[:lower:]' ;;
    esac
}

# Libraries from Homebrew, pkg or pkgsrc live outside the compiler's
# default search path: point the compilers and pkg-config at them, for
# builds and for Schemes that compile programs (cyclone, chicken).
nuance_host_toolchain_export() {
    case $(uname -s) in
        Darwin) _nuance_host_toolchain_pkg=$(brew --prefix 2>/dev/null) || _nuance_host_toolchain_pkg= ;;
        FreeBSD|OpenBSD|DragonFly) _nuance_host_toolchain_pkg=/usr/local ;;
        NetBSD) _nuance_host_toolchain_pkg=/usr/pkg ;;
        *) _nuance_host_toolchain_pkg= ;;
    esac
    [ -n "$_nuance_host_toolchain_pkg" ] && [ -d "$_nuance_host_toolchain_pkg/include" ] || return 0
    C_INCLUDE_PATH=$_nuance_host_toolchain_pkg/include${C_INCLUDE_PATH:+:$C_INCLUDE_PATH}
    CPLUS_INCLUDE_PATH=$_nuance_host_toolchain_pkg/include${CPLUS_INCLUDE_PATH:+:$CPLUS_INCLUDE_PATH}
    LIBRARY_PATH=$_nuance_host_toolchain_pkg/lib${LIBRARY_PATH:+:$LIBRARY_PATH}
    PKG_CONFIG_PATH=$_nuance_host_toolchain_pkg/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}
    export C_INCLUDE_PATH CPLUS_INCLUDE_PATH LIBRARY_PATH PKG_CONFIG_PATH
}

# Linux with musl libc, e.g. Alpine: glibc binaries do not run.
nuance_host_libc_check_musl() {
    [ "$(uname -s)" = Linux ] && ls /lib/ld-musl-* >/dev/null 2>&1
}

nuance_host_jobs_print() {
    if [ -n "${NUANCE_JOBS:-}" ]; then
        echo "$NUANCE_JOBS"
    else
        getconf _NPROCESSORS_ONLN 2>/dev/null \
            || sysctl -n hw.ncpu 2>/dev/null \
            || echo 1
    fi
}

# CFLAGS suffix that pins the C standard and demotes the warnings GCC
# 14+ turned into errors by default. Only flags the compiler accepts
# are kept: GCC 13 and older reject -Wno-error=return-mismatch
# outright ("no option '-Wreturn-mismatch'").
nuance_host_cflags_demote_print() {
    set -- -std=gnu17 \
        -Wno-error=implicit-int \
        -Wno-error=implicit-function-declaration \
        -Wno-error=return-mismatch \
        -Wno-error=old-style-definition
    _nuance_cflags=
    for _nuance_flag do
        if printf 'int main(void) { return 0; }\n' \
            | "${CC:-cc}" "$_nuance_flag" -x c -c -o /dev/null - 2>/dev/null; then
            _nuance_cflags="$_nuance_cflags $_nuance_flag"
        fi
    done
    printf '%s' "$_nuance_cflags"
}

nuance_host_command_check() { command -v "$1" >/dev/null 2>&1; }

# GNU make: called gmake on the BSDs.
nuance_host_make_run() {
    if nuance_host_command_check gmake; then gmake "$@"; else make "$@"; fi
}

# nuance_net_url_fetch URL FILE
nuance_net_url_fetch() {
    if nuance_host_command_check curl; then curl -fsSL -o "$2" "$1"
    elif nuance_host_command_check wget; then wget -q -O "$2" "$1"
    elif nuance_host_command_check fetch; then fetch -q -o "$2" "$1"
    elif [ "$(uname -s)" = OpenBSD ]; then ftp -o "$2" "$1"
    else nuance_ui_error_print "need curl, wget or fetch to download $1"; return 127
    fi
}

# nuance_file_sha256_check FILE SUM
nuance_file_sha256_check() {
    if nuance_host_command_check sha256sum; then _nuance_file_sha256_sum=$(sha256sum "$1")
    elif nuance_host_command_check shasum; then _nuance_file_sha256_sum=$(shasum -a 256 "$1")
    elif nuance_host_command_check sha256; then _nuance_file_sha256_sum=$(sha256 -q "$1")
    else nuance_ui_error_print "no sha256 tool, cannot verify $1"; return 1
    fi
    _nuance_file_sha256_sum=${_nuance_file_sha256_sum%% *}
    if [ "$_nuance_file_sha256_sum" != "$2" ]; then
        nuance_ui_error_print "checksum mismatch for $1: got $_nuance_file_sha256_sum, expected $2"
        return 1
    fi
}

# nuance_net_git_clone [--full] URL DIRECTORY [REF]: clone, of REF if given.
# Shallow unless --full, for servers that only speak dumb HTTP.
nuance_net_git_clone() {
    _nuance_net_git_shallow=yes
    if [ "$1" = --full ]; then
        _nuance_net_git_shallow=
        shift
    fi
    if [ $# -ge 3 ]; then
        set -- --branch "$3" "$1" "$2"
    fi
    if [ -n "$_nuance_net_git_shallow" ]; then
        git clone --quiet --depth=1 --recurse-submodules --shallow-submodules "$@"
    else
        git clone --quiet --recurse-submodules "$@"
    fi
}

# Unpack a .tar.gz into the current directory; `tar z` is not POSIX.
# o: do not restore the archive's owners, which fails for root in a
# user namespace (rootless chroots) and is pointless for build trees.
nuance_file_tarball_unpack() {
    gzip -dc "$1" | tar xof -
}

# nuance_net_tarball_fetch_and_unpack URL SHA256: download, verify and unpack in the cwd.
nuance_net_tarball_fetch_and_unpack() {
    _nuance_net_tarball_tarball=${1##*/}
    nuance_build_step_run "download $_nuance_net_tarball_tarball" nuance_net_url_fetch "$1" "$_nuance_net_tarball_tarball"
    nuance_build_step_run "verify checksum" nuance_file_sha256_check "$_nuance_net_tarball_tarball" "$2"
    nuance_build_step_run "unpack" nuance_file_tarball_unpack "$_nuance_net_tarball_tarball"
}

# nuance_build_git_print_version: marker text for a git build, run in its checkout.
nuance_build_git_print_version() {
    printf 'git-%s\n' "$(git rev-parse --short HEAD)"
}

# Quote one word for eval.
nuance_text_word_quote() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

# nuance_text_dirs_print_words FLAG [join]: print $NUANCE_DIRS as quoted shell words,
# "FLAG DIR ..." or with `join` "FLAGDIR ...". Use with eval and set --.
nuance_text_dirs_print_words() {
    _nuance_text_dirs_words=
    _nuance_text_dirs_ifs=$IFS
    IFS=:
    set -f
    for _nuance_text_dirs_dir in $NUANCE_DIRS; do
        if [ "${2:-}" = join ]; then
            _nuance_text_dirs_words="$_nuance_text_dirs_words $(nuance_text_word_quote "$1$_nuance_text_dirs_dir")"
        else
            _nuance_text_dirs_words="$_nuance_text_dirs_words $(nuance_text_word_quote "$1") $(nuance_text_word_quote "$_nuance_text_dirs_dir")"
        fi
    done
    set +f
    IFS=$_nuance_text_dirs_ifs
    printf '%s\n' "$_nuance_text_dirs_words"
}

# --- scheme selection --------------------------------------------------

# nuance_scheme_spec_select SCHEME[@CHANNEL]: load the scheme module and set
# NUANCE_SCHEME, NUANCE_CHANNEL, NUANCE_FN, NUANCE_ROOT.
nuance_scheme_spec_select() {
    case $1 in
        *@*) NUANCE_SCHEME=${1%%@*}; NUANCE_CHANNEL=${1#*@} ;;
        *) NUANCE_SCHEME=$1; NUANCE_CHANNEL=stable ;;
    esac
    case $NUANCE_CHANNEL in
        stable|git) ;;
        *) nuance_ui_error_exit "unknown channel '$NUANCE_CHANNEL' (expected: $NUANCE_CHANNELS)" ;;
    esac
    case $NUANCE_SCHEME in
        ''|*/*|.*) nuance_ui_error_exit "unknown scheme '$NUANCE_SCHEME'" ;;
    esac
    nuance_home_scheme_check "$NUANCE_SCHEME" \
        || nuance_ui_error_exit "unknown scheme '$NUANCE_SCHEME', see: nuance available"
    nuance_home_scheme_load "$NUANCE_SCHEME"
    NUANCE_FN=$(printf '%s' "$NUANCE_SCHEME" | tr - _)
    NUANCE_ROOT=$NUANCE_PREFIX/$NUANCE_SCHEME/$NUANCE_CHANNEL
    NUANCE_SPEC=$NUANCE_SCHEME@$NUANCE_CHANNEL
}

nuance_install_scheme_check() { [ -f "$NUANCE_ROOT/.nuance" ]; }

nuance_install_scheme_require() {
    nuance_install_scheme_check \
        || nuance_ui_error_exit "$NUANCE_SPEC is not installed, try: nuance install $NUANCE_SPEC"
}

nuance_install_scheme_list() {
    for _nuance_install_scheme_scheme in $(nuance_scheme_all_list); do
        for _nuance_install_scheme_channel in $NUANCE_CHANNELS; do
            _nuance_install_scheme_marker=$NUANCE_PREFIX/$_nuance_install_scheme_scheme/$_nuance_install_scheme_channel/.nuance
            if [ -f "$_nuance_install_scheme_marker" ]; then
                printf '%s@%s %s\n' "$_nuance_install_scheme_scheme" "$_nuance_install_scheme_channel" "$(cat "$_nuance_install_scheme_marker")"
            fi
        done
    done
}

# --- installation ------------------------------------------------------

# Build steps print one line each; the output goes to $NUANCE_LOG.
# nuance_build_step_run DESCRIPTION COMMAND ...
nuance_build_step_run() {
    _nuance_build_step_desc=$1
    shift
    printf '  - %s\n' "$_nuance_build_step_desc"
    printf '\n$ %s\n' "$*" >>"$NUANCE_LOG"
    if [ -n "${NUANCE_VERBOSE:-}" ]; then
        _nuance_build_step_status=$NUANCE_BUILD/.nuance-status
        { "$@" 2>&1; echo $? >"$_nuance_build_step_status"; } | tee -a "$NUANCE_LOG"
        _nuance_build_step_rc=$(cat "$_nuance_build_step_status")
    else
        "$@" >>"$NUANCE_LOG" 2>&1
        _nuance_build_step_rc=$?
    fi
    if [ "$_nuance_build_step_rc" -ne 0 ]; then
        nuance_build_failure_report "$_nuance_build_step_desc"
        exit 1
    fi
}

# nuance_deps_packages_list [SCHEME ...]: print the system packages listed for
# the current OS in deps/base and deps/SCHEME, on one line.
nuance_deps_packages_list() {
    _nuance_deps_packages_os=$(nuance_host_os_print)
    for _nuance_deps_packages_scheme in base "$@"; do
        nuance_home_file_check "deps/$_nuance_deps_packages_scheme" || continue
        nuance_home_file_print "deps/$_nuance_deps_packages_scheme" \
            | sed -n "s/^${_nuance_deps_packages_os}[[:space:]][[:space:]]*//p"
    done | tr ' ' '\n' | sed '/^$/d' | sort -u | tr '\n' ' ' | sed 's/ $//'
}

# nuance deps [SCHEME ...]: packages for this OS, for scripts and CI.
nuance_deps_packages_print() {
    for _nuance_deps_packages_scheme in "$@"; do
        nuance_home_scheme_check "$_nuance_deps_packages_scheme" \
            || nuance_ui_error_exit "unknown scheme '$_nuance_deps_packages_scheme', see: nuance available"
    done
    _nuance_deps_packages_pkgs=$(nuance_deps_packages_list "$@")
    [ -n "$_nuance_deps_packages_pkgs" ] || nuance_ui_error_exit "no package list for '$(nuance_host_os_print)', see deps/"
    printf '%s\n' "$_nuance_deps_packages_pkgs"
}

nuance_deps_manager_print_command() {
    case $1 in
        debian) echo "apt-get install" ;;
        fedora) echo "dnf install" ;;
        alpine) echo "apk add" ;;
        arch) echo "pacman -S --needed" ;;
        suse) echo "zypper install" ;;
        macos) echo "brew install" ;;
        freebsd) echo "pkg install" ;;
        openbsd) echo "pkg_add" ;;
        netbsd) echo "pkgin install" ;;
        *) echo "" ;;
    esac
}

nuance_deps_hint_print() {
    _nuance_deps_hint_os=$(nuance_host_os_print)
    _nuance_deps_hint_pkgs=$(nuance_deps_packages_list "$NUANCE_SCHEME")
    _nuance_deps_hint_cmd=$(nuance_deps_manager_print_command "$_nuance_deps_hint_os")
    if [ -n "$_nuance_deps_hint_pkgs" ] && [ -n "$_nuance_deps_hint_cmd" ]; then
        nuance_ui_message_print "  Make sure the system dependencies are installed ($_nuance_deps_hint_os), as root:"
        nuance_ui_message_print ""
        nuance_ui_message_print "    $_nuance_deps_hint_cmd $_nuance_deps_hint_pkgs"
        [ "$_nuance_deps_hint_os" = macos ] && nuance_ui_message_print "    xcode-select --install"
    else
        nuance_ui_message_print "  No dependency list for '$_nuance_deps_hint_os' yet: see deps/ in the nuance sources."
    fi
    nuance_ui_message_print ""
}

nuance_ui_issue_print_hint() {
    nuance_ui_message_print "  If they are installed, please open an issue with the log attached:"
    nuance_ui_message_print ""
    nuance_ui_message_print "    $NUANCE_ISSUES/new"
    nuance_ui_message_print ""
    nuance_ui_message_print "  and mention: $NUANCE_SPEC on $(uname -srm) ($(nuance_host_os_print))"
}

nuance_build_failure_report() {
    nuance_ui_message_print ""
    nuance_ui_message_print "* $NUANCE_SPEC failed at: $1"
    nuance_ui_message_print ""
    tail -n 25 "$NUANCE_LOG" | sed 's/^/  | /'
    nuance_ui_message_print ""
    nuance_ui_message_print "  Full log: $NUANCE_LOG"
    nuance_ui_message_print ""
    nuance_deps_hint_print
    nuance_ui_issue_print_hint
}

# Check build tools before spending time on a build.
nuance_build_tools_check() {
    _nuance_build_tools_missing=
    for _nuance_build_tools_tool in git cc ${NUANCE_REQUIRES:-}; do
        nuance_host_command_check "$_nuance_build_tools_tool" || _nuance_build_tools_missing="$_nuance_build_tools_missing $_nuance_build_tools_tool"
    done
    nuance_host_command_check gmake || nuance_host_command_check make || _nuance_build_tools_missing="$_nuance_build_tools_missing make"
    nuance_host_command_check curl || nuance_host_command_check wget || nuance_host_command_check fetch \
        || [ "$(uname -s)" = OpenBSD ] || _nuance_build_tools_missing="$_nuance_build_tools_missing curl"
    [ -z "$_nuance_build_tools_missing" ] && return 0
    nuance_ui_message_print "* $NUANCE_SPEC needs commands that are missing:$_nuance_build_tools_missing"
    nuance_ui_message_print ""
    nuance_deps_hint_print
    return 1
}

# Called by scheme modules once the build succeeded.
nuance_install_scheme_mark() {
    printf '%s\n' "$1" >"$NUANCE_ROOT/.nuance"
}

# Install another scheme first, e.g. a release to bootstrap from git.
nuance_install_spec_ensure() {
    (
        nuance_scheme_spec_select "$1"
        nuance_install_scheme_check \
            || /bin/sh "$NUANCE_SELF" install ${NUANCE_FORCE:+--force} "$1"
    )
}

nuance_install_shim_write() {
    mkdir -p "$NUANCE_PREFIX/bin"
    if [ "$NUANCE_CHANNEL" = stable ]; then
        _nuance_install_shim_shim=$NUANCE_PREFIX/bin/$NUANCE_SCHEME
    else
        _nuance_install_shim_shim=$NUANCE_PREFIX/bin/$NUANCE_SCHEME-$NUANCE_CHANNEL
    fi
    cat >"$_nuance_install_shim_shim" <<EOF
#!/bin/sh
exec /bin/sh $(nuance_text_word_quote "$NUANCE_SELF") $NUANCE_SPEC run "\$@"
EOF
    chmod +x "$_nuance_install_shim_shim"
}

nuance_install_spec_run() (
    nuance_scheme_spec_select "$1"
    NUANCE_BUILD=$NUANCE_PREFIX/build/$NUANCE_SCHEME-$NUANCE_CHANNEL
    NUANCE_LOG=$NUANCE_PREFIX/log/$NUANCE_SCHEME-$NUANCE_CHANNEL.log
    eval "NUANCE_REQUIRES=\${nuance_scheme_${NUANCE_FN}_requires:-}"
    export NUANCE_ROOT NUANCE_BUILD NUANCE_LOG

    if _nuance_install_spec_why=$(nuance_scheme_spec_explain_unsupported "$NUANCE_SPEC"); then
        nuance_ui_message_print "* $NUANCE_SPEC is not supported here ($(uname -s) $(uname -m)): $_nuance_install_spec_why"
        if [ -z "$NUANCE_FORCE" ]; then
            nuance_ui_message_print "  To try anyway: nuance install --force $NUANCE_SPEC"
            exit 1
        fi
        nuance_ui_message_print "  Trying anyway, because of --force."
    fi
    nuance_ui_message_print "* Installing $NUANCE_SPEC into $NUANCE_ROOT"
    nuance_build_tools_check || exit 1

    mkdir -p "$NUANCE_PREFIX/log"
    : >"$NUANCE_LOG"
    # Builds are not relocatable, so they happen in place: keep the
    # previous install aside, and bring it back if this one fails.
    _nuance_install_spec_old=$NUANCE_ROOT.old
    # An earlier install was interrupted: its predecessor is in .old.
    if [ -f "$_nuance_install_spec_old/.nuance" ] && ! nuance_install_scheme_check; then
        rm -rf "$NUANCE_ROOT"
        mv "$_nuance_install_spec_old" "$NUANCE_ROOT"
    fi
    rm -rf "$_nuance_install_spec_old" "$NUANCE_BUILD"
    if nuance_install_scheme_check; then
        mv "$NUANCE_ROOT" "$_nuance_install_spec_old"
    else
        rm -rf "$NUANCE_ROOT"
    fi
    mkdir -p "$NUANCE_ROOT" "$NUANCE_BUILD"

    _nuance_install_spec_ok=
    if (cd "$NUANCE_BUILD" && "nuance_scheme_${NUANCE_FN}_install" "$NUANCE_CHANNEL"); then
        if nuance_install_scheme_check; then
            _nuance_install_spec_ok=yes
        else
            nuance_build_failure_report "install did not complete"
        fi
    fi
    if [ -n "$_nuance_install_spec_ok" ]; then
        rm -rf "$_nuance_install_spec_old"
    else
        rm -rf "$NUANCE_ROOT"
        if [ -d "$_nuance_install_spec_old" ]; then
            mv "$_nuance_install_spec_old" "$NUANCE_ROOT"
            nuance_ui_message_print "  kept the previous install: $(cat "$NUANCE_ROOT/.nuance")"
        fi
        exit 1
    fi
    nuance_install_shim_write
    if [ -z "${NUANCE_KEEP_BUILD:-}" ]; then
        rm -rf "$NUANCE_BUILD"
        rmdir "$NUANCE_PREFIX/build" 2>/dev/null || true
    fi
    nuance_ui_message_print "  done: $NUANCE_SPEC $(cat "$NUANCE_ROOT/.nuance")"
)

nuance_install_specs_run() {
    if [ "${1:-}" = --force ]; then
        NUANCE_FORCE=yes
        shift
    fi
    [ $# -gt 0 ] || { nuance_ui_usage_print >&2; exit 1; }
    _nuance_install_specs_failed=
    for _nuance_install_specs_spec in "$@"; do
        nuance_install_spec_run "$_nuance_install_specs_spec" || _nuance_install_specs_failed="$_nuance_install_specs_failed $_nuance_install_specs_spec"
    done
    if [ -n "$_nuance_install_specs_failed" ]; then
        nuance_ui_error_print "failed to install:$_nuance_install_specs_failed"
        exit 1
    fi
}

# --- running -----------------------------------------------------------

nuance_file_path_print_absolute() {
    if [ -d "$1" ]; then
        (cd "$1" && pwd -P)
    else
        printf '%s/%s\n' "$(cd "$(dirname "$1")" && pwd -P)" "$(basename "$1")"
    fi
}

# Parse "[DIRECTORY ...] [PROGRAM] [-- ...]" and set NUANCE_DIRS
# (colon separated, absolute), NUANCE_PROGRAM, NUANCE_CONSUMED (how
# many arguments to shift, including "--").
nuance_run_targets_parse() {
    NUANCE_DIRS=
    NUANCE_PROGRAM=
    NUANCE_CONSUMED=0
    while [ $# -gt 0 ]; do
        NUANCE_CONSUMED=$((NUANCE_CONSUMED + 1))
        case $1 in
            --) return 0 ;;
        esac
        if [ -d "$1" ]; then
            _nuance_run_targets_dir=$(nuance_file_path_print_absolute "$1")
            case $_nuance_run_targets_dir in
                *:*) nuance_ui_error_exit "directory names with ':' are not supported: $_nuance_run_targets_dir" ;;
            esac
            NUANCE_DIRS=${NUANCE_DIRS:+$NUANCE_DIRS:}$_nuance_run_targets_dir
        elif [ -f "$1" ]; then
            [ -z "$NUANCE_PROGRAM" ] || nuance_ui_error_exit "expected one program, got: $NUANCE_PROGRAM $1"
            NUANCE_PROGRAM=$(nuance_file_path_print_absolute "$1")
        else
            nuance_ui_error_exit "no such file or directory: $1"
        fi
        shift
    done
}

# Copy each of $NUANCE_DIRS to $NUANCE_WORK/src/N, for Schemes that
# write files next to the libraries or need them renamed; sets
# NUANCE_COPIES to the colon-separated copies, in the same order.
nuance_run_dirs_copy() {
    rm -rf "$NUANCE_WORK/src"
    NUANCE_COPIES=
    _nuance_run_dirs_n=0
    _nuance_run_dirs_ifs=$IFS
    IFS=:
    set -f
    for _nuance_run_dirs_dir in $NUANCE_DIRS; do
        _nuance_run_dirs_n=$((_nuance_run_dirs_n + 1))
        mkdir -p "$NUANCE_WORK/src/$_nuance_run_dirs_n"
        cp -Rp "$_nuance_run_dirs_dir/." "$NUANCE_WORK/src/$_nuance_run_dirs_n/"
        NUANCE_COPIES=${NUANCE_COPIES:+$NUANCE_COPIES:}$NUANCE_WORK/src/$_nuance_run_dirs_n
    done
    set +f
    IFS=$_nuance_run_dirs_ifs
}

# Per-project scratch space for generated and compiled files.
nuance_run_workdir_prepare() {
    NUANCE_WORK=$PWD/.nuance/$NUANCE_SCHEME-$NUANCE_CHANNEL
    mkdir -p "$NUANCE_WORK"
    export NUANCE_WORK
}

nuance_run_program_exec() {
    nuance_run_targets_parse "$@"
    shift "$NUANCE_CONSUMED"
    [ -n "$NUANCE_PROGRAM" ] || nuance_ui_error_exit "exec needs a PROGRAM"
    nuance_install_scheme_require
    nuance_run_workdir_prepare
    "nuance_scheme_${NUANCE_FN}_exec" "$@"
}

nuance_run_repl_start() {
    nuance_run_targets_parse "$@"
    [ -z "$NUANCE_PROGRAM" ] || nuance_ui_error_exit "repl takes directories only"
    nuance_install_scheme_require
    nuance_run_workdir_prepare
    "nuance_scheme_${NUANCE_FN}_repl"
}

# Write every .sld file under $NUANCE_DIRS to FILE as Scheme strings.
nuance_check_libraries_list() {
    : >"$1"
    _nuance_check_libraries_ifs=$IFS
    IFS=:
    set -f
    for _nuance_check_libraries_dir in $NUANCE_DIRS; do
        find "$_nuance_check_libraries_dir" -type f -name '*.sld' | sort \
            | sed 's/[\\"]/\\&/g; s/.*/"&"/' >>"$1"
    done
    set +f
    IFS=$_nuance_check_libraries_ifs
}

# Run the checks of the selected scheme. Returns 0 pass, 1 fail.
#
# 1. sh lists the .sld files;
# 2. runners/SCHEME.scm + runners/generate.scm, run by that Scheme,
#    read them and write checks.scm, importing every ~check- export
#    (inputs in NUANCE_CHECK_* variables);
# 3. runners/harness.scm is appended, and checks.scm runs.
# shellcheck disable=SC2030,SC2031
nuance_check_scheme_run() (
    nuance_run_workdir_prepare
    nuance_home_file_check "runners/$NUANCE_SCHEME.scm" \
        || nuance_ui_error_exit "no check runner for $NUANCE_SCHEME"
    {
        nuance_home_file_print "runners/$NUANCE_SCHEME.scm"
        nuance_home_file_print runners/generate.scm
    } >"$NUANCE_WORK/generate.scm"
    nuance_check_libraries_list "$NUANCE_WORK/libraries.scm"
    rm -f "$NUANCE_WORK/checks.scm"

    NUANCE_PROGRAM=$NUANCE_WORK/generate.scm
    NUANCE_CHECK_LABEL=$NUANCE_SPEC
    NUANCE_CHECK_LIBRARIES=$NUANCE_WORK/libraries.scm
    NUANCE_CHECK_OUTPUT=$NUANCE_WORK/checks.scm
    export NUANCE_CHECK_LABEL NUANCE_CHECK_LIBRARIES NUANCE_CHECK_OUTPUT
    "nuance_scheme_${NUANCE_FN}_exec" \
        || { nuance_ui_error_print "$NUANCE_SPEC: could not generate checks"; exit 1; }
    nuance_home_file_print runners/harness.scm >>"$NUANCE_WORK/checks.scm"

    NUANCE_PROGRAM=$NUANCE_WORK/checks.scm
    "nuance_scheme_${NUANCE_FN}_exec"
)

# shellcheck disable=SC2031
nuance_check_targets_run() {
    nuance_run_targets_parse "$@"
    [ -z "$NUANCE_PROGRAM" ] || nuance_ui_error_exit "check takes directories only"
    [ -n "$NUANCE_DIRS" ] || nuance_ui_error_exit "check needs at least one DIRECTORY"
    nuance_install_scheme_require
    nuance_check_scheme_run
}

# shellcheck disable=SC2031
nuance_check_all_run() {
    nuance_run_targets_parse "$@"
    [ -z "$NUANCE_PROGRAM" ] || nuance_ui_error_exit "check takes directories only"
    [ -n "$NUANCE_DIRS" ] || nuance_ui_error_exit "check needs at least one DIRECTORY"
    _nuance_check_all_pass=
    _nuance_check_all_fail=
    for _nuance_check_all_spec in $(nuance_install_scheme_list | cut -d' ' -f1); do
        nuance_scheme_spec_select "$_nuance_check_all_spec"
        if nuance_check_scheme_run; then
            _nuance_check_all_pass="$_nuance_check_all_pass $_nuance_check_all_spec"
        else
            _nuance_check_all_fail="$_nuance_check_all_fail $_nuance_check_all_spec"
        fi
    done
    _nuance_check_all_skip=
    for _nuance_check_all_scheme in $(nuance_scheme_available_list); do
        case " $_nuance_check_all_pass $_nuance_check_all_fail " in
            *" $_nuance_check_all_scheme@"*) ;;
            *) _nuance_check_all_skip="$_nuance_check_all_skip $_nuance_check_all_scheme" ;;
        esac
    done
    # Word splitting is the point: count the words.
    # shellcheck disable=SC2086
    set -- $_nuance_check_all_pass; _nuance_check_all_npass=$#
    # shellcheck disable=SC2086
    set -- $_nuance_check_all_fail; _nuance_check_all_nfail=$#
    # shellcheck disable=SC2086
    set -- $_nuance_check_all_skip; _nuance_check_all_nskip=$#
    nuance_ui_message_print ""
    nuance_ui_message_print "* Summary: $_nuance_check_all_npass passed, $_nuance_check_all_nfail failed, $_nuance_check_all_nskip not installed"
    [ -z "$_nuance_check_all_pass" ] || nuance_ui_message_print "  passed:$_nuance_check_all_pass"
    [ -z "$_nuance_check_all_fail" ] || nuance_ui_message_print "  failed:$_nuance_check_all_fail"
    [ -z "$_nuance_check_all_skip" ] || nuance_ui_message_print "  not installed:$_nuance_check_all_skip"
    [ "$_nuance_check_all_npass" -gt 0 ] && [ "$_nuance_check_all_nfail" -eq 0 ]
}

nuance_shell_session_start() {
    [ -z "${NUANCE_SHELL:-}" ] || nuance_ui_error_exit "already inside a nuance shell"
    case ${1:-} in
        --) shift ;;
        '') ;;
        *) nuance_ui_error_exit "usage: nuance shell [-- COMMAND ...]" ;;
    esac
    mkdir -p "$NUANCE_PREFIX/bin"
    NUANCE_SHELL=1
    PATH=$(nuance_home_shell_print_path):$PATH
    export NUANCE_SHELL PATH
    if [ $# -gt 0 ]; then
        exec "$@"
    fi
    nuance_ui_message_print "Entering nuance shell, prefix: $NUANCE_PREFIX (exit to leave)"
    exec "${SHELL:-/bin/sh}"
}

nuance_cli_arguments_dispatch() {
    nuance_env_prefix_init
    nuance_host_toolchain_export
    [ $# -gt 0 ] || { nuance_ui_usage_print >&2; exit 1; }
    case $1 in
        -h|--help|help) nuance_ui_usage_print ;;
        shell) shift; nuance_shell_session_start "$@" ;;
        available) shift; nuance_scheme_available_list "$@" ;;
        installed) nuance_install_scheme_list ;;
        install) shift; nuance_install_specs_run "$@" ;;
        prefix) nuance_ui_message_print "$NUANCE_PREFIX" ;;
        os) nuance_host_os_print ;;
        deps) shift; nuance_deps_packages_print "$@" ;;
        all)
            [ "${2:-}" = check ] || nuance_ui_error_exit "usage: nuance all check [DIRECTORY ...]"
            shift 2
            nuance_check_all_run "$@" ;;
        *)
            [ $# -ge 2 ] || { nuance_ui_usage_print >&2; exit 1; }
            nuance_scheme_spec_select "$1"
            _nuance_cli_arguments_command=$2
            shift 2
            case $_nuance_cli_arguments_command in
                exec) nuance_run_program_exec "$@" ;;
                repl) nuance_run_repl_start "$@" ;;
                check) nuance_check_targets_run "$@" ;;
                version) nuance_install_scheme_require; "nuance_scheme_${NUANCE_FN}_version" ;;
                run) nuance_install_scheme_require; "nuance_scheme_${NUANCE_FN}_run" "$@" ;;
                *) nuance_ui_error_exit "unknown command '$_nuance_cli_arguments_command', see: nuance help" ;;
            esac ;;
    esac
}
