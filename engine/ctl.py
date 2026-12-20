#!/usr/bin/env python3
"""Minimal client for the engine socket.

    ctl.py '{"cmd":"etat"}'          send one request, print the answer
    ctl.py --ecoute 10               subscribe and print events for 10 s

Socket: $SILLAGE_SOCKET, else $XDG_RUNTIME_DIR/sillage/apple.sock
"""

import json
import os
import socket
import sys
import time

prise = os.environ.get("SILLAGE_SOCKET")
if not prise:
    run = os.environ.get("XDG_RUNTIME_DIR")
    if not run:
        sys.exit("ctl.py: set XDG_RUNTIME_DIR or SILLAGE_SOCKET")
    prise = os.path.join(run, "sillage", "apple.sock")
s = socket.socket(socket.AF_UNIX)
s.settimeout(30)
s.connect(prise)
f = s.makefile("rwb", buffering=0)


def lire_jusqua(identifiant, fin):
    while time.time() < fin:
        s.settimeout(max(0.1, fin - time.time()))
        try:
            ligne = f.readline()
        except (socket.timeout, TimeoutError):
            return None
        if not ligne:
            return None
        d = json.loads(ligne)
        if identifiant is None or d.get("id") == identifiant:
            return d
        print(json.dumps(d, ensure_ascii=False))


a = sys.argv[1:]
n = 0
while a:
    x = a.pop(0)
    if x == "--attend":
        time.sleep(float(a.pop(0)))
    elif x == "--ecoute":
        f.write(b'{"cmd":"abonner","id":0}\n')
        fin = time.time() + float(a.pop(0))
        while time.time() < fin:
            s.settimeout(max(0.1, fin - time.time()))
            try:
                ligne = f.readline()
            except (socket.timeout, TimeoutError):
                break
            if not ligne:
                break
            print(ligne.decode().strip())
    else:
        n += 1
        m = json.loads(x)
        m["id"] = n
        f.write(json.dumps(m).encode() + b"\n")
        d = lire_jusqua(n, time.time() + 40)
        print(json.dumps(d, ensure_ascii=False))
