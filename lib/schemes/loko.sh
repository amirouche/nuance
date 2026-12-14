# Loko Scheme: https://scheme.fail/
#
# Loko runs on x86-64 Linux only. Its build fetches Scheme libraries
# with Akku, which comes as a prebuilt binary and stays in the build
# directory. Release tarballs ship a prebuilt Loko to compile Loko;
# loko@git uses the loko@stable binary for that instead.
nuance_scheme_loko_stable=0.13.0
nuance_scheme_loko_sha256=7b8d0b8f096afc1772ff8273d3387c482534880c65f0f00cb15fc49c0509bda5
nuance_scheme_loko_url=https://scheme.fail/git/loko.git
nuance_scheme_loko_akku=1.2.0
nuance_scheme_loko_akku_url=https://gitlab.com/-/project/6808260/uploads/53eb10651ef6971a88bfa708b17c4d43/akku-1.2.0.amd64-linux.tar.xz
nuance_scheme_loko_akku_sha256=ca95f9c90ba52144979301bd8c9363e635a711629af8e8b0fec07a54abac0ef6
nuance_scheme_loko_requires=xz

nuance_scheme_loko_explain_unsupported_channel() {
    if [ "$(uname -s)-$(uname -m)" != Linux-x86_64 ]; then
        echo "Loko runs on x86-64 Linux only"
    elif nuance_host_libc_check_musl; then
        echo "the prebuilt Akku needs glibc, this system uses musl"
    else
        return 1
    fi
}

nuance_scheme_loko_install() {
    nuance_scheme_loko_build=$PWD
    # Akku, kept out of the user's home.
    XDG_DATA_HOME=$nuance_scheme_loko_build/share
    XDG_CACHE_HOME=$nuance_scheme_loko_build/cache
    export XDG_DATA_HOME XDG_CACHE_HOME
    nuance_build_step_run "download akku $nuance_scheme_loko_akku" nuance_net_url_fetch "$nuance_scheme_loko_akku_url" akku.tar.xz
    nuance_build_step_run "verify checksum" nuance_file_sha256_check akku.tar.xz "$nuance_scheme_loko_akku_sha256"
    nuance_build_step_run "unpack" sh -c 'xz -dc akku.tar.xz | tar xof -'
    (cd "akku-$nuance_scheme_loko_akku.amd64-linux" && PREFIX=$nuance_scheme_loko_build/akku sh install.sh) \
        >>"$NUANCE_LOG" 2>&1 || { nuance_build_failure_report "install akku"; exit 1; }
    PATH=$nuance_scheme_loko_build/akku/bin:$PATH
    export PATH

    if [ "$1" = stable ]; then
        nuance_net_tarball_fetch_and_unpack "https://scheme.fail/releases/loko-$nuance_scheme_loko_stable.tar.gz" "$nuance_scheme_loko_sha256"
        cd "loko-$nuance_scheme_loko_stable" || exit 1
    else
        nuance_build_step_run "install loko@stable to bootstrap" nuance_install_spec_ensure loko@stable
        # scheme.fail serves dumb HTTP, which cannot do shallow clones.
        nuance_build_step_run "clone" nuance_net_git_clone --full "$nuance_scheme_loko_url" src
        cd src || exit 1
        cp "$NUANCE_PREFIX/loko/stable/bin/loko" loko-prebuilt
    fi
    nuance_build_step_run "fetch libraries" akku install
    # akku install made .akku/env newer than loko-prebuilt: without
    # this, make would rebuild loko-prebuilt with Chez Scheme.
    touch loko-prebuilt
    nuance_build_step_run "build" nuance_host_make_run PREFIX="$NUANCE_ROOT"
    nuance_build_step_run "install" nuance_host_make_run PREFIX="$NUANCE_ROOT" install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_loko_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

nuance_scheme_loko_run() { "$NUANCE_ROOT/bin/loko" "$@"; }

nuance_scheme_loko_exec() {
    LOKO_LIBRARY_PATH=$NUANCE_DIRS nuance_scheme_loko_run -std=r7rs --script "$NUANCE_PROGRAM" "$@"
}

nuance_scheme_loko_repl() { LOKO_LIBRARY_PATH=$NUANCE_DIRS nuance_scheme_loko_run -std=r7rs; }

# Loko has no version flag: print what nuance installed.
nuance_scheme_loko_version() { cat "$NUANCE_ROOT/.nuance"; }
