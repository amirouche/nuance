# chibi-scheme: https://github.com/ashinn/chibi-scheme
nuance_scheme_chibi_stable=0.12
nuance_scheme_chibi_url=https://github.com/ashinn/chibi-scheme

nuance_scheme_chibi_install() {
    if [ "$1" = stable ]; then
        nuance_build_step_run "clone $nuance_scheme_chibi_stable" nuance_net_git_clone "$nuance_scheme_chibi_url" src "$nuance_scheme_chibi_stable"
    else
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_chibi_url" src
    fi
    cd src || exit 1
    # The Makefile appends $(CFLAGS) after its own flags (XCFLAGS in
    # Makefile.detect). Pin the C standard and demote GCC 14+'s default
    # errors, as in mit.sh: rolling CI images update the compiler.
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)" PREFIX="$NUANCE_ROOT" \
        CFLAGS="${CFLAGS:+$CFLAGS }-std=gnu17 -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=return-mismatch -Wno-error=old-style-definition"
    nuance_build_step_run "install" nuance_host_make_run PREFIX="$NUANCE_ROOT" install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_chibi_stable"
    else
        nuance_install_scheme_mark "git-$(git rev-parse --short HEAD)"
    fi
}

nuance_scheme_chibi_run() {
    LD_LIBRARY_PATH=$NUANCE_ROOT/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH} \
    DYLD_LIBRARY_PATH=$NUANCE_ROOT/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH} \
        "$NUANCE_ROOT/bin/chibi-scheme" "$@"
}

nuance_scheme_chibi_exec() {
    eval "set -- $(nuance_text_dirs_print_words -I) \"\$NUANCE_PROGRAM\" \"\$@\""
    nuance_scheme_chibi_run "$@"
}

nuance_scheme_chibi_repl() {
    eval "set -- $(nuance_text_dirs_print_words -I)"
    nuance_scheme_chibi_run "$@"
}

nuance_scheme_chibi_version() { nuance_scheme_chibi_run -V; }
