#!/usr/bin/env python3
"""Set the mouse cursor shown over an X window.

Usage: cursor.py <window id> hand|default

Called by helpers.lua (conky_mouse) when the pointer enters / leaves the
clickable PROCESSES area, since conky's Lua API cannot change the cursor.
The cursor stays defined on the window after this process exits.
"""
import ctypes
import ctypes.util
import sys

XC_HAND2 = 60

wid = int(sys.argv[1], 0)
shape = sys.argv[2] if len(sys.argv) > 2 else 'default'

x = ctypes.cdll.LoadLibrary(ctypes.util.find_library('X11'))
x.XOpenDisplay.restype = ctypes.c_void_p
x.XOpenDisplay.argtypes = [ctypes.c_char_p]
x.XCreateFontCursor.restype = ctypes.c_ulong
x.XCreateFontCursor.argtypes = [ctypes.c_void_p, ctypes.c_uint]
x.XDefineCursor.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong]
x.XUndefineCursor.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
x.XFreeCursor.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
x.XFlush.argtypes = [ctypes.c_void_p]
x.XCloseDisplay.argtypes = [ctypes.c_void_p]

d = x.XOpenDisplay(None)
if not d:
    sys.exit(1)
if shape == 'hand':
    c = x.XCreateFontCursor(d, XC_HAND2)
    x.XDefineCursor(d, wid, c)
    x.XFreeCursor(d, c)   # the window keeps its own reference
else:
    x.XUndefineCursor(d, wid)   # back to the parent's (desktop) cursor
x.XFlush(d)
x.XCloseDisplay(d)
