# Chez Scheme: https://github.com/cisco/ChezScheme
nuance_scheme_chez_stable=v10.4.1
nuance_scheme_chez_url=https://github.com/cisco/ChezScheme

nuance_scheme_chez_install() {
    if [ "$1" = stable ]; then
        nuance_build_step_run "clone $nuance_scheme_chez_stable" nuance_net_git_clone "$nuance_scheme_chez_url" src "$nuance_scheme_chez_stable"
    else
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_chez_url" src
    fi
    cd src || exit 1
    # configure defaults to gcc on some systems, e.g. FreeBSD where the
    # compiler is clang: use the system's cc unless CC says otherwise.
    # CFLAGS+= appends to the flags configure computes itself. Pin the
    # C standard and demote GCC 14+'s default errors, as in mit.sh:
    # rolling CI images update the compiler underneath us.
    nuance_build_step_run "configure" ./configure --threads --disable-x11 --disable-curses \
        --installprefix="$NUANCE_ROOT" CC="${CC:-cc}" \
        'CFLAGS+=-std=gnu17 -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=return-mismatch -Wno-error=old-style-definition'
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_chez_stable"
    else
        nuance_install_scheme_mark "git-$(git rev-parse --short HEAD)"
    fi
}

nuance_scheme_chez_run() { "$NUANCE_ROOT/bin/scheme" "$@"; }

# --libdirs replaces the default search path, which is only ".".
nuance_scheme_chez_exec() {
    if [ -n "$NUANCE_DIRS" ]; then
        nuance_scheme_chez_run --libdirs "$NUANCE_DIRS" --program "$NUANCE_PROGRAM" "$@"
    else
        nuance_scheme_chez_run --program "$NUANCE_PROGRAM" "$@"
    fi
}

nuance_scheme_chez_repl() {
    if [ -n "$NUANCE_DIRS" ]; then
        nuance_scheme_chez_run --libdirs "$NUANCE_DIRS"
    else
        nuance_scheme_chez_run
    fi
}

nuance_scheme_chez_version() { nuance_scheme_chez_run --version; }
