# CHICKEN: https://call-cc.org/
#
# Building from git needs an installed CHICKEN, so chicken@git
# bootstraps with chicken@stable.
nuance_scheme_chicken_stable=6.1.0
nuance_scheme_chicken_sha256=c6aee9a5374102ba318e0cfae62ded5e1825346577137952d7fb15b3094d49d8
nuance_scheme_chicken_url=https://code.call-cc.org/git/chicken-core.git

nuance_scheme_chicken_install() {
    if [ "$1" = stable ]; then
        nuance_net_tarball_fetch_and_unpack "https://code.call-cc.org/releases/$nuance_scheme_chicken_stable/chicken-$nuance_scheme_chicken_stable.tar.gz" \
            "$nuance_scheme_chicken_sha256"
        cd "chicken-$nuance_scheme_chicken_stable" || exit 1
        nuance_build_step_run "configure" ./configure --prefix "$NUANCE_ROOT"
    else
        nuance_build_step_run "install chicken@stable to bootstrap" nuance_install_spec_ensure chicken@stable
        # code.call-cc.org serves dumb HTTP: no shallow clones.
        nuance_build_step_run "clone" nuance_net_git_clone --full "$nuance_scheme_chicken_url" src
        cd src || exit 1
        nuance_build_step_run "configure" ./configure --prefix "$NUANCE_ROOT" \
            --chicken "$NUANCE_PREFIX/chicken/stable/bin/chicken"
    fi
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_chicken_stable"
    else
        nuance_install_scheme_mark "git-$(git rev-parse --short HEAD)"
    fi
}

# shellcheck disable=SC2120
nuance_scheme_chicken_run() { "$NUANCE_ROOT/bin/csi" "$@"; }

# CHICKEN does not load libraries from .sld sources on import: compile
# each one into $NUANCE_WORK/lib, named after its path relative to its
# directory (DIR/foo/bar.sld is (foo bar), foo.bar.so). Libraries can
# import each other, so retry the failures until no more progress;
# leftovers are reported, and only matter if the program imports them.
nuance_scheme_chicken_compile_libraries() {
    nuance_scheme_chicken_lib=$NUANCE_WORK/lib
    nuance_scheme_chicken_log=$NUANCE_WORK/libraries.log
    nuance_scheme_chicken_pending=$NUANCE_WORK/pending
    # Start empty: a library that no longer compiles must not be
    # replaced by its previous build.
    rm -rf "$nuance_scheme_chicken_lib"
    mkdir -p "$nuance_scheme_chicken_lib"
    : >"$nuance_scheme_chicken_log"
    : >"$nuance_scheme_chicken_pending"
    CHICKEN_REPOSITORY_PATH=$nuance_scheme_chicken_lib:$("$NUANCE_ROOT/bin/chicken-install" -repository)
    export CHICKEN_REPOSITORY_PATH

    nuance_scheme_chicken_ifs=$IFS
    IFS=:
    set -f
    for nuance_scheme_chicken_dir in $NUANCE_DIRS; do
        (cd "$nuance_scheme_chicken_dir" && find . -type f -name '*.sld') \
            | sed "s|^\./||; s|^|$nuance_scheme_chicken_dir:|" >>"$nuance_scheme_chicken_pending"
    done
    set +f
    IFS=$nuance_scheme_chicken_ifs

    while [ -s "$nuance_scheme_chicken_pending" ]; do
        nuance_scheme_chicken_progress=
        : >"$nuance_scheme_chicken_pending.next"
        while IFS= read -r nuance_scheme_chicken_line; do
            nuance_scheme_chicken_dir=${nuance_scheme_chicken_line%%:*}
            nuance_scheme_chicken_file=${nuance_scheme_chicken_line#*:}
            nuance_scheme_chicken_name=$(printf '%s' "${nuance_scheme_chicken_file%.sld}" | tr / .)
            if (cd "$nuance_scheme_chicken_lib" && "$NUANCE_ROOT/bin/csc" -s -J \
                    "$nuance_scheme_chicken_dir/$nuance_scheme_chicken_file" -o "$nuance_scheme_chicken_name.so") >>"$nuance_scheme_chicken_log" 2>&1
            then
                nuance_scheme_chicken_progress=yes
            else
                printf '%s\n' "$nuance_scheme_chicken_line" >>"$nuance_scheme_chicken_pending.next"
            fi
        done <"$nuance_scheme_chicken_pending"
        mv "$nuance_scheme_chicken_pending.next" "$nuance_scheme_chicken_pending"
        if [ -z "$nuance_scheme_chicken_progress" ] && [ -s "$nuance_scheme_chicken_pending" ]; then
            nuance_ui_error_print "chicken: could not compile, see $nuance_scheme_chicken_log:"
            sed 's/^[^:]*:/  /' "$nuance_scheme_chicken_pending" >&2
            break
        fi
    done
}

nuance_scheme_chicken_exec() {
    nuance_scheme_chicken_compile_libraries
    nuance_scheme_chicken_program=${NUANCE_PROGRAM##*/}
    nuance_scheme_chicken_program=$NUANCE_WORK/bin/${nuance_scheme_chicken_program%.*}
    mkdir -p "$NUANCE_WORK/bin"
    (cd "$NUANCE_WORK/lib" && "$NUANCE_ROOT/bin/csc" "$NUANCE_PROGRAM" -o "$nuance_scheme_chicken_program") \
        || return 1
    "$nuance_scheme_chicken_program" "$@"
}

nuance_scheme_chicken_repl() {
    nuance_scheme_chicken_compile_libraries
    nuance_scheme_chicken_run
}

nuance_scheme_chicken_version() { "$NUANCE_ROOT/bin/csi" -release; }
