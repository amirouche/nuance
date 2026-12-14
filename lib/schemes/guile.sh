# GNU Guile: https://www.gnu.org/software/guile/
nuance_scheme_guile_stable=3.0.11
nuance_scheme_guile_sha256=3c9c16972a73bb792752f2e4f1cce7212d7638d5494b5f7e8e19f3819dbf3a19
nuance_scheme_guile_url=https://git.savannah.gnu.org/git/guile.git

nuance_scheme_guile_patch_apply() {
    nuance_home_file_print lib/patches/guile-r7rs-export-rename.patch | patch -p1
}

nuance_scheme_guile_install() {
    if [ "$1" = stable ]; then
        nuance_net_tarball_fetch_and_unpack "https://ftp.gnu.org/gnu/guile/guile-$nuance_scheme_guile_stable.tar.gz" "$nuance_scheme_guile_sha256"
        cd "guile-$nuance_scheme_guile_stable" || exit 1
    else
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_guile_url" src
        cd src || exit 1
        nuance_build_step_run "autogen" sh autogen.sh
    fi
    nuance_build_step_run "patch R7RS export renames" \
        nuance_scheme_guile_patch_apply
    # Guile needs a Boehm GC built with threads: FreeBSD has it apart.
    if pkg-config --exists bdw-gc-threaded 2>/dev/null; then
        BDW_GC_CFLAGS=$(pkg-config --cflags bdw-gc-threaded)
        BDW_GC_LIBS=$(pkg-config --libs bdw-gc-threaded)
        export BDW_GC_CFLAGS BDW_GC_LIBS
    fi
    # Guile's C predates C23, the default of GCC 15.
    nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT" --disable-static \
        CFLAGS="${CFLAGS:--g -O2} -std=gnu17"
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_guile_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

# Guile caches compiled files under XDG_CACHE_HOME: keep them per
# project, so they never go stale across nuance installs.
nuance_scheme_guile_run() {
    XDG_CACHE_HOME=${NUANCE_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}} \
        "$NUANCE_ROOT/bin/guile" "$@"
}

nuance_scheme_guile_exec() {
    eval "set -- $(nuance_text_dirs_print_words -L) -s \"\$NUANCE_PROGRAM\" \"\$@\""
    nuance_scheme_guile_run --r7rs -x .sld --no-auto-compile "$@"
}

nuance_scheme_guile_repl() {
    eval "set -- $(nuance_text_dirs_print_words -L)"
    nuance_scheme_guile_run --r7rs -x .sld "$@"
}

nuance_scheme_guile_version() { nuance_scheme_guile_run --version | sed 1q; }
