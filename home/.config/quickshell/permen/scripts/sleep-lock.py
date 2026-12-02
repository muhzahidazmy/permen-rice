#!/usr/bin/env python3
"""Lock the Permen session before suspend/hibernate and on `loginctl lock-session`.

Holds a logind "delay" inhibitor so the machine waits (max ~5 s, logind's
InhibitDelayMaxSec) until the lock screen is up, then lets the sleep continue.
"""
import os
import subprocess
import time

import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

LOCK = os.path.expanduser("~/.config/quickshell/permen/scripts/lock.sh")
bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
fd_list_holder = {"fd": None}


def take_inhibitor():
    if fd_list_holder["fd"] is not None:
        return
    res, fds = bus.call_with_unix_fd_list_sync(
        "org.freedesktop.login1", "/org/freedesktop/login1",
        "org.freedesktop.login1.Manager", "Inhibit",
        GLib.Variant("(ssss)", ("sleep", "Permen", "Lock screen before sleep", "delay")),
        GLib.VariantType("(h)"), Gio.DBusCallFlags.NONE, -1, None, None)
    fd_list_holder["fd"] = fds.get(res.unpack()[0])


def release_inhibitor():
    fd = fd_list_holder["fd"]
    if fd is not None:
        os.close(fd)
        fd_list_holder["fd"] = None


def lock_and_wait():
    subprocess.Popen([LOCK], start_new_session=True)
    # Give the lock surface time to map before the machine sleeps.
    for _ in range(20):
        if subprocess.run(["pgrep", "-f", "qs -c permen-lock"], capture_output=True).returncode == 0:
            break
        time.sleep(0.1)
    time.sleep(0.8)


def on_prepare(conn, sender, path, iface, signal, params, *_):
    going_to_sleep = params.unpack()[0]
    if going_to_sleep:
        lock_and_wait()
        release_inhibitor()
    else:
        take_inhibitor()


def session_is_mine(path):
    try:
        user = bus.call_sync("org.freedesktop.login1", path, "org.freedesktop.DBus.Properties", "Get",
                             GLib.Variant("(ss)", ("org.freedesktop.login1.Session", "User")),
                             GLib.VariantType("(v)"), Gio.DBusCallFlags.NONE, -1, None).unpack()[0]
        return user[0] == os.getuid()
    except GLib.Error:
        return False


def on_lock(conn, sender, path, iface, signal, params, *_):
    if session_is_mine(path):
        subprocess.Popen([LOCK], start_new_session=True)


bus.signal_subscribe("org.freedesktop.login1", "org.freedesktop.login1.Manager",
                     "PrepareForSleep", "/org/freedesktop/login1", None,
                     Gio.DBusSignalFlags.NONE, on_prepare)
# Lock signal for any session of this user (loginctl lock-session).
bus.signal_subscribe("org.freedesktop.login1", "org.freedesktop.login1.Session",
                     "Lock", None, None, Gio.DBusSignalFlags.NONE, on_lock)

take_inhibitor()
GLib.MainLoop().run()
