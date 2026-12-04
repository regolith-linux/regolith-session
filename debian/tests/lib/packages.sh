# Package queries for the autopkgtests, on dpkg- and rpm-based systems.
#
# Sourced by the tests that ask package questions. The package system is the
# one whose database owns the installed session, whatever else is installed
# and whatever /etc/os-release says: an rpm system can ship dpkg, a dpkg
# system can have rpm and an rpm database. When neither database owns the
# session (it was copied into place) the test cannot ask its questions and
# skips; its stanza in debian/tests/control has to allow that.
#
# Usage, after "set -eu":
#   . "$(dirname "$0")/lib/packages.sh"
#   pkg_detect                 # sets PKG_SYSTEM to dpkg or rpm, or exits 77

session_file=/usr/lib/regolith/regolith-session-common.sh

pkg_detect() {
    if dpkg-query -S "$session_file" >/dev/null 2>&1; then
        PKG_SYSTEM=dpkg
    elif rpm -qf "$session_file" >/dev/null 2>&1; then
        PKG_SYSTEM=rpm
    else
        echo "SKIP: no package database owns $session_file; the session is not installed from packages"
        exit 77
    fi
}

# pkg_files <package>...: the files the installed packages ship.
pkg_files() {
    case $PKG_SYSTEM in
        dpkg) dpkg -L "$@" 2>/dev/null || true ;;
        # rpm reports a package that is not installed on stdout.
        rpm) rpm -ql "$@" 2>/dev/null | grep '^/' || true ;;
    esac
}

# pkg_owner <file>: the package that ships the file, or nothing.
pkg_owner() {
    case $PKG_SYSTEM in
        dpkg) dpkg -S "$1" 2>/dev/null | sed 's/:.*//' | head -n 1 ;;
        rpm)
            # rpm reports an unowned file on stdout, with a failing status.
            if owner=$(rpm -qf --qf '%{NAME}\n' "$1" 2>/dev/null); then
                printf '%s\n' "$owner" | head -n 1
            fi ;;
    esac
}

# pkg_version <package>: the installed version.
pkg_version() {
    case $PKG_SYSTEM in
        dpkg) dpkg-query -W -f '${Version}' "$1" ;;
        rpm) rpm -q --qf '%|EPOCH?{%{EPOCH}:}|%{VERSION}-%{RELEASE}' "$1" ;;
    esac
}

# pkg_version_lt <version> <version>: the platform's own version ordering.
pkg_version_lt() {
    case $PKG_SYSTEM in
        dpkg) dpkg --compare-versions "$1" lt "$2" ;;
        rpm) [ "$(rpm_evr_cmp "$1" "$2")" -lt 0 ] ;;
    esac
}

# pkg_recommends <package>: the names of the packages it recommends, one per
# line, alternatives included.
pkg_recommends() {
    case $PKG_SYSTEM in
        dpkg)
            dpkg-query -W -f '${Recommends}\n' "$1" \
                | tr ',|' '\n\n' | sed 's/(.*//; s/[[:space:]]//g' ;;
        rpm)
            rpm -q --recommends "$1" | rpm_atoms | awk '{ print $1 }' ;;
    esac
}

# pkg_dependencies <package>: the installed packages that satisfy its hard
# dependencies, one per line. On dpkg these are the package names in Depends,
# alternatives included. On rpm each Requires entry is resolved against what
# is installed: a plain or versioned name or capability, a file path, or each
# branch of a rich dependency such as "(a or b)".
pkg_dependencies() {
    case $PKG_SYSTEM in
        dpkg)
            dpkg-query -W -f '${Depends}' "$1" \
                | tr ',|' '\n\n' | sed 's/(.*//; s/:any//; s/[[:space:]]//g' ;;
        rpm)
            rpm -qR "$1" | grep -v '^rpmlib(' | rpm_atoms | sort -u \
                | while read -r name op version; do
                      rpm_providers "$name" "$op" "$version" </dev/null
                  done | sort -u ;;
    esac
}

# pkg_install <file>...: install, update or reinstall package files.
pkg_install() {
    case $PKG_SYSTEM in
        dpkg) dpkg -i "$@" ;;
        rpm) rpm -U --replacepkgs --oldpackage --nosignature "$@" ;;
    esac
}

# pkg_remove <package>: remove an installed package.
pkg_remove() {
    case $PKG_SYSTEM in
        dpkg) dpkg -r "$1" ;;
        rpm) rpm -e "$1" ;;
    esac
}

# pkg_purge <package>...: remove whichever of the packages are installed.
pkg_purge() {
    for p in "$@"; do
        case $PKG_SYSTEM in
            dpkg) dpkg -P "$p" ;;
            rpm) ! rpm -q "$p" >/dev/null 2>&1 || rpm -e "$p" ;;
        esac
    done
}

# --- rpm -----------------------------------------------------------------

# rpm_atoms: split dependency expressions on stdin, one per line, into their
# simple parts, "name [operator version]" per line. A rich dependency
# "(a or b >= 2)" gives "a" and "b >= 2".
rpm_atoms() {
    sed -e '/^(/!b' \
        -e 's/^(*//; s/)*$//; s/ (\+/ /g; s/)\+ / /g' \
        -e 's/ \(or\|and\|if\|else\|unless\|with\|without\) /\n/g' \
        | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep .
}

# rpm_providers <name> [<operator> <version>]: the installed packages that
# provide the capability, file or package, at a version that satisfies the
# constraint.
rpm_providers() {
    candidates=$(rpm -q --qf '%{NAME}\n' --whatprovides "$1" 2>/dev/null) \
        || return 0
    if [ -z "${2:-}" ]; then
        printf '%s\n' "$candidates"
        return 0
    fi
    for candidate in $candidates; do
        rpm -q --qf '[%{PROVIDENAME}|%{PROVIDEFLAGS:depflags}|%{PROVIDEVERSION}\n]' \
                "$candidate" \
            | while IFS='|' read -r pname pflags pversion; do
                  [ "$pname" = "$1" ] || continue
                  # An unversioned provide satisfies any version.
                  if [ -z "$pversion" ] || { [ "$pflags" = "=" ] \
                          && rpm_evr_satisfies "$pversion" "$2" "$3"; }; then
                      echo "$candidate"
                      break
                  fi
              done
    done
}

# rpm_evr_satisfies <provided> <operator> <required>
rpm_evr_satisfies() {
    c=$(rpm_evr_cmp "$1" "$3")
    case $2 in
        '<') [ "$c" -lt 0 ] ;;
        '<=') [ "$c" -le 0 ] ;;
        '=') [ "$c" -eq 0 ] ;;
        '>=') [ "$c" -ge 0 ] ;;
        '>') [ "$c" -gt 0 ] ;;
        *) return 1 ;;
    esac
}

# rpm_evr_cmp <evr> <evr>: -1, 0 or 1, the way rpm compares a dependency:
# a missing epoch is 0, and releases count only when both sides have one.
rpm_evr_cmp() {
    rpm_evr_split "$1"; e1=$evr_e v1=$evr_v r1=$evr_r
    rpm_evr_split "$2"; e2=$evr_e v2=$evr_v r2=$evr_r
    if [ "$e1" -ne "$e2" ]; then
        [ "$e1" -lt "$e2" ] && echo -1 || echo 1
        return 0
    fi
    c=$(rpm_vercmp "$v1" "$v2")
    if [ "$c" -eq 0 ] && [ -n "$r1" ] && [ -n "$r2" ]; then
        c=$(rpm_vercmp "$r1" "$r2")
    fi
    echo "$c"
}

rpm_evr_split() {
    evr_e=0 evr_v=$1 evr_r=
    case $evr_v in
        *:*) evr_e=${evr_v%%:*} evr_v=${evr_v#*:} ;;
    esac
    case $evr_v in
        *-*) evr_r=${evr_v##*-} evr_v=${evr_v%-*} ;;
    esac
}

# rpm_vercmp <version> <version>: rpm's own comparison of two version (or
# release) strings.
rpm_vercmp() {
    rpm --eval "%{lua: print(rpm.vercmp('$1', '$2'))}"
}
