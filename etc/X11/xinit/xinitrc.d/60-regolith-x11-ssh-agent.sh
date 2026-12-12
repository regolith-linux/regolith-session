#!/bin/sh
# Sourced by the Xsession of Fedora and other distributions that use
# /etc/X11/xinit/xinitrc-common, just before it picks the session's SSH agent.
#
# That Xsession wraps every X session but GNOME's own in a new ssh-agent
# unless SSH_AUTH_SOCK is already set. Fedora 45's xinitrc-common uses gcr's
# agent instead if its socket is already listening, but in the Regolith X11
# session nothing has started gcr-ssh-agent.socket yet at that point:
# gnome-session starts it later. So the session got a plain OpenSSH agent,
# while GNOME, the Regolith Wayland session and Ubuntu use gcr's.
#
# In the Regolith X11 session only, start gcr's socket now and use it.
if [ "${XDG_SESSION_DESKTOP-}" = "regolith-x11" ] && [ -z "${SSH_AUTH_SOCK-}" ] &&
    [ -n "${XDG_RUNTIME_DIR-}" ]; then
    if systemctl --user start gcr-ssh-agent.socket >/dev/null 2>&1 &&
        [ -S "$XDG_RUNTIME_DIR/gcr/ssh" ]; then
        SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/gcr/ssh"
        export SSH_AUTH_SOCK
    fi
fi
