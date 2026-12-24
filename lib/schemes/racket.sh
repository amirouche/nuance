# Racket, with the r7rs package: https://racket-lang.org/
nuance_scheme_racket_stable=9.3
nuance_scheme_racket_sha256=19bdc4f9507737e7f4a11b6411d184683c336b5942d0700ddaf2f4c54d639146
nuance_scheme_racket_url=https://github.com/racket/racket

# Building from git copies the default package catalogs, and fails on
# the PLaneT compatibility one, which lists a package with an invalid
# name, "planet-tomcoiro-Doodle Draw1". Remove this once
# https://planet-compats.racket-lang.org/pkgs no longer has it.
nuance_scheme_racket_explain_unsupported_channel() {
    [ "$1" = git ] || return 1
    echo "the git build fails on an invalid entry in Racket's PLaneT package catalog"
}

nuance_scheme_racket_install() {
    if [ "$1" = stable ]; then
        nuance_net_tarball_fetch_and_unpack "https://download.racket-lang.org/releases/$nuance_scheme_racket_stable/installers/racket-minimal-$nuance_scheme_racket_stable-src.tgz" \
            "$nuance_scheme_racket_sha256"
        cd "racket-$nuance_scheme_racket_stable/src" || exit 1
        # On macOS, --prefix needs --enable-macprefix.
        # CFLAGS pins the C standard and demotes GCC 14+'s default
        # errors, as in mit.sh: rolling CI images update the compiler.
        if [ "$(uname -s)" = Darwin ]; then
            nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT" --enable-macprefix \
                CFLAGS="${CFLAGS:--g -O2} -std=gnu17 -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=return-mismatch -Wno-error=old-style-definition"
        else
            nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT" \
                CFLAGS="${CFLAGS:--g -O2} -std=gnu17 -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=return-mismatch -Wno-error=old-style-definition"
        fi
        nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
        nuance_build_step_run "install" nuance_host_make_run install
    else
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_racket_url" src
        cd src || exit 1
        nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)" unix-style \
            PREFIX="$NUANCE_ROOT" PKGS=
    fi
    nuance_build_step_run "install the r7rs package" "$NUANCE_ROOT/bin/raco" pkg install \
        --batch --auto --scope installation r7rs
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_racket_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

nuance_scheme_racket_run() { "$NUANCE_ROOT/bin/racket" "$@"; }

# The r7rs package only finds libraries in .rkt files: work on copies
# of the directories, with a "#!r7rs" .rkt beside each .sld that has
# none.
nuance_scheme_racket_prepare_libraries() {
    nuance_run_dirs_copy
    find "$NUANCE_WORK/src" -type f -name '*.sld' | while IFS= read -r nuance_scheme_racket_sld; do
        nuance_scheme_racket_rkt=${nuance_scheme_racket_sld%.sld}.rkt
        [ -f "$nuance_scheme_racket_rkt" ] && continue
        { echo '#!r7rs'; cat "$nuance_scheme_racket_sld"; } >"$nuance_scheme_racket_rkt"
    done
}

nuance_scheme_racket_exec() {
    nuance_scheme_racket_prepare_libraries
    eval "set -- $(NUANCE_DIRS=$NUANCE_COPIES; nuance_text_dirs_print_words -S) -f \"\$NUANCE_PROGRAM\" \"\$@\""
    nuance_scheme_racket_run -I r7rs "$@"
}

nuance_scheme_racket_repl() {
    nuance_scheme_racket_prepare_libraries
    eval "set -- $(NUANCE_DIRS=$NUANCE_COPIES; nuance_text_dirs_print_words -S)"
    nuance_scheme_racket_run -I r7rs "$@"
}

nuance_scheme_racket_version() { nuance_scheme_racket_run -e '(display (version))'; echo; }
