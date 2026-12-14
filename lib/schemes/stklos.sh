# STklos: https://stklos.net/
nuance_scheme_stklos_stable=2.10
nuance_scheme_stklos_sha256=6dbf0345f92048fec6133ad6e55d71d0be3b776d58174b087ed08f7c4b2ea041
nuance_scheme_stklos_url=https://github.com/egallesio/STklos

nuance_scheme_stklos_install() {
    if [ "$1" = stable ]; then
        nuance_net_tarball_fetch_and_unpack "https://stklos.net/download/stklos-$nuance_scheme_stklos_stable.tar.gz" "$nuance_scheme_stklos_sha256"
        cd "stklos-$nuance_scheme_stklos_stable" || exit 1
    else
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_stklos_url" src
        cd src || exit 1
        nuance_build_step_run "autoreconf" autoreconf -vif
    fi
    # STklos's C predates C23, the default of GCC 15.
    nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT" \
        CFLAGS="${CFLAGS:--g -O2} -std=gnu17"
    # Sub-makes call the system make, which on the BSDs rejects GNU
    # make's jobserver flags: build serially there.
    case $(uname -s) in
        *BSD|DragonFly) nuance_build_step_run "build" nuance_host_make_run ;;
        *) nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)" ;;
    esac
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_stklos_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

nuance_scheme_stklos_run() { "$NUANCE_ROOT/bin/stklos" "$@"; }

nuance_scheme_stklos_exec() {
    eval "set -- $(nuance_text_dirs_print_words -I) -f \"\$NUANCE_PROGRAM\" \"\$@\""
    nuance_scheme_stklos_run "$@"
}

nuance_scheme_stklos_repl() {
    eval "set -- $(nuance_text_dirs_print_words -I)"
    nuance_scheme_stklos_run "$@"
}

nuance_scheme_stklos_version() { nuance_scheme_stklos_run --version; }
