# MIT/GNU Scheme: https://www.gnu.org/software/mit-scheme/
#
# Release tarballs carry compiled code for one architecture: x86-64 or
# aarch64. Building from git needs an installed MIT Scheme, so mit@git
# bootstraps with mit@stable.
nuance_scheme_mit_stable=12.1
nuance_scheme_mit_sha256_x86_64=8cfbb21b0e753ab8874084522e4acfec7cadf83e516098e4ab788368b748ae0c
nuance_scheme_mit_sha256_aarch64le=708ffec51843adbc77873fc18dd3bafc4bd94c96a8ad5be3010ff591d84a2a8b
nuance_scheme_mit_url=https://git.savannah.gnu.org/git/mit-scheme.git

nuance_scheme_mit_print_arch() {
    case $(uname -m) in
        x86_64|amd64) echo x86-64 ;;
        aarch64|arm64) echo aarch64le ;;
        *) echo unsupported ;;
    esac
}

# CI: FreeBSD has no native code interface, and on Apple silicon
# macOS the native code heap cannot be mapped executable.
nuance_scheme_mit_explain_unsupported_channel() {
    case $(uname -s)-$(nuance_scheme_mit_print_arch) in
        Linux-x86-64|Linux-aarch64le|Darwin-x86-64) return 1 ;;
    esac
    echo "supported on Linux (x86-64, aarch64) and Intel macOS only"
}

nuance_scheme_mit_install() {
    nuance_scheme_mit_a=$(nuance_scheme_mit_print_arch)
    if [ "$1" = stable ]; then
        eval "nuance_scheme_mit_sum=\$nuance_scheme_mit_sha256_$(echo "$nuance_scheme_mit_a" | tr - _)"
        nuance_net_tarball_fetch_and_unpack "https://ftp.gnu.org/gnu/mit-scheme/stable.pkg/$nuance_scheme_mit_stable/mit-scheme-$nuance_scheme_mit_stable-$nuance_scheme_mit_a.tar.gz" \
            "$nuance_scheme_mit_sum"
        cd "mit-scheme-$nuance_scheme_mit_stable/src" || exit 1
    else
        nuance_build_step_run "install mit@stable to bootstrap" nuance_install_spec_ensure mit@stable
        PATH=$NUANCE_PREFIX/mit/stable/bin:$PATH
        export PATH
        nuance_build_step_run "clone" nuance_net_git_clone "$nuance_scheme_mit_url" src
        cd src/src || exit 1
        nuance_build_step_run "setup" ./Setup.sh
    fi
    # MIT Scheme's C mixes K&R definitions (implicit int, old-style
    # functions) with C99 (for-loop declarations). GCC 14 turned
    # -Wimplicit-int, -Wimplicit-function-declaration and
    # -Wreturn-mismatch into errors by default; demote them back to
    # warnings so the old code builds.
    nuance_build_step_run "configure" ./configure --prefix="$NUANCE_ROOT" --without-x \
        CFLAGS="${CFLAGS:--g -O2} -std=gnu17 -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=return-mismatch -Wno-error=old-style-definition"
    # The microcode builds with -Werror, which newer compilers trip on.
    nuance_build_step_run "drop -Werror" sh -c \
        'sed "s/ -Werror / /g; s/ -Werror\$//" microcode/Makefile >microcode/Makefile.tmp &&
         mv microcode/Makefile.tmp microcode/Makefile'
    nuance_build_step_run "build" nuance_host_make_run -j"$(nuance_host_jobs_print)"
    nuance_build_step_run "install" nuance_host_make_run install
    if [ "$1" = stable ]; then
        nuance_install_scheme_mark "$nuance_scheme_mit_stable"
    else
        nuance_install_scheme_mark "$(nuance_build_git_print_version)"
    fi
}

nuance_scheme_mit_run() { "$NUANCE_ROOT/bin/mit-scheme" "$@"; }

# R7RS libraries are registered with find-scheme-libraries!.
nuance_scheme_mit_print_library_forms() {
    nuance_scheme_mit_forms=
    nuance_scheme_mit_ifs=$IFS
    IFS=:
    set -f
    for nuance_scheme_mit_dir in $NUANCE_DIRS; do
        nuance_scheme_mit_dir=$(printf '%s' "$nuance_scheme_mit_dir" | sed 's/[\\"]/\\&/g')
        nuance_scheme_mit_forms="$nuance_scheme_mit_forms (find-scheme-libraries! \"$nuance_scheme_mit_dir\")"
    done
    set +f
    IFS=$nuance_scheme_mit_ifs
    printf '(begin%s)\n' "$nuance_scheme_mit_forms"
}

nuance_scheme_mit_exec() {
    nuance_scheme_mit_run --quiet --no-init-file --eval "$(nuance_scheme_mit_print_library_forms)" \
        --load "$NUANCE_PROGRAM" --eval '(exit 0)' -- "$@" </dev/null
}

nuance_scheme_mit_repl() { nuance_scheme_mit_run --no-init-file --eval "$(nuance_scheme_mit_print_library_forms)"; }

# --version prints a banner, then waits for input.
nuance_scheme_mit_version() {
    nuance_scheme_mit_run --version </dev/null 2>&1 | sed -n 's|^MIT/GNU Scheme \([0-9][^ ]*\).*|\1|p' | sed 1q
}
