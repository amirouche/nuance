# Sagittarius: https://github.com/ktakashi/sagittarius-scheme
#
# Building from git needs an installed Sagittarius, so sagittarius@git
# bootstraps with sagittarius@stable.
nuance_scheme_sagittarius_stable=0.9.15
nuance_scheme_sagittarius_sha256=945f1cf4b4bba4973e996f460e3ade9844314772ce9dc0b29ca51abc5bdaa1b1
nuance_scheme_sagittarius_url=https://github.com/ktakashi/sagittarius-scheme
nuance_scheme_sagittarius_requires=cmake

nuance_scheme_sagittarius_install() {
    if [ "$1" = stable ]; then
        nuance_net_tarball_fetch_and_unpack "$nuance_scheme_sagittarius_url/releases/download/v$nuance_scheme_sagittarius_stable/sagittarius-$nuance_scheme_sagittarius_stable.tar.gz" \
            "$nuance_scheme_sagittarius_sha256"
        cd "sagittarius-$nuance_scheme_sagittarius_stable" || exit 1
    else
        nuance_build_step_run "install sagittarius@stable to bootstrap" nuance_install_spec_ensure sagittarius@stable
        PATH=$NUANCE_PREFIX/sagittarius/stable/bin:$PATH
        export PATH
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_sagittarius_url" src
        cd src || exit 1
        nuance_build_step_run "generate" sh dist.sh gen
    fi
    # 0.9.15 always defines its own roundeven, which clashes with the
    # one math.h declares under C23, the default of GCC 15. Git uses
    # libm's when there is one, and needs it declared before C23.
    if [ "$1" = stable ]; then
        nuance_scheme_sagittarius_cflags=-std=gnu17
    else
        nuance_scheme_sagittarius_cflags=-D_GNU_SOURCE
    fi
    nuance_build_step_run "configure" env CFLAGS="${CFLAGS:-} $nuance_scheme_sagittarius_cflags" \
        cmake . -DCMAKE_INSTALL_PREFIX="$NUANCE_ROOT"
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_sagittarius_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

# Sagittarius caches compiled libraries; keep the cache per project.
nuance_scheme_sagittarius_run() {
    LD_LIBRARY_PATH=$NUANCE_ROOT/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH} \
    SAGITTARIUS_CACHE_DIR=${NUANCE_WORK:-$HOME/.sagittarius}/cache \
        "$NUANCE_ROOT/bin/sagittarius" "$@"
}

nuance_scheme_sagittarius_exec() {
    eval "set -- $(nuance_text_dirs_print_words -L) \"\$NUANCE_PROGRAM\" \"\$@\""
    nuance_scheme_sagittarius_run -r7 "$@"
}

nuance_scheme_sagittarius_repl() {
    eval "set -- $(nuance_text_dirs_print_words -L)"
    nuance_scheme_sagittarius_run -r7 "$@"
}

nuance_scheme_sagittarius_version() { nuance_scheme_sagittarius_run -v; }
