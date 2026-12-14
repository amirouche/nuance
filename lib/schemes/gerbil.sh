# Gerbil: https://cons.io/
#
# Gerbil builds its own Gambit, from a git submodule.
nuance_scheme_gerbil_stable=v0.18.2
nuance_scheme_gerbil_url=https://github.com/mighty-gerbils/gerbil

# Linux only. Elsewhere the build is very slow: about 170 minutes on
# macOS CI, which passed, and on FreeBSD still running after six hours
# in an emulated VM. The BSD and macOS workarounds below stay, for
# `nuance install --force`.
nuance_scheme_gerbil_explain_unsupported_channel() {
    [ "$(uname -s)" != Linux ] || return 1
    echo "Gerbil is only recommended on Linux: elsewhere its build is very slow or does not finish"
}

nuance_scheme_gerbil_install() {
    if [ "$1" = stable ]; then
        nuance_build_step_run "clone $nuance_scheme_gerbil_stable" nuance_net_git_clone "$nuance_scheme_gerbil_url" src "$nuance_scheme_gerbil_stable"
    else
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_gerbil_url" src
    fi
    cd src || exit 1
    # Gerbil's build.sh runs make on Gambit, which needs GNU make, and
    # ignores its failure: on the BSDs, put gmake first as make.
    if command -v gmake >/dev/null 2>&1 && ! make --version 2>/dev/null | grep GNU >/dev/null; then
        mkdir -p ../bin
        printf '#!/bin/sh\nexec gmake "$@"\n' >../bin/make
        chmod +x ../bin/make
        PATH=$(cd ../bin && pwd):$PATH
        export PATH
    fi
    # Gerbil runs "gcc" unless GERBIL_GCC says otherwise: FreeBSD has
    # only cc (clang). macOS has a gcc, which is clang too.
    if [ -z "${GERBIL_GCC:-}" ] && ! command -v gcc >/dev/null 2>&1; then
        GERBIL_GCC=${CC:-cc}
        export GERBIL_GCC
    fi
    nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT"
    GERBIL_BUILD_CORES=$(nuance_host_jobs_print)
    export GERBIL_BUILD_CORES
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_gerbil_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

# GERBIL_PATH holds Gerbil's caches and packages: keep it per project.
nuance_scheme_gerbil_run() {
    GERBIL_PATH=${NUANCE_WORK:-${GERBIL_PATH:-$HOME/.gerbil}}/gerbil \
        "$NUANCE_ROOT/bin/gxi" "$@"
}

# Gerbil reads R7RS libraries from .ss files in a package whose
# gerbil.pkg selects the :scheme/r7rs prelude: work on copies of the
# directories, with a .ss beside each .sld.
nuance_scheme_gerbil_prepare_libraries() {
    nuance_run_dirs_copy
    nuance_scheme_gerbil_ifs=$IFS
    IFS=:
    set -f
    for nuance_scheme_gerbil_dir in $NUANCE_COPIES; do
        [ -f "$nuance_scheme_gerbil_dir/gerbil.pkg" ] || echo '(prelude: :scheme/r7rs)' >"$nuance_scheme_gerbil_dir/gerbil.pkg"
    done
    set +f
    IFS=$nuance_scheme_gerbil_ifs
    find "$NUANCE_WORK/src" -type f -name '*.sld' | while IFS= read -r nuance_scheme_gerbil_sld; do
        [ -f "${nuance_scheme_gerbil_sld%.sld}.ss" ] || cp "$nuance_scheme_gerbil_sld" "${nuance_scheme_gerbil_sld%.sld}.ss"
    done
}

# gxi cannot load a file that starts with (import ...) in r7rs mode,
# but can include it; arguments after it would be loaded as files, so
# programs cannot take arguments yet.
nuance_scheme_gerbil_exec() {
    if [ $# -gt 0 ]; then
        nuance_ui_error_print "gerbil: passing arguments to programs is not supported yet"
        return 1
    fi
    nuance_scheme_gerbil_prepare_libraries
    nuance_scheme_gerbil_file=$(printf '%s' "$NUANCE_PROGRAM" | sed 's/[\\"]/\\&/g')
    GERBIL_LOADPATH=$NUANCE_COPIES nuance_scheme_gerbil_run --lang r7rs -e "(include \"$nuance_scheme_gerbil_file\")"
}

nuance_scheme_gerbil_repl() {
    nuance_scheme_gerbil_prepare_libraries
    GERBIL_LOADPATH=$NUANCE_COPIES nuance_scheme_gerbil_run --lang r7rs
}

nuance_scheme_gerbil_version() { nuance_scheme_gerbil_run --version; }
