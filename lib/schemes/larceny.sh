# Larceny: https://larcenists.org/
#
# Stable installs the prebuilt native binaries, available for x86-64
# Linux and Apple silicon macOS. Building from source (larceny@git)
# is not supported yet.
nuance_scheme_larceny_stable=2.0
nuance_scheme_larceny_sha256_linux=be7335dad6ec487f804fc1107a2bced27a4867ac1c1de88e84df5c3e83754386
nuance_scheme_larceny_sha256_macos=5aec34b3aa949a4f592b006da2d1c681ff43b2af0d0e16e1ccb7ee2520392360
nuance_scheme_larceny_url=https://github.com/larcenists/larceny

nuance_scheme_larceny_explain_unsupported_channel() {
    if [ "$1" != stable ]; then
        echo "building Larceny from git is not supported yet"
        return 0
    fi
    if nuance_host_libc_check_musl; then
        echo "the Linux binaries need glibc, this system uses musl"
        return 0
    fi
    case $(uname -s)-$(uname -m) in
        Linux-x86_64|Darwin-arm64) return 1 ;;
    esac
    echo "binaries exist for x86-64 Linux and Apple silicon macOS only"
}

nuance_scheme_larceny_install() {
    # --force gets past the unsupported hook: there is still only the
    # stable release, as binaries for two platforms.
    if [ "$1" != stable ]; then
        nuance_ui_error_print "larceny: only stable can be installed"
        return 1
    fi
    case $(uname -s)-$(uname -m) in
        Linux-x86_64)
            nuance_scheme_larceny_name=larceny-$nuance_scheme_larceny_stable-bin-native-x86-linux
            nuance_scheme_larceny_sum=$nuance_scheme_larceny_sha256_linux ;;
        Darwin-arm64)
            nuance_scheme_larceny_name=larceny-$nuance_scheme_larceny_stable-bin-native-ARM-macosx
            nuance_scheme_larceny_sum=$nuance_scheme_larceny_sha256_macos ;;
        *)
            nuance_ui_error_print "larceny: no binaries for $(uname -s) $(uname -m)"
            return 1 ;;
    esac
    nuance_net_tarball_fetch_and_unpack "$nuance_scheme_larceny_url/releases/download/v$nuance_scheme_larceny_stable/$nuance_scheme_larceny_name.tgz" "$nuance_scheme_larceny_sum"
    # -p: keep times, or the compiled .fasl files look stale.
    nuance_build_step_run "install" cp -Rp "$nuance_scheme_larceny_name/." "$NUANCE_ROOT/"
    nuance_install_scheme_mark "$nuance_scheme_larceny_stable"
}

nuance_scheme_larceny_run() { "$NUANCE_ROOT/larceny" "$@"; }

nuance_scheme_larceny_exec() {
    if [ -n "$NUANCE_DIRS" ]; then
        nuance_scheme_larceny_run --r7rs --path "$NUANCE_DIRS" --program "$NUANCE_PROGRAM" -- "$@"
    else
        nuance_scheme_larceny_run --r7rs --program "$NUANCE_PROGRAM" -- "$@"
    fi
}

nuance_scheme_larceny_repl() {
    if [ -n "$NUANCE_DIRS" ]; then
        nuance_scheme_larceny_run --r7rs --path "$NUANCE_DIRS"
    else
        nuance_scheme_larceny_run --r7rs
    fi
}

nuance_scheme_larceny_version() { nuance_scheme_larceny_run --version; }
