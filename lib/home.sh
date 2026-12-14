# Where nuance's own files are. This is the source layout; the single
# file made by tools/bundle.sh defines these functions itself.

nuance_home_schemes_list() {
    for _nuance_home_schemes_file in "$NUANCE_HOME"/lib/schemes/*.sh; do
        _nuance_home_schemes_name=${_nuance_home_schemes_file##*/}
        printf '%s\n' "${_nuance_home_schemes_name%.sh}"
    done
}

# nuance_home_scheme_check NAME: is there a module for this Scheme?
nuance_home_scheme_check() { [ -f "$NUANCE_HOME/lib/schemes/$1.sh" ]; }

nuance_home_scheme_load() {
    # shellcheck source=/dev/null
    . "$NUANCE_HOME/lib/schemes/$1.sh"
}

# nuance_home_file_check PATH, nuance_home_file_print PATH: the data
# files, deps/*, runners/* and lib/patches/*.
nuance_home_file_check() { [ -f "$NUANCE_HOME/$1" ]; }
nuance_home_file_print() { cat "$NUANCE_HOME/$1"; }

# Directories `nuance shell` puts first on PATH.
nuance_home_shell_print_path() { printf '%s\n' "$NUANCE_PREFIX/bin:$NUANCE_HOME"; }
