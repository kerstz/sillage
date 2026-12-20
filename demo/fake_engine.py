#!/usr/bin/env python3
"""A stand-in for the engine: same socket, same protocol, invented data, no network, no sound.

FAKE_SIGNED_OUT=1 starts signed out. FAKE_DELAY=seconds delays "ready".
FAKE_LYRICS=0 sends no words.
FAKE_COVERS names the folder written by covers.py."""

import json
import os
import selectors
import socket
import time

RUN = os.path.join(os.environ["XDG_RUNTIME_DIR"], "sillage")
os.makedirs(RUN, mode=0o700, exist_ok=True)
SOCKET = os.path.join(RUN, "apple.sock")
P = "file://" + os.environ.get("FAKE_COVERS", "") + "/p%d.svg"
SIGNED_IN = os.environ.get("FAKE_SIGNED_OUT") != "1"


def song(i, nom, art, album, d=241, n=0):
    return {"id": str(1000 + i), "type": "songs", "nom": nom, "artiste": art, "album": album, "duree": d, "art": P % (i % 12), "annee": "2024", "n": n, "cid": str(1000 + i)}


def album(i, nom, art):
    return {"id": str(2000 + i), "type": "albums", "nom": nom, "artiste": art, "art": P % (i % 12), "annee": "2023"}


def playlist(i, nom):
    return {"id": "pl.%04d" % i, "type": "playlists", "nom": nom, "artiste": "Apple Music", "art": P % ((i + 5) % 12)}


ALBUMS = [
    album(0, "Night Ferry", "Harbour Lights"),
    album(1, "Slow Weather", "Mira Solane"),
    album(2, "Copper Rooms", "The Long Field"),
    album(3, "Paper Moons", "Ilse Varga"),
    album(4, "Seven Streets", "Odd Hours"),
    album(5, "Tin Roofs", "Calder"),
    album(6, "Ordinary Light", "Wren Avenue"),
]
PLAYLISTS = [playlist(0, "Late drive"), playlist(1, "New this week"), playlist(2, "Quiet mornings"), playlist(3, "Favourites mix"), playlist(4, "Back to these")]
TRACKS = [
    song(i, n, "Harbour Lights", "Night Ferry", 180 + 17 * i, i + 1)
    for i, n in enumerate(["Cold Harbour", "Signals", "Last Train North", "The Keeper", "Salt", "Window Seat", "Low Tide", "Night Ferry", "Landfall"])
]
LYRICS = [
    "The platform empties out by ten",
    "A paper cup rolls down the line",
    "You said the north was further then",
    "I said the north was only time",
    "So hold the door, I'm coming through",
    "With all the winter on my sleeve",
    "The last train north is leaving soon",
    "And I have no words left to leave",
]

state = {
    "etat": "none",
    "pos": 0.0,
    "duree": 0,
    "id": None,
    "cid": None,
    "titre": None,
    "artiste": None,
    "album": None,
    "art": None,
    "index": -1,
    "taille": 0,
    "volume": 0.62,
    "aleatoire": 0,
    "repetition": 0,
    "connecte": SIGNED_IN,
    "kbps": 256,
    "apercu": not SIGNED_IN,
}
queue = []
started = time.time()
ready = False
clients = {}


def snap():
    return dict(state, expire=False, cdm=True, en_ligne=True)


def load(i):
    t = queue[i]
    state.update(
        {
            "id": t["id"],
            "cid": t["cid"],
            "titre": t["nom"],
            "artiste": t["artiste"],
            "album": t["album"],
            "art": t["art"].replace("300", "600"),
            "duree": t["duree"] if SIGNED_IN else 90,
            "index": i,
            "taille": len(queue),
            "pos": 0.0,
        }
    )


def answer(c, cmd, a):
    global queue
    if cmd in ("ping", "abonner"):
        if cmd == "abonner":
            clients[c]["abonne"] = True
        return {"pret": ready, "connexion": False}
    if cmd == "presence":
        return None
    if not ready:
        raise RuntimeError("pas_pret")
    if cmd == "etat":
        return snap()
    if cmd == "accueil":
        r = [{"cle": "top_albums", "titre": "Top albums", "items": ALBUMS}, {"cle": "top_playlists", "titre": "Top playlists", "items": PLAYLISTS}]
        if SIGNED_IN:
            r = [{"cle": "recent", "items": ALBUMS[:5]}, {"cle": "reco", "titre": "Made for you", "items": PLAYLISTS}, *r]
        return {"connecte": SIGNED_IN, "rangs": r}
    if cmd == "rechercher":
        q = a.get("q", "").lower()
        return {
            "songs": [t for t in TRACKS if q in (t["nom"] + t["artiste"]).lower()] or TRACKS[:3],
            "albums": ALBUMS[:4],
            "playlists": PLAYLISTS[:2],
            "artists": [{"id": "300", "type": "artists", "nom": "Harbour Lights", "art": P % 3}],
        }
    if cmd == "contenu":
        h = next((x for x in ALBUMS + PLAYLISTS if x["id"] == a.get("id")), ALBUMS[0])
        return {"entete": h, "items": TRACKS, "albums": []}
    if cmd == "listes":
        if not SIGNED_IN:
            raise RuntimeError("non_connecte")
        return {"items": PLAYLISTS, "suite": False}
    if cmd == "bibliotheque":
        if not SIGNED_IN:
            raise RuntimeError("non_connecte")
        return {"items": ALBUMS if a.get("type") == "albums" else TRACKS, "suite": False}
    if cmd == "jouer":
        ids = a.get("ids", [])
        queue = [t for i in ids for t in TRACKS if t["id"] == i] or TRACKS
        load(min(a.get("index", 0), len(queue) - 1))
        state["etat"] = "paused" if a.get("attente") else "playing"
        state["pos"] = float(a.get("pos") or 0)
        state["aleatoire"] = 1 if a.get("melange") else 0
        return snap()
    if cmd in ("pause", "arreter"):
        state["etat"] = "paused"
        return snap()
    if cmd == "reprendre":
        state["etat"] = "playing"
        return snap()
    if cmd == "basculer":
        state["etat"] = "paused" if state["etat"] == "playing" else "playing"
        return snap()
    if cmd in ("suivant", "precedent") and queue:
        load(max(0, min(len(queue) - 1, state["index"] + (1 if cmd == "suivant" else -1))))
        return snap()
    if cmd == "aller":
        state["pos"] = float(a.get("s", 0))
        return snap()
    if cmd == "aller_a" and queue:
        load(max(0, min(len(queue) - 1, int(a.get("i", 0)))))
        state["etat"] = "playing"
        return snap()
    if cmd in ("volume", "aleatoire", "repetition"):
        state[{"volume": "volume", "aleatoire": "aleatoire", "repetition": "repetition"}[cmd]] = a.get("v", 0)
        return snap()
    if cmd == "file":
        return {"position": state["index"], "items": [{"id": t["id"], "titre": t["nom"], "artiste": t["artiste"], "duree": t["duree"], "art": t["art"]} for t in queue]}
    if cmd == "ajouter":
        return snap()
    if cmd == "paroles":
        if not SIGNED_IN or os.environ.get("FAKE_LYRICS") == "0":
            return {"synchro": False, "lignes": []}
        return {"synchro": True, "lignes": [{"t": 60.0 + 5 * i, "l": line} for i, line in enumerate(LYRICS)]}
    if cmd == "note":
        return {"aime": True}
    if cmd == "aimer":
        return {"aime": bool(a.get("v"))}
    if cmd == "connexion":
        return "ouverte"
    raise RuntimeError("commande_inconnue")


def send(c, d):
    try:
        c.sendall((json.dumps(d, ensure_ascii=False) + "\n").encode())
    except OSError:
        pass


def broadcast(d):
    for c, st in list(clients.items()):
        if st["abonne"]:
            send(c, d)


def main():
    global ready
    if os.path.exists(SOCKET):
        os.unlink(SOCKET)
    s = socket.socket(socket.AF_UNIX)
    s.bind(SOCKET)
    os.chmod(SOCKET, 0o600)
    s.listen(4)
    s.setblocking(False)
    print("prise", flush=True)
    sel = selectors.DefaultSelector()
    sel.register(s, selectors.EVENT_READ)
    last = time.time()
    delay = float(os.environ.get("FAKE_DELAY", "0.3"))
    while True:
        for k, _ in sel.select(0.25):
            if k.fileobj is s:
                c, _ = s.accept()
                c.setblocking(True)
                clients[c] = {"buf": b"", "abonne": False}
                sel.register(c, selectors.EVENT_READ)
                continue
            c = k.fileobj
            b = c.recv(65536)
            if not b:
                sel.unregister(c)
                clients.pop(c, None)
                c.close()
                continue
            clients[c]["buf"] += b
            while b"\n" in clients[c]["buf"]:
                line, clients[c]["buf"] = clients[c]["buf"].split(b"\n", 1)
                m = json.loads(line)
                cmd = m.pop("cmd")
                idc = m.pop("rid", None)
                if cmd == "quitter":
                    send(c, {"id": idc, "ok": True})
                    os.unlink(SOCKET)
                    return
                before = snap()
                try:
                    d = answer(c, cmd, m)
                    send(c, {"id": idc, "ok": True, "data": d})
                except RuntimeError as e:
                    send(c, {"id": idc, "ok": False, "erreur": str(e)})
                if snap() != before:
                    broadcast(dict(snap(), event="etat"))
        if not ready and time.time() - started > delay:
            ready = True
            broadcast({"event": "pret"})
        if time.time() - last >= 1:
            last = time.time()
            if state["etat"] == "playing":
                state["pos"] = min(state["duree"], state["pos"] + 1)
                broadcast({"event": "position", "pos": state["pos"], "duree": state["duree"]})


if __name__ == "__main__":
    main()
