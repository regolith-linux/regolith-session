#!/bin/bash
# This script contains common functions for Regolith session management

# Settings come in layers, from the weakest to the strongest: the shipped
# defaults (/etc/regolith and the looks in /usr/share/regolith-look), the
# administrator directories <dir>/regolith3 of XDG_CONFIG_DIRS, and the user's
# directory, $XDG_CONFIG_HOME/regolith3 or ~/.config/regolith3.

# The user's directory. XDG_CONFIG_HOME counts only when it is absolute.
if [[ "${XDG_CONFIG_HOME-}" == /* ]]; then
    USER_CONFIG_DIR="${XDG_CONFIG_HOME%/}/regolith3"
else
    USER_CONFIG_DIR="$HOME/.config/regolith3"
fi

# The administrator directories, the most important first: <dir>/regolith3 for
# every absolute entry of XDG_CONFIG_DIRS, each once, at its first position.
# Without XDG_CONFIG_DIRS (unset or empty) that is /etc/xdg/regolith3.
SYSTEM_CONFIG_DIRS=()
resolve_system_config_dirs() {
    local entry dir seen
    local -a entries=()
    SYSTEM_CONFIG_DIRS=()
    IFS=: read -r -a entries <<< "${XDG_CONFIG_DIRS:-/etc/xdg}"
    for entry in "${entries[@]}"; do
        [[ "$entry" == /* ]] || continue
        dir="${entry%/}/regolith3"
        for seen in "${SYSTEM_CONFIG_DIRS[@]}"; do
            [ "$seen" != "$dir" ] || continue 2
        done
        SYSTEM_CONFIG_DIRS+=("$dir")
    done
}
resolve_system_config_dirs

# A settings file counts only when it is a readable ordinary file, or a link
# to one. Anything else in its place (a directory, a FIFO, a broken link, a
# file the user cannot read) is taken as absent, without a message.
is_settings_file() {
    [ -f "$1" ] && [ -r "$1" ]
}

# File Locations - Optional User Overrides
USER_XRESOURCE_OVERRIDE_FILE="$USER_CONFIG_DIR/Xresources"
USER_XRESOURCE_SEARCH_PATH="$USER_CONFIG_DIR/Xresources.d"

# File Locations - System Defaults
DEFAULT_XRESOURCE_LOOK_PATH="/usr/share/regolith-look/default"

# The window manager configurations, when no layer has its own (see
# resolve_wm_config_file)
DEFAULT_SYS_I3_CONFIG_FILE="/etc/regolith/i3/config"
DEFAULT_SYS_SWAY_CONFIG_FILE="/etc/regolith/sway/config"

# File Locations - Baseline
BASELINE_XRESOURCE_FILE="$HOME/.Xresources"
# Merged before ~/.Xresources, as the X logins of openSUSE and others do
BASELINE_XDEFAULTS_FILE="$HOME/.Xdefaults"

# File Locations - System X resources, merged when no display manager has
# loaded them. /etc/X11/Xresources is a directory of snippets on Debian and
# Ubuntu and a single file on Fedora and openSUSE; openSUSE ships a vendor
# copy for when the administrator has none; Arch's xinitrc merges a dotfile.
SYSTEM_XRESOURCES="/etc/X11/Xresources"
VENDOR_SYSTEM_XRESOURCES="/usr/etc/X11/Xresources"
XINIT_SYSTEM_XRESOURCES="/etc/X11/xinit/.Xresources"

# The directories a quoted #include falls back to, after the directory of the
# including file, and the only ones an angle-bracket #include is looked for
# in: the user's Xresources.d, then the administrators', the most important
# first
XRES_INCLUDE_DIRS=("$USER_XRESOURCE_SEARCH_PATH")
for _dir in "${SYSTEM_CONFIG_DIRS[@]}"; do
    XRES_INCLUDE_DIRS+=("$_dir/Xresources.d")
done
unset _dir

# Regolith Look directories
DEFAULT_LOOK_ROOT="/usr/share/regolith-look"
USER_LOOK_ROOT="$USER_CONFIG_DIR/looks"

# The looks directories, in the order 'regolith-look set' looks a name up in:
# the user's, the administrators', the most important first, then the shipped
# looks
LOOK_ROOTS=("$USER_LOOK_ROOT")
for _dir in "${SYSTEM_CONFIG_DIRS[@]}"; do
    LOOK_ROOTS+=("$_dir/looks")
done
LOOK_ROOTS+=("$DEFAULT_LOOK_ROOT")
unset _dir

# The directory that marks an account's first login (see apply_look_at_login)
UPDATE_FLAG_DIR="$USER_CONFIG_DIR/flags"

# File location - user scripts. regolith-post-logout.service runs the script
# from this path in a systemd-managed session.
USER_POST_LOGOUT_SCRIPT_FILE="$HOME/.config/regolith3/logout"

# File location - text scaling factor set from the user's Xft.dpi
XFT_DPI_STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/regolith/xft-dpi-text-scaling-factor"

# File location - the look applied last, by the X11 or the Wayland login or by
# 'regolith-look', and the desktop settings as that application left them
LOOK_STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/regolith/applied-look"

# The desktop settings the loader of the Regolith looks writes, each when the
# look sets the resource for it ("<schema> <key>"). The record
# keeps their values, so a later application can tell the settings the user
# changed since from the ones the look wrote.
LOOK_SETTINGS=(
    "org.gnome.desktop.interface gtk-theme"
    "org.gnome.desktop.interface icon-theme"
    "org.gnome.desktop.interface font-name"
    "org.gnome.desktop.interface document-font-name"
    "org.gnome.desktop.interface monospace-font-name"
    "org.gnome.desktop.interface color-scheme"
    "org.gnome.desktop.background picture-uri"
    "org.gnome.desktop.background picture-uri-dark"
    "org.gnome.desktop.background picture-options"
    "org.gnome.desktop.background primary-color"
    "org.gnome.desktop.background secondary-color"
    "org.gnome.desktop.background color-shading-type"
    "org.gnome.desktop.screensaver picture-uri"
    "org.gnome.desktop.screensaver picture-options"
    "org.gnome.desktop.screensaver primary-color"
    "org.gnome.desktop.screensaver secondary-color"
    "org.gnome.desktop.screensaver color-shading-type"
)

# The directory of the look in use, set when its resources are loaded; empty
# when there is no look to load
ACTIVE_LOOK_PATH=""

DEFAULT_SESSION_TYPE="i3"

# Preprocessor for Xresources files; keeps non-ASCII values as they are
XRES_CPP="/usr/lib/regolith/regolith-xres-cpp"

# Font settings (regolith-look font): the helper that derives the look's font
# resources from them, and the launcher stylesheet it derives from the look's
FONT_HELPER="/usr/lib/regolith/regolith-look-font"
FONT_STYLESHEET_FILE="$HOME/.config/regolith3/generated/ilia.css"

# Light/dark look pair (regolith-look style-pair): the Regolith Xresources
# entries naming the two looks, and the session's follower of the style
STYLE_PAIR_LIGHT_KEY="regolith.look.light"
STYLE_PAIR_DARK_KEY="regolith.look.dark"
REGOLITH_LOOK="/usr/bin/regolith-look"

# Set the default resource getter
RESOURCE_GETTER="xrescat"
if [ "${XDG_SESSION_TYPE-}" == "wayland" ]; then
	RESOURCE_GETTER="trawlcat"
fi

# Add the variables set in environment.d to the environment of a session that
# gnome-session runs itself (--builtin), as systemd gives them to the services
# of a systemd-managed session. Variables of the login environment win, as in
# that session, where gnome-session imports them into the user manager.
# Ubuntu and Debian link /etc/environment into environment.d, so the PATH
# Ubuntu sets there would otherwise replace the PATH that ~/.profile set.
import_environment_d() {
    local generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    local line name
    [ -x "$generator" ] || return 0
    while IFS= read -r line; do
        name=${line%%=*}
        [[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
        # The generator quotes values for the shell, as in VAR="a b"
        if [ -z "${!name+set}" ]; then
            eval "export -- $line"
        fi
    done < <("$generator")
}

# Drop the IPC socket variables of an earlier session. The sway session puts
# SWAYSOCK and I3SOCK into the systemd user environment, and the user manager
# outlives a logout while the user has another session (ssh, lingering, a
# quick new login), so the next session's services and window manager inherit
# them. i3 takes I3SOCK as the path for its own IPC socket, so it would listen
# on the dead sway socket's path, and a stale SWAYSOCK makes tools believe
# they run under sway. The window managers set the variables they need.
clear_wm_sockets() {
    unset I3SOCK SWAYSOCK
    systemctl --user unset-environment I3SOCK SWAYSOCK 2>/dev/null || :
}

# Regolith sessions use their own dconf profile: a Regolith user database on top
# of the databases the user's other desktops use, so settings written in
# Regolith don't show up in plain GNOME. Unchanged keys still read through.
# (dconf database names allow only letters, digits and underscores.)
REGOLITH_DCONF_DB="regolith"
REGOLITH_DCONF_PROFILE_HEADER="# Desktop settings of the Regolith sessions, written by regolith-session"
REGOLITH_DCONF_PLAIN_PREFIX="# DCONF_PROFILE without Regolith: "

# Next to dconf's own runtime profile, so Flatpak apps with dconf access see it
regolith_dconf_profile_file() {
    echo "${XDG_RUNTIME_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}}/dconf/regolith-profile"
}

# is_regolith_dconf_profile <DCONF_PROFILE>: whether it names Regolith's profile
is_regolith_dconf_profile() {
    [[ ${1-} == /* ]] && [ -f "$1" ] \
        && [ "$(head -n 1 "$1" 2>/dev/null)" == "$REGOLITH_DCONF_PROFILE_HEADER" ]
}

# regolith_dconf_plain_profile <file>: print the DCONF_PROFILE that Regolith's
# profile <file> was written for, empty for none
regolith_dconf_plain_profile() {
    local line
    while IFS= read -r line; do
        if [[ $line == "$REGOLITH_DCONF_PLAIN_PREFIX"* ]]; then
            line=${line#"$REGOLITH_DCONF_PLAIN_PREFIX"}
            is_regolith_dconf_profile "$line" || echo "$line"
            return 0
        fi
    done < "$1"
}

# find_dconf_profile <name>: print the file of the dconf profile <name> as dconf
# finds it: a path as it is, a name in /etc/dconf/profile and then in the
# dconf/profile directories of the data directories
find_dconf_profile() {
    local name=$1 dir dirs
    if [[ $name == /* ]]; then
        [ -e "$name" ] || return 1
        echo "$name"
        return 0
    fi
    IFS=: read -r -a dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for dir in /etc "${dirs[@]}"; do
        if [ -n "$dir" ] && [ -e "$dir/dconf/profile/$name" ]; then
            echo "$dir/dconf/profile/$name"
            return 0
        fi
    done
    return 1
}

# plain_dconf_sources <DCONF_PROFILE>: print the database lines of the dconf
# profile a non-Regolith session would use. Fails if Regolith's database can't
# be put on top of them (no such profile, no user-db first, or a mandatory one).
plain_dconf_sources() {
    local profile=$1 file sources
    local runtime_profile="${XDG_RUNTIME_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}}/dconf/profile"
    # A mandatory profile: dconf ignores DCONF_PROFILE
    [ ! -e "/run/dconf/user/$(id -u)" ] || return 1
    if [ -n "$profile" ]; then
        file=$(find_dconf_profile "$profile") || return 1
    elif [ -e "$runtime_profile" ]; then
        file=$runtime_profile
    elif ! file=$(find_dconf_profile user); then
        echo "user-db:user"
        return 0
    fi
    # Just the database lines
    sources=$(sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
                  -e '/^\(user\|system\|service\|file\)-db:/!d' "$file") \
        || return 1
    [[ $sources == user-db:* ]] || return 1
    echo "$sources"
}

# use_regolith_settings [--outside-session]: write Regolith's dconf profile and
# export DCONF_PROFILE pointing at it. With --outside-session (for tools run
# outside a session) and no DCONF_PROFILE, reuse the last session's profile.
# Sets REGOLITH_SETTINGS_DB and PLAIN_SETTINGS_DB, both empty if it can't.
use_regolith_settings() {
    local file plain=${DCONF_PROFILE-} sources db n=1 profile tmp
    REGOLITH_SETTINGS_DB="" PLAIN_SETTINGS_DB=""
    file=$(regolith_dconf_profile_file)
    if is_regolith_dconf_profile "$plain"; then
        plain=$(regolith_dconf_plain_profile "$plain")
    elif [ -z "$plain" ] && [ "${1-}" == "--outside-session" ] \
         && is_regolith_dconf_profile "$file"; then
        plain=$(regolith_dconf_plain_profile "$file")
    fi
    if ! sources=$(plain_dconf_sources "$plain"); then
        echo "Regolith's desktop settings can't be kept apart with the dconf profile ${plain:-user}" >&2
        if [ -n "$plain" ]; then
            export DCONF_PROFILE="$plain"
        else
            unset DCONF_PROFILE
        fi
        return 0
    fi
    # A name none of the user's own databases has
    db=$REGOLITH_DCONF_DB
    while grep -qxF "user-db:$db" <<< "$sources"; do
        n=$((n + 1))
        db="${REGOLITH_DCONF_DB}_$n"
    done
    profile=$(printf '%s\n' "$REGOLITH_DCONF_PROFILE_HEADER" \
                  "$REGOLITH_DCONF_PLAIN_PREFIX$plain" "user-db:$db" "$sources")
    # Replace atomically: clients read it when they start
    if [ "$(cat "$file" 2>/dev/null)" != "$profile" ]; then
        (umask 077 && mkdir -p "${file%/*}")
        tmp=$(mktemp "$file.XXXXXX")
        echo "$profile" > "$tmp"
        mv -f "$tmp" "$file"
    fi
    export DCONF_PROFILE="$file"
    REGOLITH_SETTINGS_DB=$db
    PLAIN_SETTINGS_DB=${sources%%$'\n'*}
    PLAIN_SETTINGS_DB=${PLAIN_SETTINGS_DB#user-db:}
}

# skip_dconf_locked_keys <command...>: run <command> (a look's load_look) with
# "gsettings set" skipping keys an administrator made read-only with a dconf
# lock (/etc/dconf/db/*.d/locks). Setting one fails and stops the look halfway.
# While a light/dark look pair follows the style, the look's color-scheme
# loses to the user's: the loader leaves it as it is.
skip_dconf_locked_keys() {
    # shellcheck disable=SC2329 # the look's loader calls it
    gsettings() {
        if [ "${1-}" == "set" ] && [ "$#" -eq 4 ] && [ "$STYLE_PAIR_ACTIVE" == "true" ] \
           && [ "$2" == "org.gnome.desktop.interface" ] && [ "$3" == "color-scheme" ]; then
            return 0
        fi
        if [ "${1-}" == "set" ] && [ "$#" -eq 4 ] \
           && [ "$(command gsettings writable "$2" "$3" 2>/dev/null)" == "false" ]; then
            echo "Not setting $2 $3: read-only (dconf lock)" >&2
            return 0
        fi
        command gsettings "$@"
    }
    "$@"
    unset -f gsettings
}

# Sets WM_CONFIG_FILE to the configuration of a window manager: the first
# settings file of <user directory>/<wm>/config and <administrator
# directory>/<wm>/config, the most important first, or the shipped one
resolve_wm_config_file() { # resolve_wm_config_file <i3|sway> <shipped config>
    local dir
    for dir in "$USER_CONFIG_DIR" "${SYSTEM_CONFIG_DIRS[@]}"; do
        if is_settings_file "$dir/$1/config"; then
            WM_CONFIG_FILE="$dir/$1/config"
            return 0
        fi
    done
    WM_CONFIG_FILE="$2"
}

# Determine where the default i3 and sway config files are
# Sets I3_CONFIG_FILE and SWAY_CONFIG_FILE
resolve_default_config_file() {
    resolve_wm_config_file i3 "$DEFAULT_SYS_I3_CONFIG_FILE"
    I3_CONFIG_FILE="$WM_CONFIG_FILE"
    resolve_wm_config_file sway "$DEFAULT_SYS_SWAY_CONFIG_FILE"
    SWAY_CONFIG_FILE="$WM_CONFIG_FILE"
}

# The running window manager keeps the configuration file it started with
# (i3 restarts and sway reloads with the same path): a file created since then
# in a stronger layer takes effect at the next start. Fails when the window
# manager reports a configuration file that is no longer there: restarting i3
# with it would end the session, and sway would refuse to reload. Succeeds
# when the window manager can't be asked.
wm_config_present() {
    local ipc=i3-msg raw=() file
    if [[ ${XDG_SESSION_TYPE-} == "wayland" ]]; then
        ipc=swaymsg
        raw=(-r) # JSON, as i3-msg prints it
    fi
    # The path, unescaped from the JSON reply
    file=$("$ipc" "${raw[@]}" -t get_version 2>/dev/null \
        | sed -n 's/.*"loaded_config_file_name": *"\(\([^"\\]\|\\.\)*\)".*/\1/p' \
        | sed 's/\\\(.\)/\1/g') || return 0
    [ -z "$file" ] || is_settings_file "$file"
}

# Print the paths <dir>/<name> of the administrator directories, the weakest
# first, and of the user's directory, one per line, whether they are there or
# not
layer_files() { # layer_files <name>
    local i
    for (( i = ${#SYSTEM_CONFIG_DIRS[@]} - 1; i >= 0; i-- )); do
        printf '%s\n' "${SYSTEM_CONFIG_DIRS[i]}/$1"
    done
    printf '%s\n' "$USER_CONFIG_DIR/$1"
}

# Print the settings files <dir>/<name> of the administrator directories,
# the weakest first, and of the user's directory, one per line
layer_settings_files() { # layer_settings_files <name>
    local file
    while IFS= read -r file; do
        if is_settings_file "$file"; then
            printf '%s\n' "$file"
        fi
    done < <(layer_files "$1")
}

# The paths a command has already named on stderr as unusable, one per line
XRES_NAMED_PATHS=""

# Write a message about a resource file to stderr, unless one about that path
# has already been written: a login or a refresh names each source it passes
# over once, though it may look at it more than once.
xres_name_once() { # xres_name_once <path> <message>
    case $'\n'"$XRES_NAMED_PATHS" in
        *$'\n'"$1"$'\n'*) return 0 ;;
    esac
    XRES_NAMED_PATHS+="$1"$'\n'
    echo "$2" >&2
}

# Succeed if an X resource file can be read. One that is there but cannot be
# used as a file (no permission, a link to nowhere, a directory, a FIFO or a
# device) is named on stderr and passed over, so that it does not stop the
# login.
xres_file_readable() { # xres_file_readable <file>
    if [ -f "$1" ] && [ -r "$1" ]; then
        return 0
    fi
    if [ -e "$1" ] || [ -L "$1" ]; then
        xres_name_once "$1" "Skipping X resources from $1: not a readable file"
    fi
    return 1
}

# Sets LAYER_XRESOURCE_FILES to the Xresources files of the administrators,
# the weakest first, and the user's. Unlike other settings files, one that is
# there but can't be read is named on stderr, as the other resource files are.
resolve_layer_xres_files() {
    local file
    LAYER_XRESOURCE_FILES=()
    while IFS= read -r file; do
        if xres_file_readable "$file"; then
            LAYER_XRESOURCE_FILES+=("$file")
        fi
    done < <(layer_files Xresources)
}

# Merge an X resource file into the store of a session, the X server's
# resource database (xrdb) or trawl's (trawldb), if it can be read. A file
# the tool or the preprocessor fails on does not stop the login either.
merge_res_file() { # merge_res_file <xrdb|trawldb> <file> <options>...
    local tool=$1 file=$2 merge=-merge
    shift 2
    [ "$tool" != trawldb ] || merge=--merge
    xres_file_readable "$file" || return 0
    "$tool" "$@" "$merge" "$file" || echo "Could not merge X resources from $file" >&2
}

# Print an Xresources file preprocessed, or fail when it does not preprocess:
# an include that cannot be found or read, or includes that chase each other
# in a circle. A quoted #include is looked up next to the including file
# first, then in the directories of -I options given, then in
# XRES_INCLUDE_DIRS, and an angle-bracket one only in those directories. The
# file and the directories are passed as arguments: xrdb and trawld would
# hand them to the preprocessor on a command line split at spaces.
preprocess_xres_file() { # preprocess_xres_file <file> [<cpp option>...]
    local file=$1 dir include_args=()
    shift
    for dir in "${XRES_INCLUDE_DIRS[@]}"; do
        include_args+=(-I "$dir")
    done
    "$XRES_CPP" -P -nostdinc "$@" "${include_args[@]}" "$file"
}

# Sets XRDB_SYMBOLS to the symbols xrdb defines for the preprocessor
# (SERVERHOST, WIDTH, COLOR and so on), as xrdb passes them: without the
# shell quotes 'xrdb -symbols' prints around some values
xrdb_symbols() {
    local symbol
    XRDB_SYMBOLS=()
    while IFS= read -r symbol; do
        if [[ "$symbol" =~ ^(-D[^=]+=)\"(.*)\"$ ]]; then
            symbol="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"
        fi
        XRDB_SYMBOLS+=("$symbol")
    done < <(xrdb -symbols 2>/dev/null)
}

# Preprocess and merge an Xresources file into the X resources, if it can be
# read. xrdb merges whatever the preprocessor printed before it failed, so
# preprocess here, with xrdb's symbols, and merge the file only when all of
# it preprocessed. A file that does not preprocess or merge is named on
# stderr and does not stop the login.
xrdb_merge_file() { # xrdb_merge_file <file> [<cpp option>...]
    local file=$1 resources
    shift
    xres_file_readable "$file" || return 0
    xrdb_symbols
    if resources=$(preprocess_xres_file "$file" "$@" "${XRDB_SYMBOLS[@]}") \
       && printf '%s\n' "$resources" | xrdb -nocpp -merge; then
        return 0
    fi
    echo "Could not merge X resources from $file" >&2
}

xrdb_merge_files() { # xrdb_merge_files <file>...
    local file
    for file in "$@"; do
        xrdb_merge_file "$file"
    done
}

# Preprocess and merge an Xresources file into trawl, as xrdb_merge_file does
# into the X resources. trawld would run the preprocessor itself, in its own
# environment: preprocess here instead and merge the result as it is. trawld
# reads the result by its path, from the session's runtime directory, as
# trawl_sway_cleanup does.
trawl_merge_file() { # trawl_merge_file <file> [<cpp option>...]
    local file=$1 out="$XDG_RUNTIME_DIR/trawl_merge.$$.tmp" merged=false
    shift
    xres_file_readable "$file" || return 0
    if preprocess_xres_file "$file" "$@" > "$out" \
       && trawldb --nocpp --merge "$out"; then
        merged=true
    fi
    rm -f "$out"
    $merged || echo "Could not merge X resources from $file" >&2
}

trawl_merge_files() { # trawl_merge_files <file>...
    local file
    for file in "$@"; do
        trawl_merge_file "$file"
    done
}

# Load default Xresources: ~/.Xdefaults, then ~/.Xresources, which wins.
# #include <file> in them means a file in the home directory, as in the X
# logins of openSUSE and others, then one in the Regolith Xresources.d
# directories.
load_standard_xres() {
    xrdb_merge_file "$BASELINE_XDEFAULTS_FILE" -I "$HOME"
    xrdb_merge_file "$BASELINE_XRESOURCE_FILE" -I "$HOME"
}

# Load default Xresources into trawl, as load_standard_xres does into X
load_standard_trawlres() {
    trawl_merge_file "$BASELINE_XDEFAULTS_FILE" -I "$HOME"
    trawl_merge_file "$BASELINE_XRESOURCE_FILE" -I "$HOME"
}

# Print NAME=VALUE, each ending with a NUL, for the session environment files
# <wm>/env of the administrators, the weakest first, then of the user. A line
# holds NAME=VALUE, NAME a shell identifier; empty lines, lines starting with
# '#' or ';' and any other line are skipped. A value of two or more
# characters that opens and closes with the same single or double quote, and
# holds no other one of that mark, sheds those two marks; any other value,
# such as 'a' 'b', stays as written. Nothing is expanded or run.
session_environment() { # session_environment <i3|sway>
    local file line name value quote inner
    while IFS= read -r file; do
        while IFS= read -r line || [ -n "$line" ]; do
            case $line in
                '' | '#'* | ';'*) continue ;;
                *=*) ;;
                *) continue ;;
            esac
            name=${line%%=*}
            value=${line#*=}
            [[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
            if [ "${#value}" -ge 2 ]; then
                quote=${value:0:1}
                inner=${value:1:${#value}-2}
                if [[ ( "$quote" == \" || "$quote" == \' ) &&
                      "${value: -1}" == "$quote" && "$inner" != *"$quote"* ]]; then
                    value=$inner
                fi
            fi
            printf '%s=%s\0' "$name" "$value"
        done < "$file"
    done < <(layer_settings_files "$1/env")
}

# Export the session environment files' variables, so that they reach the
# window manager and everything it starts. Later files win, and all of them
# win over the environment the session started with.
load_session_environment() { # load_session_environment <i3|sway>
    local assignment
    local -a assignments=()
    mapfile -d '' -t assignments < <(session_environment "$1" 2>/dev/null)
    for assignment in "${assignments[@]}"; do
        # A name the shell will not export (a read-only one such as UID) is
        # passed over: exporting it would end this script, so try it in a
        # subshell first. The argument is NAME=VALUE.
        # shellcheck disable=SC2163
        if (export -- "$assignment") 2>/dev/null; then
            export -- "$assignment"
        fi
    done
}

# Change the quotes in workspace names from double to to single.
# Due to a limitation of the preprocessor they have double quotes.
# The i3-wm workspace command fails with double quotes in the name
# grep exits 1 when no workspace names are defined; callers run with
# "set -e -o pipefail", so that must not end the script (it once stopped
# the X11 login before i3 started, which is why the call was removed then).
xres_i3_cleanup() {
    xrdb -query | { grep wm.workspace. || true; } | sed "s/\"/'/g" | xrdb -nocpp -merge
}

trawl_sway_cleanup() {
    trawldb --query wm.workspace.|sed "s/\"/'/g" > $XDG_RUNTIME_DIR/trawl_sway_cleanup.tmp
    trawldb --nocpp --merge $XDG_RUNTIME_DIR/trawl_sway_cleanup.tmp
}

# Workspace names
# The workspace keys run "workspace number $wsN", where $wsN is the value of
# wm.workspace.NN.name, for the workspaces 1 to 19. The window managers take
# the number of the workspace from the leading digits of the name, so a name
# without them (wm.workspace.01.name: terminal), or one that starts with
# another number (wm.workspace.04.name: 2024 plans), breaks the keys of that
# workspace, and an empty name breaks them in i3.
WORKSPACE_NAME_COUNT=19

# workspace_name_with_number <N> <value>: print the value in the form the
# workspace keys of workspace N need: as it is if its leading digits are the
# number N (1, 01, 1: term), N if it is empty, otherwise N: and the value.
workspace_name_with_number() {
    local n=$1 value=$2 digits
    digits=${value%%[!0-9]*}
    while [[ $digits == 0?* ]]; do
        digits=${digits#0}
    done
    if [ -z "$value" ]; then
        printf '%s' "$n"
    elif [ "$digits" = "$n" ]; then
        printf '%s' "$value"
    else
        printf '%s:%s' "$n" "$value"
    fi
}

# workspace_name_values <array>: read the lines of xrdb -query or trawldb
# --query from stdin and set <array>[N] to the value of wm.workspace.NN.name
# as the database lists it: xrdb escapes backslashes and line breaks, trawl
# keeps the text of the file. Unset names stay unset.
# shellcheck disable=SC2034 # values_ref is the caller's array
workspace_name_values() {
    local -n values_ref=$1
    local line key n
    values_ref=()
    while IFS= read -r line || [ -n "$line" ]; do
        key=${line%%:*}
        [[ $key =~ ^wm\.workspace\.([0-9][0-9])\.name[[:space:]]*$ ]] || continue
        n=$((10#${BASH_REMATCH[1]}))
        (( n >= 1 && n <= WORKSPACE_NAME_COUNT )) || continue
        line=${line#*:}
        values_ref[n]=${line#"${line%%[![:space:]]*}"}
    done
}

# numbered_workspace_name_lines: read the lines of xrdb -query or trawldb
# --query from stdin and print a resource line for each wm.workspace.NN.name
# that lacks the number of its workspace. Unset names stay unset: the window
# manager configs default them to N. The values stay as the database lists
# them, so they merge back unchanged.
numbered_workspace_name_lines() {
    local -a values=()
    local n stored
    workspace_name_values values
    for n in "${!values[@]}"; do
        stored=$(workspace_name_with_number "$n" "${values[n]}")
        if [ "$stored" != "${values[n]}" ]; then
            printf 'wm.workspace.%02d.name: %s\n' "$n" "$stored"
        fi
    done
}

# Give every workspace name the number of its workspace, in the X resources
xres_number_workspace_names() {
    local lines
    lines=$(xrdb -query | numbered_workspace_name_lines)
    if [ -n "$lines" ]; then
        printf '%s\n' "$lines" | xrdb -nocpp -merge
    fi
}

# Give every workspace name the number of its workspace, in trawl
trawl_number_workspace_names() {
    local lines
    lines=$(trawldb --query wm.workspace. | numbered_workspace_name_lines)
    if [ -n "$lines" ]; then
        printf '%s\n' "$lines" > "$XDG_RUNTIME_DIR/trawl_workspace_names.tmp"
        trawldb --nocpp --merge "$XDG_RUNTIME_DIR/trawl_workspace_names.tmp"
    fi
}

# i3_workspace_name <value>: print the name i3 gives the workspace of a
# wm.workspace.NN.name value as xrdb -query lists it. i3 reads the resource
# with xcb-xrm, which turns \\, \n and octal escapes into characters and keeps
# other backslashes. The workspace keys then pass it unquoted to the workspace
# command, whose name ends at a ";", a "," or a line break and which turns \\
# and \" into \ and ".
i3_workspace_name() {
    local in=$1 out="" c next i=0
    while [ "$i" -lt "${#in}" ]; do
        c=${in:i:1}
        next=${in:i+1:1}
        if [ "$c" = "\\" ] && [ "$next" = "\\" ]; then
            out+="\\"; i=$((i + 2))
        elif [ "$c" = "\\" ] && [ "$next" = n ]; then
            out+=$'\n'; i=$((i + 2))
        elif [ "$c" = "\\" ] && [[ ${in:i+1:3} =~ ^[0-7]{3}$ ]]; then
            printf -v c '%b' "\\0${in:i+1:3}"
            out+=$c; i=$((i + 4))
        else
            out+=$c; i=$((i + 1))
        fi
    done
    in=${out#"${out%%[!$' \t']*}"}
    in=${in%%[;,$'\r\n']*}
    out="" i=0
    while [ "$i" -lt "${#in}" ]; do
        c=${in:i:1}
        next=${in:i+1:1}
        if [ "$c" = "\\" ] && { [ "$next" = "\\" ] || [ "$next" = '"' ]; }; then
            c=$next; i=$((i + 1))
        fi
        out+=$c; i=$((i + 1))
    done
    printf '%s' "${out:-}"
}

# sway_unescape <text>: print the text as sway's config reader unescapes the
# arguments of a line: C escapes become characters, \0 ends the text, a
# trailing backslash goes and other backslashes stay.
sway_unescape() {
    local in=$1 out="" c hex i=0
    while [ "$i" -lt "${#in}" ]; do
        c=${in:i:1}
        i=$((i + 1))
        if [ "$c" != "\\" ]; then
            out+=$c
            continue
        fi
        c=${in:i:1}
        i=$((i + 1))
        case $c in
            '') ;;
            0) break ;;
            a) out+=$'\a' ;;
            b) out+=$'\b' ;;
            f) out+=$'\f' ;;
            n) out+=$'\n' ;;
            r) out+=$'\r' ;;
            t) out+=$'\t' ;;
            v) out+=$'\v' ;;
            "\\" | "'" | '"' | '?') out+=$c ;;
            x)
                hex=${in:i:2}
                hex=${hex%%[!0-9A-Fa-f]*}
                if [ -n "$hex" ]; then
                    printf -v c '%b' "\\x$hex"
                    out+=$c; i=$((i + ${#hex}))
                else
                    out+="\\x"
                fi ;;
            *) out+="\\$c" ;;
        esac
    done
    printf '%s' "$out"
}

# sway_workspace_name <value>: print the name sway gives the workspace of a
# wm.workspace.NN.name value as trawl holds it. The sway config sets $wsN to
# the value in double quotes and binds the workspace keys to "workspace
# number $wsN"; both lines unescape it. Running the binding then drops the
# quotes that no backslash escapes.
sway_workspace_name() {
    local in out="" c i=0 in_str=false in_chr=false escaped=false
    # The dots keep a final line break, which $(...) would drop
    in=$(sway_unescape "$1"; printf .)
    in=$(sway_unescape "${in%.}"; printf .)
    in=\"${in%.}\"
    while [ "$i" -lt "${#in}" ]; do
        c=${in:i:1}
        i=$((i + 1))
        if [ "$c" = "'" ] && ! $in_str && ! $escaped; then
            if $in_chr; then in_chr=false; else in_chr=true; fi
            continue
        elif [ "$c" = '"' ] && ! $in_chr && ! $escaped; then
            if $in_str; then in_str=false; else in_str=true; fi
            continue
        elif [ "$c" = "\\" ]; then
            if $escaped; then escaped=false; else escaped=true; fi
        else
            escaped=false
        fi
        out+=$c
    done
    printf '%s' "$out"
}

# workspace_names <array>: set <array>[N] to the name that the window manager
# of this session gives workspace N from the current wm.workspace.NN.name, or
# N where it is unset or empty
workspace_names() {
    local -n names_ref=$1
    local -a values=()
    local n
    names_ref=()
    if [ "${XDG_SESSION_TYPE-}" == "wayland" ]; then
        workspace_name_values values < <(trawldb --query wm.workspace. 2>/dev/null)
    else
        workspace_name_values values < <(xrdb -query 2>/dev/null)
    fi
    for n in $(seq "$WORKSPACE_NAME_COUNT"); do
        if [ -z "${values[n]-}" ]; then
            names_ref[n]=$n
        elif [ "${XDG_SESSION_TYPE-}" == "wayland" ]; then
            names_ref[n]=$(sway_workspace_name "${values[n]}"; printf .)
            names_ref[n]=${names_ref[n]%.}
        else
            names_ref[n]=$(i3_workspace_name "${values[n]}")
        fi
    done
}

# Set DEFAULT_XRESOURCE_LOOK_PATH to the look used when regolith.look.path is
# not set: the most recently installed look directory, by birth time, as
# package updates change the mtime. Use the mtime where there is no birth time.
resolve_default_look_path() {
    local by_birth=--time=birth newest
    if stat -c %W "$DEFAULT_LOOK_ROOT"/*/ 2>/dev/null | grep -vx '[1-9][0-9]*' >/dev/null; then
        by_birth=
    fi
    newest=$(ls -td ${by_birth:+"$by_birth"} "$DEFAULT_LOOK_ROOT"/*/ 2>/dev/null | head -n 1) || true
    if [ -d "$newest" ]; then
        DEFAULT_XRESOURCE_LOOK_PATH="${newest%/}"
    fi
}

# Set ACTIVE_LOOK_PATH to the directory of the look whose root file
# LOOK_STYLE_ROOT_FILE is, written the same way whichever way it was found
set_active_look_path() {
    ACTIVE_LOOK_PATH=$(realpath -m -s -- "${LOOK_STYLE_ROOT_FILE%/root}")
}

# Set LOOK_STYLE_ROOT_PATH to the look in use, from the resources merged so
# far: the directory regolith.look.path names, when it holds a root file, or
# else the most recently installed look. LOOK_STYLE_ROOT_FILE is its root.
# The resource getter fails while the store holds no resources at all, as at
# a login without a display manager and without any resource file.
resolve_look_path() { # resolve_look_path <xrescat|trawlcat>
    resolve_default_look_path

    LOOK_STYLE_ROOT_PATH=$("$1" regolith.look.path "$DEFAULT_XRESOURCE_LOOK_PATH" 2>/dev/null) \
        || LOOK_STYLE_ROOT_PATH=""

    if [ -z "$LOOK_STYLE_ROOT_PATH" ] || ! is_settings_file "$LOOK_STYLE_ROOT_PATH/root"; then
        LOOK_STYLE_ROOT_PATH="$DEFAULT_XRESOURCE_LOOK_PATH"
    fi
    LOOK_STYLE_ROOT_FILE="$LOOK_STYLE_ROOT_PATH/root"
}

# 1. Load the administrators' and the user's Xresources, the user's last
# 2. Load the Regolith Look Xresource as they define it, or the default
# 3. Re-merge the administrators' and the user's Xresources over the look
load_regolith_xres() {
    resolve_layer_xres_files

    if [ "${#LAYER_XRESOURCE_FILES[@]}" -gt 0 ]; then
        xrdb_merge_files "${LAYER_XRESOURCE_FILES[@]}"
    fi

    resolve_look_path xrescat

    ACTIVE_LOOK_PATH=""
    if is_settings_file "$LOOK_STYLE_ROOT_FILE"; then
        xrdb_merge_file "$LOOK_STYLE_ROOT_FILE"
        set_active_look_path
    fi #TODO: emit some dialog notifying user of invalid configuration on else

    if [ "${#LAYER_XRESOURCE_FILES[@]}" -gt 0 ]; then
        xrdb_merge_files "${LAYER_XRESOURCE_FILES[@]}"
    fi
}

# In the X11 session gsd-xsettings owns Xft.dpi: it publishes 96 dpi times
# org.gnome.desktop.interface text-scaling-factor, times the UI scale of GNOME
# Flashback, over XSETTINGS, where GTK reads it, and writes the same value into
# the X resources over the user's own. To keep an Xft.dpi set in ~/.Xdefaults,
# ~/.Xresources or the administrators' or the user's Regolith Xresources
# working, set the text scaling factor that makes gsd-xsettings publish that
# value, and publish it in the X resources the same way, over a look's own
# Xft.dpi. The system resources don't count: they are the machine's defaults,
# not a choice of the user's. The factor is recorded so that removing Xft.dpi
# later resets it, unless it was changed elsewhere in the meantime.
apply_user_xft_dpi() {
    local file resources value dpi="" current scale=1 factor home_include
    xrdb_symbols
    resolve_layer_xres_files
    # Later files win, as in the login path. A value that is not a plain
    # number is ignored, as is a file that does not preprocess. The login has
    # already named the files it could not read.
    for file in "$BASELINE_XDEFAULTS_FILE" "$BASELINE_XRESOURCE_FILE" "${LAYER_XRESOURCE_FILES[@]}"; do
        is_settings_file "$file" || continue
        # The login looks up #include <file> of these two in the home directory
        home_include=()
        case $file in
            "$BASELINE_XDEFAULTS_FILE" | "$BASELINE_XRESOURCE_FILE") home_include=(-I "$HOME") ;;
        esac
        resources=$(preprocess_xres_file "$file" "${home_include[@]}" "${XRDB_SYMBOLS[@]}" 2>/dev/null) || continue
        value=$(printf '%s\n' "$resources" | xrdb -n -nocpp -load 2>/dev/null \
                | sed -n 's/^Xft\.dpi:[[:space:]]*//p' | tail -n 1) || true
        case $value in
            '') ;;
            *[!0-9.]* | .* | *.*.*)
                echo "Ignoring Xft.dpi: $value is not a number" >&2 ;;
            *)
                dpi=$value ;;
        esac
    done
    if [ -n "$dpi" ]; then
        printf 'Xft.dpi: %s\n' "$dpi" | xrdb -nocpp -merge
    fi

    command -v gsettings >/dev/null 2>&1 || return 0
    current=$(gsettings get org.gnome.desktop.interface text-scaling-factor 2>/dev/null) || return 0

    if [ -z "$dpi" ]; then
        if [ -f "$XFT_DPI_STATE_FILE" ]; then
            if same_number "$current" "$(cat "$XFT_DPI_STATE_FILE")"; then
                gsettings reset org.gnome.desktop.interface text-scaling-factor
            fi
            rm -f "$XFT_DPI_STATE_FILE"
        fi
        return 0
    fi

    # gsd-xsettings uses a UI scale of 1 if GNOME Flashback does not answer.
    # Flashback starts with the session, so wait for it briefly.
    if command -v gdbus >/dev/null 2>&1 \
       && gdbus wait --session --timeout 5 org.gnome.Mutter.X11 >/dev/null 2>&1; then
        scale=$(gdbus call --session --dest org.gnome.Mutter.X11 \
                    --object-path /org/gnome/Mutter/X11 \
                    --method org.freedesktop.DBus.Properties.Get \
                    org.gnome.Mutter.X11 UiScalingFactor 2>/dev/null \
                | tr -cd '0-9') || true
        [ "${scale:-0}" -ge 1 ] 2>/dev/null || scale=1
    fi
    factor=$(awk -v dpi="$dpi" -v scale="$scale" 'BEGIN { printf "%.17g", dpi / (96 * scale) }')
    if ! same_number "$current" "$factor"; then
        gsettings set org.gnome.desktop.interface text-scaling-factor "$factor"
    fi
    mkdir -p "${XFT_DPI_STATE_FILE%/*}"
    echo "$factor" > "$XFT_DPI_STATE_FILE"
}

same_number() { # same_number <a> <b>
    awk -v a="$1" -v b="$2" 'BEGIN { exit !((a - b) ^ 2 < 1e-12) }'
}

# Loads the Xresource files into trawl, as load_regolith_xres does
# NOTE: Will load sway specific reource files
load_regolith_trawlres() {
    resolve_layer_xres_files

    if [ "${#LAYER_XRESOURCE_FILES[@]}" -gt 0 ]; then
        trawl_merge_files "${LAYER_XRESOURCE_FILES[@]}"
    fi

    resolve_look_path trawlcat

    ACTIVE_LOOK_PATH=""
    if is_settings_file "$LOOK_STYLE_ROOT_FILE"; then
        trawl_merge_file "$LOOK_STYLE_ROOT_FILE"
        set_active_look_path
    fi #TODO: emit some dialog notifying user of invalid configuration on else

    if [ "${#LAYER_XRESOURCE_FILES[@]}" -gt 0 ]; then
        trawl_merge_files "${LAYER_XRESOURCE_FILES[@]}"
    fi
}

# Merge the system resources, as the X login of each distribution does where
# no display manager has loaded them:
# - Debian and Ubuntu: the snippets in the /etc/X11/Xresources directory
# - Fedora and openSUSE: the /etc/X11/Xresources file, without preprocessing
# - openSUSE: the vendor copy in /usr/etc, only if /etc has no entry at all
# - Arch: /etc/X11/xinit/.Xresources from its xinitrc, preprocessed, last
load_system_xres() {
    load_system_res xrdb
}

# Merge the same system resources into trawl, for the Wayland session
load_system_trawlres() {
    load_system_res trawldb
}

load_system_res() { # load_system_res <xrdb|trawldb>
    local tool=$1 nocpp=-nocpp cpp=-cpp
    if [ "$tool" = trawldb ]; then
        nocpp=--nocpp
        cpp=--cpp
    fi
    if [ -d "$SYSTEM_XRESOURCES" ]; then
        load_system_res_dir "$tool" "$nocpp" "$SYSTEM_XRESOURCES"
    elif [ -e "$SYSTEM_XRESOURCES" ] || [ -L "$SYSTEM_XRESOURCES" ]; then
        merge_res_file "$tool" "$SYSTEM_XRESOURCES" "$nocpp"
    else
        merge_res_file "$tool" "$VENDOR_SYSTEM_XRESOURCES" "$nocpp"
    fi
    merge_res_file "$tool" "$XINIT_SYSTEM_XRESOURCES" "$cpp" "$XRES_CPP"
}

# List the entries of an Xresources directory whose names Debian's Xsession
# takes: letters, digits, _ and - only (no dotfiles, no *.dpkg-old), as expr
# matches them in the session's locale, so that letters such as é count in a
# UTF-8 locale. They are listed in the byte order of their names.
# source ~ https://git.launchpad.net/ubuntu/+source/gdm3/tree/debian/patches/ubuntu/xresources_is_a_dir.patch?h=applied/ubuntu/noble
system_xres_snippets() { # system_xres_snippets <directory>
    local i
    while IFS= read -r i; do
        if expr "$i" : '^[[:alnum:]_-]\+$' > /dev/null; then
            printf '%s\n' "$i"
        fi
    done < <(LC_ALL=C ls --quoting-style=literal -- "$1" 2>/dev/null)
}

# Merge the snippets of an Xresources directory as Debian's Xsession does:
# those system_xres_snippets lists that are readable regular files,
# unpreprocessed. A directory that cannot be read is named on stderr.
load_system_res_dir() { # load_system_res_dir <xrdb|trawldb> <nocpp option> <directory>
    local tool=$1 nocpp=$2 sysresources=$3 merge=-merge i
    [ "$tool" != trawldb ] || merge=--merge
    if [ ! -r "$sysresources" ] || [ ! -x "$sysresources" ]; then
        xres_name_once "$sysresources" "Skipping X resources from $sysresources: not a readable directory"
        return 0
    fi
    while IFS= read -r i; do
        if [ -r "$sysresources/$i" ] && [ -f "$sysresources/$i" ]; then
            "$tool" "$nocpp" "$merge" "$sysresources/$i" \
                || echo "Could not merge X resources from $sysresources/$i" >&2
        fi
    done < <(system_xres_snippets "$sysresources")
}

# The font settings, regolith.font.interface and regolith.font.monospace,
# replace the families of the look's font resources they reach, and their
# style and size where they give one. Resources the user's own files set are
# kept. The launcher's stylesheet is derived from the look's while the
# monospace setting is chosen.
font_settings_chosen() { # font_settings_chosen <xrescat|trawlcat>
    [ -n "$($1 regolith.font.interface "")$($1 regolith.font.monospace "")" ]
}

# Print the resources the font settings derive from the resource dump on stdin
derive_font_resources() {
    "$FONT_HELPER" derive "$USER_XRESOURCE_OVERRIDE_FILE" "$USER_XRESOURCE_SEARCH_PATH" \
        "$FONT_STYLESHEET_FILE"
}

apply_xres_font_settings() {
    local derived
    if ! font_settings_chosen xrescat; then
        rm -f "$FONT_STYLESHEET_FILE"
        return 0
    fi
    derived=$(xrdb -query | derive_font_resources) \
        || echo "Could not apply the font settings" >&2
    if [ -n "$derived" ]; then
        printf '%s\n' "$derived" | xrdb -nocpp -merge
    fi
}

apply_trawl_font_settings() {
    local derived="$XDG_RUNTIME_DIR/trawl_font_settings.tmp"
    if ! font_settings_chosen trawlcat; then
        rm -f "$FONT_STYLESHEET_FILE"
        return 0
    fi
    trawldb --query | derive_font_resources > "$derived" \
        || echo "Could not apply the font settings" >&2
    if [ -s "$derived" ]; then
        trawldb --nocpp --merge "$derived"
    fi
    rm -f "$derived"
}

# Load the X resources as the login does: ~/.Xdefaults and ~/.Xresources
# first, then the look, then the administrators' and the user's Regolith
# Xresources, which win
load_i3_resources() {
    load_standard_xres # ~/.Xdefaults and ~/.Xresources
    load_regolith_xres # the look and the Regolith Xresources of every layer
    apply_xres_font_settings # The fonts chosen with 'regolith-look font'
    xres_i3_cleanup    # Single-quote workspace names for i3
    xres_number_workspace_names # Workspace names start with their number
    apply_user_xft_dpi # Xft.dpi from the files above, through gsd-xsettings
}

# Load the trawl resources as the login does: ~/.Xdefaults and ~/.Xresources
# first, then the look, then the administrators' and the user's Regolith
# Xresources, which win
load_sway_resources() {
    load_standard_trawlres
    load_regolith_trawlres
    # workaround to prevent always loading the default look
    load_regolith_trawlres
    apply_trawl_font_settings
    trawl_sway_cleanup
    trawl_number_workspace_names
}

# Forward the chosen fonts to the desktop settings. The look's loader does
# this whenever it runs; the login, which seldom runs it, calls this every
# time, after the look is applied. A failure must not stop the login.
apply_font_desktop_settings() {
    command -v gsettings >/dev/null 2>&1 || return 0
    local kind key setting value
    for kind in interface monospace; do
        if [ "$kind" == interface ]; then
            key=gtk.font_name setting=font-name
        else
            key=gtk.monospace_font_name setting=monospace-font-name
        fi
        [ -n "$($RESOURCE_GETTER "regolith.font.$kind" "")" ] || continue
        value=$($RESOURCE_GETTER "$key" "")
        [ -n "$value" ] || continue
        gsettings set org.gnome.desktop.interface "$setting" "$value" \
            || echo "Could not set the desktop's $setting to $value" >&2
    done
}

# Start the X resource database again from what it holds before the login
# loads the files: clear it and merge the system resources as a login without
# a display manager does. Loading the files into it then rebuilds it as a login
# does; merging into the old database instead would keep resources that the
# previous look set and the new one doesn't, or that the user removed from
# their files. Resources merged by hand or by programs, outside any file, go
# too, except gsd-xsettings' Xft.* and Xcursor.*: it writes them only when its
# settings change, and X programs (i3 too) take the DPI from Xft.dpi.
clear_xres() {
    local xsettings
    xsettings=$(xrdb -query | grep -E '^(Xft|Xcursor)\.' || true)
    xrdb -remove
    load_system_xres
    if [ -n "$xsettings" ]; then
        printf '%s\n' "$xsettings" | xrdb -nocpp -merge
    fi
}

# Rebuild the X resources from scratch, as the login builds them
reload_i3_resources() {
    clear_xres
    load_i3_resources
}

# Rebuild trawl's resources from scratch. trawld runs as long as the user's
# systemd instance, so it can also hold an earlier session's resources. As in
# the X11 session, the system resources come first: trawl's store starts empty,
# as the X server's does at a login without a display manager.
reload_sway_resources() {
    trawldb --remove
    load_system_trawlres
    load_sway_resources
}

# In the Wayland session, X11 applications read their resources from
# XWayland's resource database, as they read the X server's in the X11
# session; trawl holds them for sway and Regolith's programs only. sway starts
# XWayland with the session in the "force" mode of wm.xwayland.mode, its
# default. In the "enable" mode it starts XWayland on the first connection to
# its display, so nothing connects to it then; "disable" runs no XWayland.
# Succeeds if XWayland runs with the session, its display answers and the X
# resource tools are installed.
xwayland_resources_wanted() {
    [ -n "${DISPLAY-}" ] || return 1
    command -v xrdb >/dev/null 2>&1 || return 1
    command -v xrescat >/dev/null 2>&1 || return 1
    [ "$(trawlcat wm.xwayland.mode force 2>/dev/null)" == force ] || return 1
    xrdb -query >/dev/null 2>&1
}

# Load the X resources into XWayland as the X11 login loads them into the X
# server (load_i3_resources), without the workspace names made for i3 and
# without apply_user_xft_dpi: GNOME Flashback, whose display scale it waits
# for, does not run in the Wayland session
load_xwayland_resources() {
    load_standard_xres # ~/.Xdefaults and ~/.Xresources
    load_regolith_xres # ~/.config/regolith3/Xresources and the look
    apply_xres_font_settings # The fonts chosen with 'regolith-look font'
}

# Rebuild XWayland's X resources from scratch, as reload_i3_resources rebuilds
# the X server's, if XWayland runs with the session
reload_xwayland_resources() {
    xwayland_resources_wanted || return 0
    clear_xres
    load_xwayland_resources
}

# gsd-xsettings writes Xft.dpi and its other resources into the X resources a
# moment after systemd counts it as started, once it owns its D-Bus name; it
# answers D-Bus calls only after that. Make one call before merging into the
# resources, which would race with its write. Without gsd-xsettings on the bus
# it fails at once.
wait_for_xsettings() {
    command -v busctl >/dev/null 2>&1 || return 0
    timeout 5 busctl --user --auto-start=no --timeout=5 call \
        org.gnome.SettingsDaemon.XSettings /org/gtk/Settings \
        org.freedesktop.DBus.Properties Get ss org.gtk.Settings Modules \
        >/dev/null 2>&1 || true
}

# Read the record of the look applied last into APPLIED_LOOK_PATH and
# APPLIED_LOOK_SETTINGS (values by "<schema> <key>"). Sets HAS_LOOK_RECORD to
# "true" if there is a record, "false" if there is none.
read_look_record() {
    local line schema key value
    HAS_LOOK_RECORD=false
    APPLIED_LOOK_PATH=""
    declare -gA APPLIED_LOOK_SETTINGS=()
    [ -f "$LOOK_STATE_FILE" ] || return 0
    while IFS= read -r line; do
        case $line in
            "look "*)
                HAS_LOOK_RECORD=true
                APPLIED_LOOK_PATH=${line#look } ;;
            "setting "*)
                read -r schema key value <<< "${line#setting }"
                if [ -n "$value" ]; then
                    APPLIED_LOOK_SETTINGS["$schema $key"]=$value
                fi ;;
        esac
    done < "$LOOK_STATE_FILE"
}

# Print the current value of every tracked desktop setting that the installed
# schemas have, one "<schema> <key> <value>" line each, the value as gsettings
# prints it
print_look_settings() {
    local setting schema key value
    for setting in "${LOOK_SETTINGS[@]}"; do
        read -r schema key <<< "$setting"
        value=$(gsettings get "$schema" "$key" 2>/dev/null) || continue
        printf '%s %s %s\n' "$schema" "$key" "$value"
    done
}

# Record the active look as the one applied last, with the desktop settings
# as they are now. The file is replaced in one step, so a login that ends
# halfway leaves the previous record.
write_look_record() {
    local tmp
    mkdir -p "${LOOK_STATE_FILE%/*}" && tmp=$(mktemp "$LOOK_STATE_FILE.XXXXXX") || return 1
    if {
        printf 'look %s\n' "$ACTIVE_LOOK_PATH"
        print_look_settings | sed 's/^/setting /'
    } > "$tmp" && mv -f "$tmp" "$LOOK_STATE_FILE"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
}

# Apply the active look: run its loader, the script named by the
# regolith.look.loader resource, and record the look as applied. A look
# without a loader counts as applied without writing a setting.
# With "keep-user", a tracked setting whose value is no longer the recorded
# one was changed by the user since the last application, and gets that
# value back after the loader ran; the others take what the look writes.
# Sets LOOK_LOADER_RAN to "true" if the loader ran, "false" if not.
apply_look() {
    local keep_user=${1-} loader setting schema key value
    local -A before=()
    LOOK_LOADER_RAN=false
    if [ -z "$ACTIVE_LOOK_PATH" ]; then
        echo "No look is installed, no look to apply"
        return 0
    fi
    # The resource getter fails when there are no resources to read at all or
    # trawl is not there; nothing is applied then, and the next login tries
    # again
    if ! loader=$($RESOURCE_GETTER regolith.look.loader "" 2>/dev/null); then
        echo "Could not read regolith.look.loader, the look is not applied"
        return 0
    fi

    # A look without a loader script (a user's own, for one) has no such
    # resource. A loader that is not a settings file is passed over too.
    if is_settings_file "$loader"; then
        if [ "$keep_user" == "keep-user" ]; then
            read_look_record
            while read -r schema key value; do
                before["$schema $key"]=$value
            done < <(print_look_settings)
        fi

        # Load the look-specific script that has a function called load_look()
        # shellcheck disable=SC1090
        source "$loader"
        # Call look function to update UI
        skip_dconf_locked_keys load_look
        LOOK_LOADER_RAN=true

        for setting in "${!before[@]}"; do
            [ -n "${APPLIED_LOOK_SETTINGS[$setting]+set}" ] || continue
            [ "${before[$setting]}" != "${APPLIED_LOOK_SETTINGS[$setting]}" ] || continue
            read -r schema key <<< "$setting"
            value=$(gsettings get "$schema" "$key" 2>/dev/null) || continue
            if [ "$value" != "${before[$setting]}" ]; then
                gsettings set "$schema" "$key" "${before[$setting]}" \
                    || echo "Could not keep the user's $schema $key" >&2
            fi
        done
    else
        echo "No look loader script specified, no UI changes"
    fi

    write_look_record || echo "Could not record the look applied in $LOOK_STATE_FILE" >&2
}

# Called by the login once the resources are loaded: bring the desktop
# settings to the active look if it is not the look applied last, so they
# follow the look when looks are installed or removed, or another is chosen.
# The first login of an account applies the look as a whole. An account
# that logged in before this record existed has the flags directory but no
# record: what it has now is taken as applied, so nothing the user set is
# overwritten at this login.
# Usage: apply_look_at_login <flag directory>
apply_look_at_login() {
    local flag_dir=$1
    # Without a look there is nothing to apply or record
    [ -n "$ACTIVE_LOOK_PATH" ] || return 0
    read_look_record
    if [ "$HAS_LOOK_RECORD" == "true" ]; then
        if [ "$APPLIED_LOOK_PATH" == "$ACTIVE_LOOK_PATH" ]; then
            return 0
        fi
        apply_look keep-user
    elif [ -e "$flag_dir" ]; then
        write_look_record || echo "Could not record the look in use in $LOOK_STATE_FILE" >&2
        return 0
    else
        apply_look
    fi
    if [ "$LOOK_LOADER_RAN" == "true" ]; then
        mkdir -p "$flag_dir"
    fi
}

# Write regolith.look.path into the override file, the user's Xresources,
# creating it and its directory in a home without any Regolith configuration.
# Fails, leaving the file as it is, if it is there but is not a regular file
# that can be read and written. The file may be a link to the user's own
# file: edit that file and keep the link.
record_look() { # record_look <override file>
    local file=$1
    if [ -e "$file" ] || [ -L "$file" ]; then
        [ -f "$file" ] && [ -r "$file" ] && [ -w "$file" ] || return 1

        # Unset any existing values
        # remove existing declaration comments
        sed -i --follow-symlinks '/^!regolith\.look\.path/d' "$file" 2>/dev/null || return 1

        # disable existing declarations
        sed -i --follow-symlinks 's/^\([[:space:]]*regolith\.look\.path[[:space:]]*:\)/!\1/' "$file" 2>/dev/null || return 1

        # The new declaration goes on a line of its own
        if [ -n "$(tail -c 1 "$file")" ]; then
            echo 2>/dev/null >> "$file" || return 1
        fi
    else
        mkdir -p "${file%/*}" 2>/dev/null || return 1
    fi

    # add new declaration
    printf 'regolith.look.path: %s\n' "$LOOK_PATH" 2>/dev/null >> "$file" || return 1
}

# resolve_look_name <name>: print the directory of the installed look <name>,
# the first in the order of LOOK_ROOTS, as 'regolith-look set' finds it.
# Fails for an empty name, a name with a "/", "." or "..", or a look that no
# directory has.
resolve_look_name() {
    local name=$1 root
    case $name in
        "" | */* | . | ..) return 1 ;;
    esac
    for root in "${LOOK_ROOTS[@]}"; do
        if [ -d "$root/$name" ]; then
            echo "$root/$name"
            return 0
        fi
    done
    return 1
}

# Print the looks directories for a message: the shipped looks, the user's,
# then the administrators'
look_dirs_text() {
    local text="$DEFAULT_LOOK_ROOT or $USER_LOOK_ROOT" dir
    for dir in "${SYSTEM_CONFIG_DIRS[@]}"; do
        text+=" or $dir/looks"
    done
    echo "$text"
}

# An awk function for the override file: sets(line, key) is true for a line
# that sets <key> (blanks, the key, blanks and a colon), not for a "!" comment
XRES_SETS_AWK='
function sets(line, key,    rest) {
    sub(/^[ \t]+/, "", line)
    if (substr(line, 1, length(key)) != key) return 0
    rest = substr(line, length(key) + 1)
    sub(/^[ \t]+/, "", rest)
    return substr(rest, 1, 1) == ":"
}'

# override_file_value <key>: print the value the override file gives <key>,
# the last one if it sets it more than once. Fails if it doesn't set it.
override_file_value() {
    local file=$USER_XRESOURCE_OVERRIDE_FILE
    [ -f "$file" ] && [ -r "$file" ] || return 1
    awk -v key="$1" "$XRES_SETS_AWK"'
        sets($0, key) {
            value = $0
            sub(/^[^:]*:[ \t]*/, "", value)
            sub(/[ \t\r]+$/, "", value)
            found = 1
        }
        END { if (!found) exit 1; print value }' "$file"
}

# rewrite_override_file <awk program> <awk options>...: replace the contents of
# the override file with what the awk program (which gets the sets function)
# prints for them, keeping the file itself (mode, owner, links), and create
# the file and its directory if they aren't there. Fails, leaving the file as
# it is, if it is there but is not a regular file that can be read and
# written, or if the new contents can't be made.
rewrite_override_file() {
    local file=$USER_XRESOURCE_OVERRIDE_FILE program=$1 input tmp status=0
    shift
    input=/dev/null
    if [ -e "$file" ] || [ -L "$file" ]; then
        [ -f "$file" ] && [ -r "$file" ] && [ -w "$file" ] || return 1
        input=$file
    fi
    tmp=$(mktemp 2>/dev/null) || return 1
    if awk "$@" "$XRES_SETS_AWK$program" "$input" > "$tmp" 2>/dev/null \
       && mkdir -p "${file%/*}" 2>/dev/null; then
        cat "$tmp" 2>/dev/null > "$file" || status=1
    else
        status=1
    fi
    rm -f "$tmp"
    return "$status"
}

# record_style_pair <light> <dark>: set the look pair in the override file and
# record LOOK_PATH as the look in use, as record_look does, in one write. An
# earlier pair goes.
record_style_pair() {
    rewrite_override_file '
        /^!regolith\.look\.path/ { next }
        sets($0, light_key) || sets($0, dark_key) { next }
        /^[ \t]*regolith\.look\.path[ \t]*:/ { print "!" $0; next }
        { print }
        END {
            print "regolith.look.path: " look
            print light_key ": " light
            print dark_key ": " dark
        }' -v light_key="$STYLE_PAIR_LIGHT_KEY" -v dark_key="$STYLE_PAIR_DARK_KEY" \
           -v light="$1" -v dark="$2" -v look="$LOOK_PATH"
}

# forget_style_pair: remove the look pair from the override file. Leaves a file
# without a pair as it is; fails if one with a pair can't be rewritten.
forget_style_pair() {
    override_file_value "$STYLE_PAIR_LIGHT_KEY" >/dev/null \
        || override_file_value "$STYLE_PAIR_DARK_KEY" >/dev/null \
        || return 0
    rewrite_override_file '
        sets($0, light_key) || sets($0, dark_key) { next }
        { print }' -v light_key="$STYLE_PAIR_LIGHT_KEY" -v dark_key="$STYLE_PAIR_DARK_KEY"
}

# Whether the desktop's style, in the settings this process reads (Regolith's
# own in a session), is dark: prefer-dark is; default and prefer-light aren't
style_is_dark() {
    [ "$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null)" == "'prefer-dark'" ]
}

# Set by follow_style_pair: whether a light/dark look pair follows the style,
# and the look of the pair for the current style
STYLE_PAIR_ACTIVE=false
STYLE_PAIR_LOOK_PATH=""

# follow_style_pair [--quiet]: with a light/dark look pair in the override file
# whose looks are installed, set STYLE_PAIR_ACTIVE to "true" and
# STYLE_PAIR_LOOK_PATH to the look for the current style. Fails if there is no
# usable pair. A pair that names a look that isn't installed, or only one look,
# counts as none, and is named on stderr unless --quiet.
# shellcheck disable=SC2120 # the follower passes --quiet
follow_style_pair() {
    local quiet=${1-} light dark light_path dark_path problem=""
    STYLE_PAIR_ACTIVE=false
    STYLE_PAIR_LOOK_PATH=""
    light=$(override_file_value "$STYLE_PAIR_LIGHT_KEY") || light=""
    dark=$(override_file_value "$STYLE_PAIR_DARK_KEY") || dark=""
    [ -n "$light$dark" ] || return 1

    if [ -z "$light" ]; then
        problem="$STYLE_PAIR_LIGHT_KEY is not set"
    elif [ -z "$dark" ]; then
        problem="$STYLE_PAIR_DARK_KEY is not set"
    else
        light_path=$(resolve_look_name "$light") || problem=$light
        if ! dark_path=$(resolve_look_name "$dark") && [ "$dark" != "$light" ]; then
            problem="${problem:+$problem or }$dark"
        fi
        if [ -n "$problem" ]; then
            problem="no look $problem in $(look_dirs_text)"
        fi
    fi
    if [ -n "$problem" ]; then
        if [ "$quiet" != "--quiet" ]; then
            echo "Ignoring the light/dark look pair in $USER_XRESOURCE_OVERRIDE_FILE: $problem" >&2
        fi
        return 1
    fi

    STYLE_PAIR_ACTIVE=true
    if style_is_dark; then
        STYLE_PAIR_LOOK_PATH=$dark_path
    else
        STYLE_PAIR_LOOK_PATH=$light_path
    fi
}

# Give Regolith's settings database a color-scheme of its own, the value it
# reads through now, if it has none: from then on a style changed in plain
# GNOME stays out of the Regolith sessions, as their other settings do.
pin_style_setting() {
    local profile value key=/org/gnome/desktop/interface/color-scheme
    [ -n "${REGOLITH_SETTINGS_DB-}" ] && command -v dconf >/dev/null 2>&1 || return 0
    profile=$(mktemp 2>/dev/null) || return 0
    echo "user-db:$REGOLITH_SETTINGS_DB" > "$profile"
    if [ -z "$(DCONF_PROFILE="$profile" dconf read "$key" 2>/dev/null)" ] \
       && value=$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null); then
        DCONF_PROFILE="$profile" dconf write "$key" "$value" 2>/dev/null || :
    fi
    rm -f "$profile"
}

# Called by the logins and 'regolith-look refresh' before the resources are
# loaded: with a light/dark look pair (regolith-look style-pair), record the
# look of the pair for the current style as the look in use, so the resources
# and the look application take that one, and keep the look's color-scheme
# from replacing the user's.
apply_style_pair() {
    follow_style_pair || return 0
    pin_style_setting
    if [ "$(override_file_value regolith.look.path || :)" != "$STYLE_PAIR_LOOK_PATH" ]; then
        LOOK_PATH=$STYLE_PAIR_LOOK_PATH
        if ! record_look "$USER_XRESOURCE_OVERRIDE_FILE"; then
            xres_name_once "$USER_XRESOURCE_OVERRIDE_FILE" \
                "Could not record the look in $USER_XRESOURCE_OVERRIDE_FILE, leaving it as it is"
        fi
    fi
}

# Look changes run one at a time: 'regolith-look set', 'style-pair' and
# 'refresh' and the switches of the style follower hold the look lock, a file
# in the user's runtime directory. flock holds it, not the command it runs,
# so nothing that command starts keeps it, and it is released when flock
# ends. A 'regolith-look' command waits at most LOOK_LOCK_TIMEOUT seconds for
# it: long enough for a switch of the follower, which holds the lock through
# a window manager restart, to finish even on a loaded machine, and bounded
# for a holder that is stuck. The follower waits LOOK_SWITCH_LOCK_TIMEOUT
# seconds, and looks again if the lock stayed taken.
LOOK_LOCK_TIMEOUT=30
# shellcheck disable=SC2034 # the style follower uses it
LOOK_SWITCH_LOCK_TIMEOUT=3
LOOK_LOCK_BUSY=75 # status when the lock stayed taken; the command didn't run

look_lock_file() {
    echo "${XDG_RUNTIME_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}}/regolith-look.lock"
}

# set_look_lock_prefix [<seconds>]: set LOOK_LOCK_PREFIX to the words that run
# a command holding the look lock, waiting for it at most <seconds>
# (LOOK_LOCK_TIMEOUT); empty when there can be no lock (no flock, no lock
# file), so that the command then runs without it
# shellcheck disable=SC2120 # the follower passes <seconds>
set_look_lock_prefix() {
    local lock wait=${1:-$LOOK_LOCK_TIMEOUT}
    lock=$(look_lock_file)
    LOOK_LOCK_PREFIX=()
    if command -v flock >/dev/null 2>&1 && mkdir -p "${lock%/*}" 2>/dev/null \
       && { : >> "$lock"; } 2>/dev/null; then
        LOOK_LOCK_PREFIX=(flock -o -E "$LOOK_LOCK_BUSY" -w "$wait" "$lock")
    fi
}

# with_look_lock <command...>: run the command holding the look lock
with_look_lock() {
    set_look_lock_prefix
    "${LOOK_LOCK_PREFIX[@]}" "$@"
}

# The follower of the style runs next to the window manager, started by the
# session script just before it and stopped when it returns (or the script
# ends), so it lives as long as the window manager. It also ends by itself
# when the session script is gone.
STYLE_FOLLOWER_PID=""

start_style_follower() {
    [ -x "$REGOLITH_LOOK" ] || return 0
    "$REGOLITH_LOOK" --follow-style "$$" &
    STYLE_FOLLOWER_PID=$!
    trap stop_style_follower EXIT
}

stop_style_follower() {
    [ -n "$STYLE_FOLLOWER_PID" ] || return 0
    kill "$STYLE_FOLLOWER_PID" 2>/dev/null || :
    wait "$STYLE_FOLLOWER_PID" 2>/dev/null || :
    STYLE_FOLLOWER_PID=""
}
