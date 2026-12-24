# Gambit: https://gambitscheme.org/
nuance_scheme_gambit_stable=v4.9.8
nuance_scheme_gambit_url=https://github.com/gambit/gambit

nuance_scheme_gambit_install() {
    if [ "$1" = stable ]; then
        nuance_build_step_run "clone $nuance_scheme_gambit_stable" nuance_net_git_clone "$nuance_scheme_gambit_url" src "$nuance_scheme_gambit_stable"
    else
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_gambit_url" src
    fi
    cd src || exit 1
    # Pin the C standard and demote GCC 14+'s default errors, as in
    # mit.sh: rolling CI images update the compiler underneath us.
    nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT" --enable-single-host \
        CFLAGS="${CFLAGS:--g -O2} -std=gnu17 -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=return-mismatch -Wno-error=old-style-definition"
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_gambit_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

nuance_scheme_gambit_run() { "$NUANCE_ROOT/bin/gsi" "$@"; }

# "-:search=DIR" adds DIR to the module search order.
nuance_scheme_gambit_print_search_option() {
    nuance_scheme_gambit_options=r7rs
    nuance_scheme_gambit_ifs=$IFS
    IFS=:
    set -f
    for nuance_scheme_gambit_dir in $NUANCE_DIRS; do
        nuance_scheme_gambit_options="$nuance_scheme_gambit_options,search=$nuance_scheme_gambit_dir"
    done
    set +f
    IFS=$nuance_scheme_gambit_ifs
    printf -- '-:%s\n' "$nuance_scheme_gambit_options"
}

# gsi loads every argument as a file: compile the program instead, so
# that the arguments reach it.
nuance_scheme_gambit_exec() {
    nuance_scheme_gambit_program=${NUANCE_PROGRAM##*/}
    nuance_scheme_gambit_program=$NUANCE_WORK/bin/${nuance_scheme_gambit_program%.*}
    mkdir -p "$NUANCE_WORK/bin"
    # gsc is picky about order: -o right after -exe.
    "$NUANCE_ROOT/bin/gsc" "$(nuance_scheme_gambit_print_search_option)" -exe -o "$nuance_scheme_gambit_program" \
        -nopreload "$NUANCE_PROGRAM" || return 1
    "$nuance_scheme_gambit_program" "$(nuance_scheme_gambit_print_search_option)" "$@"
}

nuance_scheme_gambit_repl() { nuance_scheme_gambit_run "$(nuance_scheme_gambit_print_search_option)"; }

nuance_scheme_gambit_version() { nuance_scheme_gambit_run -v; }
