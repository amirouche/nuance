# Cyclone: https://github.com/justinethier/cyclone
#
# Stable builds from cyclone-bootstrap, which ships the generated C.
# Building from git needs an installed Cyclone, so cyclone@git
# bootstraps with cyclone@stable.
nuance_scheme_cyclone_stable=v0.36.0
nuance_scheme_cyclone_url=https://github.com/justinethier/cyclone
nuance_scheme_cyclone_bootstrap_url=https://github.com/justinethier/cyclone-bootstrap

nuance_scheme_cyclone_install() {
    if [ "$1" = stable ]; then
        nuance_build_step_run "clone $nuance_scheme_cyclone_stable" nuance_net_git_clone "$nuance_scheme_cyclone_bootstrap_url" src "$nuance_scheme_cyclone_stable"
    else
        nuance_build_step_run "install cyclone@stable to bootstrap" nuance_install_spec_ensure cyclone@stable
        PATH=$NUANCE_PREFIX/cyclone/stable/bin:$PATH
        export PATH
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_cyclone_url" src
    fi
    cd src || exit 1
    # The generated C predates C23, the default of GCC 15. These flags
    # are also baked in for compiling user programs.
    # Some systems keep Concurrency Kit's headers out of the default path.
    CYC_GCC_OPT_FLAGS="-O2 -std=gnu17 $(pkg-config --cflags ck 2>/dev/null || true)"
    # Clang's inlining breaks Cyclone's runtime: compiled programs fail
    # with "bad tag" errors (FreeBSD, macOS, Linux with CC=clang).
    # Remove -fno-inline once this is fixed upstream:
    # https://github.com/justinethier/cyclone/issues/569
    if "${CC:-cc}" --version 2>/dev/null | grep -i clang >/dev/null; then
        CYC_GCC_OPT_FLAGS="$CYC_GCC_OPT_FLAGS -fno-inline"
    fi
    export CYC_GCC_OPT_FLAGS
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)" PREFIX="$NUANCE_ROOT"
    nuance_build_step_run "install" nuance_host_make_run PREFIX="$NUANCE_ROOT" install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_cyclone_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

nuance_scheme_cyclone_run() { "$NUANCE_ROOT/bin/icyc" "$@"; }

# Cyclone writes .c, .o, .so and .meta files next to each library it
# compiles: work on copies under .nuance/, never in the sources.
nuance_scheme_cyclone_exec() {
    nuance_run_dirs_copy
    mkdir -p "$NUANCE_WORK/bin"
    nuance_scheme_cyclone_program=$NUANCE_WORK/bin/${NUANCE_PROGRAM##*/}
    cp "$NUANCE_PROGRAM" "$nuance_scheme_cyclone_program"
    nuance_scheme_cyclone_flags=$(NUANCE_DIRS=$NUANCE_COPIES; nuance_text_dirs_print_words -I)
    # Compile with the include flags only; the arguments are the program's.
    if ! (eval "set -- $nuance_scheme_cyclone_flags"; "$NUANCE_ROOT/bin/cyclone" "$@" "$nuance_scheme_cyclone_program") \
            >"$NUANCE_WORK/compile.log" 2>&1; then
        cat "$NUANCE_WORK/compile.log" >&2
        return 1
    fi
    "${nuance_scheme_cyclone_program%.*}" "$@"
}

nuance_scheme_cyclone_repl() {
    nuance_run_dirs_copy
    eval "set -- $(NUANCE_DIRS=$NUANCE_COPIES; nuance_text_dirs_print_words -I)"
    nuance_scheme_cyclone_run "$@"
}

nuance_scheme_cyclone_version() { "$NUANCE_ROOT/bin/cyclone" -v; }
