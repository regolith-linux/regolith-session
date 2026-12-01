#!/bin/bash
# This script contains common functions for Regolith session management

# File Locations - Optional User Overrides
USER_XRESOURCE_OVERRIDE_FILE="$HOME/.config/regolith3/Xresources"
USER_XRESOURCE_SEARCH_PATH="$HOME/.config/regolith3/Xresources.d"

# File Locations - System Defaults
DEFAULT_XRESOURCE_LOOK_PATH="/usr/share/regolith-look/default"

DEFAULT_SYS_I3_CONFIG_FILE="/etc/regolith/i3/config"
DEFAULT_USER_I3_CONFIG_FILE="$HOME/.config/regolith3/i3/config"

DEFAULT_SYS_SWAY_CONFIG_FILE="/etc/regolith/sway/config"
DEFAULT_USER_SWAY_CONFIG_FILE="$HOME/.config/regolith3/sway/config"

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

# Regolith Look directories
DEFAULT_LOOK_ROOT="/usr/share/regolith-look"
USER_LOOK_ROOT="$HOME/.config/regolith3/looks"

# File location - user scripts
USER_POST_LOGOUT_SCRIPT_FILE="$HOME/.config/regolith3/logout"

# File location - text scaling factor set from the user's Xft.dpi
XFT_DPI_STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/regolith/xft-dpi-text-scaling-factor"

DEFAULT_SESSION_TYPE="i3"

# Preprocessor for Xresources files; keeps non-ASCII values as they are
XRES_CPP="/usr/lib/regolith/regolith-xres-cpp"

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

# Whether a login has to run as a standalone session (see
# regolith-session-standalone): when asked to with --standalone, or when
# another graphical session of the user is running. That session holds the
# user's service manager (graphical-session.target is active there) or,
# without one, runs gnome-session on the user's bus. gnome-session would
# refuse to start a second session, after pointing the running session's
# environment at the new display.
standalone_session_wanted() { # standalone_session_wanted <launcher arguments>
    local arg bus
    for arg in "$@"; do
        [ "$arg" != --standalone ] || return 0
    done
    if timeout 5 systemctl --user --quiet is-active graphical-session.target 2>/dev/null; then
        return 0
    fi
    bus=${DBUS_SESSION_BUS_ADDRESS-}
    if [ -z "$bus" ] && [ -S "${XDG_RUNTIME_DIR-}/bus" ]; then
        bus=unix:path=$XDG_RUNTIME_DIR/bus
    fi
    [ -n "$bus" ] || return 1
    dbus-send --bus="$bus" --print-reply=literal --reply-timeout=2000 \
        --dest=org.freedesktop.DBus /org/freedesktop/DBus \
        org.freedesktop.DBus.NameHasOwner string:org.gnome.SessionManager 2>/dev/null \
        | grep -qw true
}

# Drop the IPC socket variables of an earlier session. The sway session puts
# SWAYSOCK and I3SOCK into the systemd user environment, and the user manager
# outlives a logout while the user has another session (ssh, lingering, a
# quick new login), so the next session's services and window manager inherit
# them. i3 takes I3SOCK as the path for its own IPC socket, so it would listen
# on the dead sway socket's path, and a stale SWAYSOCK makes tools believe
# they run under sway. The window managers set the variables they need.
# A standalone session (see regolith-session-standalone) leaves the user
# manager alone: its environment belongs to the session that runs there.
clear_wm_sockets() {
    unset I3SOCK SWAYSOCK
    if [ "${REGOLITH_SESSION_MODE-}" != standalone ]; then
        systemctl --user unset-environment I3SOCK SWAYSOCK 2>/dev/null || :
    fi
}

# Determine where the default i3 and sway config files are
# Sets I3_CONFIG_FILE and SWAY_CONFIG_FILE
resolve_default_config_file() {
    if [ -e "$DEFAULT_USER_I3_CONFIG_FILE" ]; then
        I3_CONFIG_FILE="$DEFAULT_USER_I3_CONFIG_FILE"
    else
        I3_CONFIG_FILE="$DEFAULT_SYS_I3_CONFIG_FILE"
    fi
    
    # To be changed with sway config locations
    if [ -f "$DEFAULT_USER_SWAY_CONFIG_FILE" ]; then
        SWAY_CONFIG_FILE="$DEFAULT_USER_SWAY_CONFIG_FILE"
    else
        SWAY_CONFIG_FILE="$DEFAULT_SYS_SWAY_CONFIG_FILE"
    fi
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

merge_xres_file() { # merge_xres_file <file> <xrdb options>...
    merge_res_file xrdb "$@"
}

merge_trawlres_file() { # merge_trawlres_file <file> <trawldb options>...
    merge_res_file trawldb "$@"
}

# Load default Xresources: ~/.Xdefaults, then ~/.Xresources, which wins.
# #include <file> in them means a file in the home directory, as in the X
# logins of openSUSE and others.
load_standard_xres() {
    merge_xres_file "$BASELINE_XDEFAULTS_FILE" -cpp "$XRES_CPP" -I"$HOME"
    merge_xres_file "$BASELINE_XRESOURCE_FILE" -cpp "$XRES_CPP" -I"$HOME"
}

# Load default Xresources into trawl, as load_standard_xres does into X
load_standard_trawlres() {
    merge_trawlres_file "$BASELINE_XDEFAULTS_FILE" --cpp "$XRES_CPP" -I "$HOME"
    merge_trawlres_file "$BASELINE_XRESOURCE_FILE" --cpp "$XRES_CPP" -I "$HOME"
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

# The same user can run two sessions at once, so use a file of this call's
# own rather than one fixed name in the runtime directory.
trawl_sway_cleanup() {
    local tmp
    tmp=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/trawl_sway_cleanup.XXXXXX")
    if ! { trawldb --query wm.workspace.|sed "s/\"/'/g" > "$tmp" \
           && trawldb --nocpp --merge "$tmp"; }; then
        rm -f "$tmp"
        return 1
    fi
    rm -f "$tmp"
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

# 1. Load the Regolith Xresource override file if exists
# 2. Load Regolith Look Xresource as defined in override or use default
# 3. Re-merge Regolith Xresource override file if exists
load_regolith_xres() {
    # Checked once, so that an unreadable override file is named once
    local override="$USER_XRESOURCE_OVERRIDE_FILE"
    xres_file_readable "$override" || override=""

    if [ -n "$override" ]; then
        xrdb -cpp "$XRES_CPP" -I"$USER_XRESOURCE_SEARCH_PATH" -merge "$override" \
            || echo "Could not merge X resources from $override" >&2
    fi

    resolve_default_look_path

    # xrescat fails while the X server holds no resources at all, as at a
    # login without a display manager and without any resource file
    LOOK_STYLE_ROOT_PATH=$(xrescat regolith.look.path "$DEFAULT_XRESOURCE_LOOK_PATH" 2>/dev/null) \
        || LOOK_STYLE_ROOT_PATH="$DEFAULT_XRESOURCE_LOOK_PATH"

    if [ -d "$LOOK_STYLE_ROOT_PATH" ]; then
        LOOK_STYLE_ROOT_FILE="$LOOK_STYLE_ROOT_PATH/root"
    else 
        LOOK_STYLE_ROOT_FILE="$DEFAULT_XRESOURCE_LOOK_PATH/root"
    fi

    if [ -e "$LOOK_STYLE_ROOT_FILE" ]; then
        xrdb -cpp "$XRES_CPP" -I"$USER_XRESOURCE_SEARCH_PATH" -merge "$LOOK_STYLE_ROOT_FILE"
    fi #TODO: emit some dialog notifying user of invalid configuration on else

    if [ -n "$override" ]; then
        xrdb -cpp "$XRES_CPP" -I"$USER_XRESOURCE_SEARCH_PATH" -merge "$override" \
            || echo "Could not merge X resources from $override" >&2
    fi
}

# In the X11 session gsd-xsettings owns Xft.dpi: it publishes 96 dpi times
# org.gnome.desktop.interface text-scaling-factor, times the UI scale of GNOME
# Flashback, over XSETTINGS, where GTK reads it, and writes the same value into
# the X resources over the user's own. To keep an Xft.dpi set in ~/.Xdefaults,
# ~/.Xresources or the Regolith Xresources working, set the text scaling factor
# that makes gsd-xsettings publish that value. The system resources don't
# count: they are the machine's defaults, not a choice of the user's. The
# factor is recorded so that removing Xft.dpi later resets it, unless it was
# changed elsewhere in the meantime.
apply_user_xft_dpi() {
    command -v gsettings >/dev/null 2>&1 || return 0
    local file value dpi="" current scale=1 factor home_include
    # Later files win, as in the login path. The login has already named the
    # files it could not read.
    for file in "$BASELINE_XDEFAULTS_FILE" "$BASELINE_XRESOURCE_FILE" "$USER_XRESOURCE_OVERRIDE_FILE"; do
        [ -f "$file" ] && [ -r "$file" ] || continue
        # The login looks up #include <file> of these two in the home directory
        home_include=()
        [ "$file" = "$USER_XRESOURCE_OVERRIDE_FILE" ] || home_include=(-I"$HOME")
        value=$(xrdb -n "${home_include[@]}" -I"$USER_XRESOURCE_SEARCH_PATH" -load "$file" 2>/dev/null \
                | sed -n 's/^Xft\.dpi:[[:space:]]*//p' | tail -n 1) || true
        [ -z "$value" ] || dpi=$value
    done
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
    case $dpi in
        *[!0-9.]* | .* | *.*.*)
            echo "Ignoring Xft.dpi: $dpi is not a number" >&2
            return 0 ;;
    esac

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

# Loads the Xresource files into trawl. 
# NOTE: Will load sway specific reource files
load_regolith_trawlres() {
    # An override file that cannot be read is named once and passed over
    local override="$USER_XRESOURCE_OVERRIDE_FILE"
    xres_file_readable "$override" || override=""

    if [ -n "$override" ]; then
        trawldb --cpp "$XRES_CPP" -I "$USER_XRESOURCE_SEARCH_PATH" --merge "$override" \
            || echo "Could not merge X resources from $override" >&2
    fi

    resolve_default_look_path

    # As with xrescat, a store with nothing in it must not stop the login
    LOOK_STYLE_ROOT_PATH=$(trawlcat regolith.look.path "$DEFAULT_XRESOURCE_LOOK_PATH" 2>/dev/null) \
        || LOOK_STYLE_ROOT_PATH="$DEFAULT_XRESOURCE_LOOK_PATH"
    [ -n "$LOOK_STYLE_ROOT_PATH" ] || LOOK_STYLE_ROOT_PATH="$DEFAULT_XRESOURCE_LOOK_PATH"

    if [ -d "$LOOK_STYLE_ROOT_PATH" ]; then
        LOOK_STYLE_ROOT_FILE="$LOOK_STYLE_ROOT_PATH/root"
    else 
        LOOK_STYLE_ROOT_FILE="$DEFAULT_XRESOURCE_LOOK_PATH/root"
    fi

    if [ -f "$LOOK_STYLE_ROOT_FILE" ]; then
        trawldb --cpp "$XRES_CPP" -I "$USER_XRESOURCE_SEARCH_PATH" --merge "$LOOK_STYLE_ROOT_FILE" 
    fi #TODO: emit some dialog notifying user of invalid configuration on else
    
    if [ -n "$override" ]; then
        trawldb --cpp "$XRES_CPP" -I "$USER_XRESOURCE_SEARCH_PATH" --merge "$override" \
            || echo "Could not merge X resources from $override" >&2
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

# Print the resources that point the logout, reboot and power-off keys of a
# standalone session at regolith-session-quit: gnome-session-quit can't end
# a session that gnome-session doesn't run. Values set to anything else than
# gnome-session-quit are kept.
standalone_session_resources() { # standalone_session_resources <getter>
    local key action value
    [ "${REGOLITH_SESSION_MODE-}" = standalone ] || return 0
    for key in logout:logout reboot:reboot shutdown:power-off; do
        action=${key#*:}
        key=wm.program.${key%%:*}
        value=$("$1" "$key" "" 2>/dev/null) || value=""
        case "$value" in
            "" | gnome-session-quit* | /usr/bin/gnome-session-quit*)
                echo "$key: /usr/lib/regolith/regolith-session-quit $action" ;;
        esac
    done
}

# Load the X resources as the login does: ~/.Xdefaults and ~/.Xresources
# first, then the Regolith Xresources and the look, which win over them
load_i3_resources() {
    load_standard_xres # ~/.Xdefaults and ~/.Xresources
    load_regolith_xres # ~/.config/regolith3/Xresources and the look
    xres_i3_cleanup    # Single-quote workspace names for i3
    apply_user_xft_dpi # Xft.dpi from the files above, through gsd-xsettings
    if [ "${REGOLITH_SESSION_MODE-}" = standalone ]; then
        standalone_session_resources xrescat | xrdb -nocpp -merge
    fi
}

# Load the trawl resources as the login does: ~/.Xdefaults and ~/.Xresources
# first, then the Regolith Xresources and the look, which win over them
load_sway_resources() {
    local tmp
    load_standard_trawlres
    load_regolith_trawlres
    # workaround to prevent always loading the default look
    load_regolith_trawlres
    trawl_sway_cleanup
    if [ "${REGOLITH_SESSION_MODE-}" = standalone ]; then
        tmp=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/trawl_standalone.XXXXXX")
        standalone_session_resources trawlcat > "$tmp"
        if [ -s "$tmp" ]; then
            trawldb --nocpp --merge "$tmp" || { rm -f "$tmp"; return 1; }
        fi
        rm -f "$tmp"
    fi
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
