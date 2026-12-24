# Gauche: https://practical-scheme.net/gauche/
#
# Building from git needs an installed Gauche, so gauche@git
# bootstraps with gauche@stable.
nuance_scheme_gauche_stable=0.9.15
nuance_scheme_gauche_sha256=3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783
nuance_scheme_gauche_url=https://github.com/shirok/Gauche

nuance_scheme_gauche_install() {
    if [ "$1" = stable ]; then
        nuance_net_tarball_fetch_and_unpack "$nuance_scheme_gauche_url/releases/download/release$(echo "$nuance_scheme_gauche_stable" | tr . _)/Gauche-$nuance_scheme_gauche_stable.tgz" \
            "$nuance_scheme_gauche_sha256"
        cd "Gauche-$nuance_scheme_gauche_stable" || exit 1
    else
        nuance_build_step_run "install gauche@stable to bootstrap" nuance_install_spec_ensure gauche@stable
        PATH=$NUANCE_PREFIX/gauche/stable/bin:$PATH
        export PATH
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_gauche_url" src
        cd src || exit 1
        nuance_build_step_run "generate" ./DIST gen
    fi
    # Pin the C standard and demote GCC 14+'s default errors, as in
    # mit.sh: rolling CI images update the compiler underneath us.
    nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT" \
        CFLAGS="${CFLAGS:--g -O2} -std=gnu17 -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=return-mismatch -Wno-error=old-style-definition"
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_gauche_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

nuance_scheme_gauche_run() { "$NUANCE_ROOT/bin/gosh" "$@"; }

nuance_scheme_gauche_exec() {
    eval "set -- $(nuance_text_dirs_print_words -I) \"\$NUANCE_PROGRAM\" \"\$@\""
    nuance_scheme_gauche_run -r7 "$@"
}

nuance_scheme_gauche_repl() {
    eval "set -- $(nuance_text_dirs_print_words -I)"
    nuance_scheme_gauche_run -r7 "$@"
}

nuance_scheme_gauche_version() { nuance_scheme_gauche_run -V; }
