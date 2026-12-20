#!/usr/bin/env python3
"""Sillage engine: music.apple.com in a windowless QtWebEngine page, driven over a private Unix socket.

One JSON request per line. No network port, no page token read, no media extraction.
Requests and answers use the French command names of the wire protocol (see docs/architecture.md).
"""

import argparse
import glob
import json
import os
import re
import signal
import socket
import stat
import sys
import time

from PySide6.QtCore import QCoreApplication, QObject, QSocketNotifier, Qt, QTimer, QUrl
from PySide6.QtNetwork import QLocalServer
from PySide6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile, QWebEngineSettings
from PySide6.QtWidgets import QApplication

args = None
PRISE = ACCUEIL = ""

HOTES = re.compile(r"(^|\.)(apple\.com|icloud\.com|mzstatic\.com|apple-cloudkit\.com|cdn-apple\.com|apple)$")
ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")
MAXLIGNE = 65536
MARQUE = "\x01SG"


def cookie_autorise(request):
    return bool(HOTES.search(request.origin.host()))


class Page(QWebEnginePage):
    def __init__(self, profil, moteur, parent=None):
        super().__init__(profil, parent)
        self.moteur = moteur
        self.permissionRequested.connect(lambda p: p.deny())

    def acceptNavigationRequest(self, url, typ, principal):
        u = urlparse_https(url)
        return bool(u and HOTES.search(u))

    def javaScriptConsoleMessage(self, niveau, msg, ligne, source):
        # Code run by runJavaScript has an empty source. Page scripts and frames carry
        # their URL: they could otherwise forge states and answers.
        if not source and msg.startswith(MARQUE):
            self.moteur.marqueur(msg[len(MARQUE) :])


def art_sur(d):
    """Drops every cover address that is not https: it is opened by the window and by MPRIS."""
    if isinstance(d, dict):
        return {k: (v if isinstance(v, str) and v.startswith("https://") else None) if k == "art" else art_sur(v) for k, v in d.items()}
    if isinstance(d, list):
        return [art_sur(x) for x in d]
    return d


def urlparse_https(url):
    from urllib.parse import urlparse

    u = urlparse(url.toString())
    return u.hostname if u.scheme == "https" and u.hostname else ""


INIT = r"""(function(){ if(window.__sg) return 'deja';
 const ST={0:'none',1:'loading',2:'playing',3:'paused',4:'stopped',5:'ended',6:'seeking',7:'waiting',8:'stalled',9:'completed'};
 const E=window.__sg={};
 E.art=function(a,w){ if(!a||!a.url) return null; return String(a.url).replace('{w}',w).replace('{h}',w).replace('{c}','bb').replace('{f}','jpg'); };
 E.slim=function(x){ const a=x.attributes||{}; const pp=a.playParams||{};
   return {id:x.id,type:x.type,nom:a.name||a.title||null,artiste:a.artistName||a.curatorName||null,
   album:a.albumName||null,duree:a.durationInMillis?a.durationInMillis/1000:null,art:E.art(a.artwork,300),
   annee:a.releaseDate?String(a.releaseDate).slice(0,4):null,n:a.trackNumber||null,cid:pp.catalogId||null}; };
 E.snap=function(){ const mk=MusicKit.getInstance(); const n=mk.nowPlayingItem; const a=(n&&n.attributes)||{};
   const items=(mk.queue&&mk.queue.items)||[]; const pp=a.playParams||{};
   return {etat:ST[mk.playbackState]||'?',pos:mk.currentPlaybackTime||0,duree:mk.currentPlaybackDuration||0,id:n?n.id:null,
    cid:n?(pp.catalogId||n.id):null,
    titre:n?(n.title||a.name||null):null,artiste:n?(n.artistName||a.artistName||null):null,album:n?(n.albumName||a.albumName||null):null,
    art:n?(E.art(a.artwork,600)||n.artworkURL||null):null,index:mk.nowPlayingItemIndex,taille:items.length,volume:mk.volume,
    aleatoire:mk.shuffleMode,repetition:mk.repeatMode,connecte:!!mk.isAuthorized,
    kbps:mk.bitrate||null,apercu:!mk.isAuthorized||!!mk.previewOnly,en_ligne:navigator.onLine}; };
 E.lie=function(){ const mk=MusicKit.getInstance(); if(E.lie_ok) return; E.lie_ok=1;
   ['playbackStateDidChange','nowPlayingItemDidChange','queueItemsDidChange','queuePositionDidChange','playbackVolumeDidChange',
    'shuffleModeDidChange','repeatModeDidChange','authorizationStatusDidChange'].forEach(n=>mk.addEventListener(n,()=>{console.debug('\x01SGV'+JSON.stringify(E.snap()))}));
   ['online','offline'].forEach(n=>window.addEventListener(n,()=>{console.debug('\x01SGV'+JSON.stringify(E.snap()))}));
   mk.addEventListener('mediaPlaybackError',e=>{console.debug('\x01SGE'+String((e&&(e.errorCode||e.name||e.message))||'lecture').slice(0,80))});
   setInterval(()=>{ if(mk.playbackState===2) console.debug('\x01SGP'+mk.currentPlaybackTime+'\t'+mk.currentPlaybackDuration) },1000); };
 E.liste=async function(chemin,params,max){ const mk=MusicKit.getInstance(); let out=[]; let p=chemin; let q=params||{};
   for(let i=0;i<max&&p;i++){ const r=await mk.api.music(p,q); const d=(r.data&&r.data.data)||[]; out=out.concat(d);
     p=r.data&&r.data.next?String(r.data.next).replace(/^\//,''):null; q={}; }
   return out; };
 return 'ok'; })()"""

PRET = "(function(){try{ if(typeof MusicKit==='undefined'||!MusicKit.getInstance()) return false; window.__sg.lie(); return true;}catch(e){return false}})()"

HORS_LIGNE = re.compile(r"Unable to complete request|Failed to fetch|NetworkError|ERR_INTERNET|ERR_NAME|ERR_NETWORK|net::", re.I)
JOUE = ("playing", "loading", "waiting", "seeking", "stalled")
TYPES_REC = {"songs", "albums", "artists", "playlists", "stations"}
TYPES_LIB = {"songs", "albums", "artists", "playlists"}
TYPES_JOUER = {"songs", "albums", "playlists", "stations"}


def entier(a, cle, defaut, mini, maxi):
    v = a.get(cle, defaut)
    if isinstance(v, bool) or not isinstance(v, (int, float)) or v != v:
        raise ValueError(cle)
    return max(mini, min(maxi, v))


def v_rechercher(a):
    q = a.get("q")
    if not isinstance(q, str) or not 1 <= len(q) <= 200:
        raise ValueError("q")
    t = a.get("types", "songs,albums,artists,playlists")
    if not isinstance(t, str) or not set(t.split(",")) <= TYPES_REC:
        raise ValueError("types")
    return {"q": q, "types": t, "limit": int(entier(a, "limit", 8, 1, 25))}


def v_jouer(a):
    k, ids = a.get("kind", "songs"), a.get("ids")
    if k not in TYPES_JOUER or not isinstance(ids, list) or not 1 <= len(ids) <= 300 or not all(isinstance(i, str) and ID.fullmatch(i) for i in ids):
        raise ValueError("kind/ids")
    return {
        "kind": k,
        "ids": ids,
        "index": int(entier(a, "index", 0, 0, 299)),
        "melange": bool(a.get("melange") is True),
        "attente": bool(a.get("attente") is True),
        "pos": entier(a, "pos", 0, 0, 86400),
    }


def v_ajouter(a):
    if (
        a.get("kind", "songs") not in ("songs", "albums", "playlists")
        or not isinstance(a.get("id"), str)
        or not ID.fullmatch(a["id"])
        or a.get("ou", "suite") not in ("suite", "fin")
    ):
        raise ValueError("kind/id/ou")
    return {"kind": a.get("kind", "songs"), "id": a["id"], "ou": a.get("ou", "suite")}


def v_biblio(a):
    if a.get("type") not in TYPES_LIB:
        raise ValueError("type")
    return {"type": a["type"], "offset": int(entier(a, "offset", 0, 0, 100000)), "limit": int(entier(a, "limit", 25, 1, 100))}


def v_contenu(a):
    if a.get("kind") not in ("albums", "playlists", "artists") or not isinstance(a.get("id"), str) or not ID.fullmatch(a["id"]):
        raise ValueError("kind/id")
    return {"kind": a["kind"], "id": a["id"]}


def v_id(a):
    if not isinstance(a.get("id"), str) or not ID.fullmatch(a["id"]):
        raise ValueError("id")
    return {"id": a["id"]}


def v_aimer(a):
    d = v_id(a)
    d["v"] = int(entier(a, "v", 1, 0, 1))
    return d


RIEN = lambda a: {}
JS = "const mk=MusicKit.getInstance();"
SLIM = "(x||[]).map(__sg.slim).filter(i=>i.id)"
CMDS = {
    "etat": (RIEN, "return __sg.snap();"),
    "rechercher": (
        v_rechercher,
        "const r=await mk.api.music('v1/catalog/{{storefrontId}}/search',{term:A.q,types:A.types,limit:A.limit});"
        "const res=(r.data&&r.data.results)||{};const o={};for(const k in res){o[k]=(res[k].data||[]).map(__sg.slim)}return o;",
    ),
    "jouer": (
        v_jouer,
        "const q={};if(A.kind==='songs'){q.songs=A.ids;q.startWith=A.index}else{q[A.kind.slice(0,-1)]=A.ids[0];"
        "if(A.index>0)q.startWith=A.index}mk.shuffleMode=A.melange?1:0;await mk.setQueue(q);"
        "if(!A.attente)await mk.play();if(A.pos>0){try{await mk.seekToTime(A.pos)}catch(e){}}return __sg.snap();",
    ),
    "pause": (RIEN, "await mk.pause();return __sg.snap();"),
    "reprendre": (RIEN, "await mk.play();return __sg.snap();"),
    "basculer": (RIEN, "if(mk.playbackState===2){await mk.pause()}else{await mk.play()}return __sg.snap();"),
    "suivant": (RIEN, "await mk.skipToNextItem();return __sg.snap();"),
    "precedent": (RIEN, "await mk.skipToPreviousItem();return __sg.snap();"),
    "arreter": (RIEN, "await mk.stop();return __sg.snap();"),
    "aller": (lambda a: {"s": entier(a, "s", 0, 0, 86400)}, "await mk.seekToTime(A.s);return __sg.snap();"),
    "volume": (lambda a: {"v": entier(a, "v", 0.5, 0, 1)}, "mk.volume=A.v;return __sg.snap();"),
    "aleatoire": (lambda a: {"v": int(entier(a, "v", 0, 0, 1))}, "mk.shuffleMode=A.v;return __sg.snap();"),
    "repetition": (lambda a: {"v": int(entier(a, "v", 0, 0, 2))}, "mk.repeatMode=A.v;return __sg.snap();"),
    "file": (
        RIEN,
        "const it=(mk.queue&&mk.queue.items)||[];return {position:mk.nowPlayingItemIndex,items:it.slice(0,500).map(i=>({id:i.id,"
        "titre:i.title||null,artiste:i.artistName||null,duree:i.playbackDuration?i.playbackDuration/1000:null,"
        "art:__sg.art((i.attributes||{}).artwork,120)}))};",
    ),
    "aller_a": (lambda a: {"i": int(entier(a, "i", 0, 0, 5000))}, "await mk.changeToMediaAtIndex(A.i);return __sg.snap();"),
    "ajouter": (v_ajouter, "const q={};q[A.kind.slice(0,-1)]=A.id;if(A.ou==='suite'){await mk.playNext(q)}else{await mk.playLater(q)}return __sg.snap();"),
    "accueil": (
        RIEN,
        "const o={connecte:!!mk.isAuthorized,rangs:[]};const sl=x=>" + SLIM + ";"
        "if(mk.isAuthorized){try{const r=await mk.api.music('v1/me/recent/played',{limit:10});"
        "const it=sl(r.data&&r.data.data);if(it.length)o.rangs.push({cle:'recent',items:it})}catch(e){}"
        "try{const r=await mk.api.music('v1/me/recommendations',{limit:6});for(const g of ((r.data&&r.data.data)||[])){"
        "const a=g.attributes||{};const t=(a.title&&a.title.stringForDisplay)||'';"
        "const it=sl(g.relationships&&g.relationships.contents&&g.relationships.contents.data);"
        "if(it.length)o.rangs.push({cle:'reco',titre:t,items:it.slice(0,12)})}}catch(e){}}"
        "try{const r=await mk.api.music('v1/catalog/{{storefrontId}}/charts',{types:'albums,playlists',limit:12});"
        "const c=(r.data&&r.data.results)||{};for(const k of ['albums','playlists']){for(const ch of (c[k]||[])){"
        "const it=sl(ch.data);if(it.length)o.rangs.push({cle:'top_'+k,titre:ch.name||'',items:it})}}}catch(e){}"
        "return o;",
    ),
    "contenu": (
        v_contenu,
        "const bib=/^[lpi]\\./.test(A.id);let d,items=[],albums=[];"
        "if(A.kind==='artists'){const r=await mk.api.music('v1/catalog/{{storefrontId}}/artists/'+A.id,{views:'top-songs,full-albums'});"
        "d=r.data.data[0];const v=d.views||{};items=((v['top-songs']||{}).data)||[];albums=((v['full-albums']||{}).data)||[];}"
        "else{const base=bib?'v1/me/library/'+A.kind+'/':'v1/catalog/{{storefrontId}}/'+A.kind+'/';"
        "const r=await mk.api.music(base+A.id);d=r.data.data[0];items=await __sg.liste(base+A.id+'/tracks',{limit:100},5);}"
        "const h=__sg.slim(d);return {entete:h,items:" + SLIM.replace("x||[]", "items") + ",albums:" + SLIM.replace("x||[]", "albums") + "};",
    ),
    "listes": (
        lambda a: {"offset": int(entier(a, "offset", 0, 0, 100000))},
        "if(!mk.isAuthorized) throw new Error('non_connecte');const r=await mk.api.music('v1/me/library/playlists',{limit:100,offset:A.offset});"
        "return {items:" + SLIM.replace("x||[]", "r.data&&r.data.data") + ",suite:!!(r.data&&r.data.next)};",
    ),
    "bibliotheque": (
        v_biblio,
        "if(!mk.isAuthorized) throw new Error('non_connecte');const r=await mk.api.music('v1/me/library/'+A.type,{limit:A.limit,offset:A.offset});"
        "return {items:(r.data&&r.data.data||[]).map(__sg.slim),suite:!!(r.data&&r.data.next)};",
    ),
    "aimer": (
        v_aimer,
        "if(!mk.isAuthorized) throw new Error('non_connecte');const p='v1/me/ratings/songs/'+A.id;"
        "if(A.v){await mk.api.music(p,{},{fetchOptions:{method:'PUT',body:JSON.stringify({type:'rating',attributes:{value:1}})}})}"
        "else{await mk.api.music(p,{},{fetchOptions:{method:'DELETE'}})}return {aime:!!A.v};",
    ),
    "note": (
        v_id,
        "if(!mk.isAuthorized) return {aime:false};try{const r=await mk.api.music('v1/me/ratings/songs/'+A.id);"
        "const d=(r.data&&r.data.data)||[];return {aime:!!(d[0]&&d[0].attributes&&d[0].attributes.value===1)}}catch(e){return {aime:false}}",
    ),
    "paroles": (
        v_id,
        "if(!mk.isAuthorized) return {ttml:null};for(const k of ['syncedLyrics','lyrics']){try{"
        "const r=await mk.api.music('v1/catalog/{{storefrontId}}/songs/'+A.id+'/'+k);const d=(r.data&&r.data.data)||[];"
        "const t=d[0]&&d[0].attributes&&d[0].attributes.ttml;if(t)return {ttml:String(t).slice(0,524288)}}catch(e){}}return {ttml:null};",
    ),
}


def horloge(v):
    v = (v or "").strip()
    try:
        if v.endswith("s"):
            return float(v[:-1])
        parts = [float(p) for p in v.split(":")]
    except ValueError:
        return None
    t = 0.0
    for p in parts:
        t = t * 60 + p
    return t


def lignes_ttml(ttml):
    import xml.etree.ElementTree as ET

    if not isinstance(ttml, str) or not ttml or len(ttml) > 524288 or "<!DOCTYPE" in ttml or "<!ENTITY" in ttml:
        return {"synchro": False, "lignes": []}
    try:
        racine = ET.fromstring(ttml)  # noqa: S314  # nosec B314 (DOCTYPE/ENTITY refused above, size capped)
    except ET.ParseError:
        return {"synchro": False, "lignes": []}
    out, synchro = [], False
    for el in racine.iter():
        if not isinstance(el.tag, str) or (not el.tag.endswith("}p") and el.tag != "p"):
            continue
        texte = " ".join("".join(el.itertext()).split())[:300]
        if not texte:
            continue
        t = horloge(el.get("begin"))
        synchro = synchro or t is not None
        out.append({"t": t if t is not None else -1, "l": texte})
        if len(out) >= 2000:
            break
    return {"synchro": synchro, "lignes": out}


POST = {"paroles": lambda d: lignes_ttml((d or {}).get("ttml"))}


CHEMIN = "/org/mpris/MediaPlayer2"
RACINE, LECTEUR, PROPS = "org.mpris.MediaPlayer2", "org.mpris.MediaPlayer2.Player", "org.freedesktop.DBus.Properties"
XML = """<node>
<interface name="org.mpris.MediaPlayer2"><method name="Raise"/><method name="Quit"/>
<property name="CanQuit" type="b" access="read"/><property name="CanRaise" type="b" access="read"/>
<property name="HasTrackList" type="b" access="read"/><property name="Identity" type="s" access="read"/>
<property name="DesktopEntry" type="s" access="read"/><property name="SupportedUriSchemes" type="as" access="read"/>
<property name="SupportedMimeTypes" type="as" access="read"/></interface>
<interface name="org.mpris.MediaPlayer2.Player"><method name="Next"/><method name="Previous"/><method name="Pause"/>
<method name="PlayPause"/><method name="Stop"/><method name="Play"/>
<method name="Seek"><arg direction="in" name="Offset" type="x"/></method>
<method name="SetPosition"><arg direction="in" name="TrackId" type="o"/><arg direction="in" name="Position" type="x"/></method>
<method name="OpenUri"><arg direction="in" name="Uri" type="s"/></method>
<signal name="Seeked"><arg name="Position" type="x"/></signal>
<property name="PlaybackStatus" type="s" access="read"/><property name="LoopStatus" type="s" access="readwrite"/>
<property name="Rate" type="d" access="readwrite"/><property name="Shuffle" type="b" access="readwrite"/>
<property name="Metadata" type="a{sv}" access="read"/><property name="Volume" type="d" access="readwrite"/>
<property name="Position" type="x" access="read"/><property name="MinimumRate" type="d" access="read"/>
<property name="MaximumRate" type="d" access="read"/><property name="CanGoNext" type="b" access="read"/>
<property name="CanGoPrevious" type="b" access="read"/><property name="CanPlay" type="b" access="read"/>
<property name="CanPause" type="b" access="read"/><property name="CanSeek" type="b" access="read"/>
<property name="CanControl" type="b" access="read"/></interface>
<interface name="org.freedesktop.DBus.Introspectable"><method name="Introspect"><arg direction="out" type="s"/></method></interface>
<interface name="org.freedesktop.DBus.Properties">
<method name="Get"><arg direction="in" type="s"/><arg direction="in" type="s"/><arg direction="out" type="v"/></method>
<method name="GetAll"><arg direction="in" type="s"/><arg direction="out" type="a{sv}"/></method>
<method name="Set"><arg direction="in" type="s"/><arg direction="in" type="s"/><arg direction="in" type="v"/></method>
<signal name="PropertiesChanged"><arg type="s"/><arg type="a{sv}"/><arg type="as"/></signal></interface>
</node>"""
BOUCLE = {0: "None", 1: "Track", 2: "Playlist"}


class Mpris:
    def __init__(self, moteur):
        from jeepney import HeaderFields, MessageType, DBusAddress, new_error, new_method_return, new_signal
        from jeepney.bus_messages import message_bus
        from jeepney.io.blocking import open_dbus_connection

        self.j = dict(HF=HeaderFields, MT=MessageType, Adr=DBusAddress, err=new_error, ret=new_method_return, sig=new_signal)
        self.m = moteur
        self.c = open_dbus_connection(bus="SESSION")
        nom = "org.mpris.MediaPlayer2.sillage"
        rep = self.c.send_and_get_reply(message_bus.RequestName(nom, 4), timeout=3)
        if rep.body[0] != 1:
            nom += ".instance%d" % os.getpid()
            self.c.send_and_get_reply(message_bus.RequestName(nom, 4), timeout=3)
        self.nom = nom
        try:
            self.c.send(message_bus.StartServiceByName("org.mpris.MediaPlayer2.playerctld"))
        except Exception:
            pass
        self.s = {}
        self.pos, self.vu = 0.0, time.monotonic()
        self.c.sock.setblocking(False)
        self.n = QSocketNotifier(self.c.sock.fileno(), QSocketNotifier.Type.Read)
        self.n.activated.connect(self.lire)

    def lire(self, *_):
        while True:
            try:
                b = self.c.sock.recv(65536)
            except (BlockingIOError, InterruptedError):
                break
            except OSError:
                b = b""
            if not b:
                self.n.setEnabled(False)
                return
            self.c.parser.add_data(b)
        while True:
            msg = self.c.parser.get_next_message()
            if msg is None:
                break
            try:
                self.traite(msg)
            except Exception:
                pass

    def envoie(self, msg):
        try:
            self.c.sock.setblocking(True)
            self.c.send(msg)
        except OSError:
            pass
        finally:
            self.c.sock.setblocking(False)

    def position(self):
        p = self.pos + ((time.monotonic() - self.vu) if self.s.get("etat") == "playing" else 0)
        return int(max(0.0, p) * 1e6)

    def meta(self):
        s = self.s
        if not s.get("id"):
            return {"mpris:trackid": ("o", "/org/mpris/MediaPlayer2/TrackList/NoTrack")}
        m = {"mpris:trackid": ("o", "/org/mpris/MediaPlayer2/track/" + re.sub(r"[^A-Za-z0-9_]", "_", str(s["id"]))[:60]), "xesam:title": ("s", str(s.get("titre") or "")[:300])}
        if s.get("duree"):
            m["mpris:length"] = ("x", int(float(s["duree"]) * 1e6))
        if s.get("artiste"):
            m["xesam:artist"] = ("as", [str(s["artiste"])[:300]])
        if s.get("album"):
            m["xesam:album"] = ("s", str(s["album"])[:300])
        if s.get("art"):
            m["mpris:artUrl"] = ("s", str(s["art"])[:1000])
        return m

    def proprietes(self, iface):
        s = self.s
        if iface == RACINE:
            return {
                "CanQuit": ("b", False),
                "CanRaise": ("b", False),
                "HasTrackList": ("b", False),
                "Identity": ("s", "Sillage"),
                "DesktopEntry": ("s", "sillage"),
                "SupportedUriSchemes": ("as", []),
                "SupportedMimeTypes": ("as", []),
            }
        if iface == LECTEUR:
            etat = {"playing": "Playing", "paused": "Paused", "loading": "Playing", "waiting": "Playing", "seeking": "Playing", "stalled": "Playing"}.get(s.get("etat"), "Stopped")
            a = bool(s.get("id"))
            return {
                "PlaybackStatus": ("s", etat),
                "LoopStatus": ("s", BOUCLE.get(s.get("repetition"), "None")),
                "Rate": ("d", 1.0),
                "MinimumRate": ("d", 1.0),
                "MaximumRate": ("d", 1.0),
                "Shuffle": ("b", bool(s.get("aleatoire"))),
                "Metadata": ("a{sv}", self.meta()),
                "Volume": ("d", float(s.get("volume") if s.get("volume") is not None else 1.0)),
                "Position": ("x", self.position()),
                "CanGoNext": ("b", a),
                "CanGoPrevious": ("b", a),
                "CanPlay": ("b", a),
                "CanPause": ("b", a),
                "CanSeek": ("b", a and bool(s.get("duree"))),
                "CanControl": ("b", True),
            }
        return {}

    def traite(self, msg):
        j, h = self.j, msg.header
        if h.message_type != j["MT"].method_call:
            return
        f = h.fields
        iface, membre = f.get(j["HF"].interface), f.get(j["HF"].member)
        if f.get(j["HF"].path) != CHEMIN:
            return self.envoie(j["err"](msg, "org.freedesktop.DBus.Error.UnknownObject", "s", ("objet inconnu",)))
        if membre == "Introspect":
            return self.envoie(j["ret"](msg, "s", (XML,)))
        if iface == PROPS:
            if membre == "Get":
                v = self.proprietes(msg.body[0]).get(msg.body[1])
                if v is None:
                    return self.envoie(j["err"](msg, "org.freedesktop.DBus.Error.InvalidArgs", "s", ("unknown property",)))
                return self.envoie(j["ret"](msg, "v", (v,)))
            if membre == "GetAll":
                return self.envoie(j["ret"](msg, "a{sv}", (self.proprietes(msg.body[0]),)))
            if membre == "Set":
                _, nom, (sig, val) = msg.body
                if nom == "Volume" and sig == "d":
                    self.m.ordre("volume", {"v": max(0.0, min(1.0, float(val)))})
                elif nom == "Shuffle" and sig == "b":
                    self.m.ordre("aleatoire", {"v": 1 if val else 0})
                elif nom == "LoopStatus" and sig == "s":
                    self.m.ordre("repetition", {"v": {"None": 0, "Track": 1, "Playlist": 2}.get(val, 0)})
                return self.envoie(j["ret"](msg))
        ordres = {"Play": "reprendre", "Pause": "pause", "PlayPause": "basculer", "Stop": "pause", "Next": "suivant", "Previous": "precedent"}
        if membre in ordres and iface in (LECTEUR, None):
            self.m.ordre(ordres[membre], {})
        elif membre == "Seek" and iface in (LECTEUR, None):
            self.m.ordre("aller", {"s": max(0.0, self.position() / 1e6 + int(msg.body[0]) / 1e6)})
        elif membre == "SetPosition" and iface in (LECTEUR, None):
            self.m.ordre("aller", {"s": max(0.0, int(msg.body[1]) / 1e6)})
        elif membre in ("Raise", "Quit", "OpenUri"):
            pass
        else:
            return self.envoie(j["err"](msg, "org.freedesktop.DBus.Error.UnknownMethod", "s", ("unknown method",)))
        self.envoie(j["ret"](msg))

    def maj(self, s):
        avant = self.proprietes(LECTEUR)
        self.s = dict(s)
        self.pos, self.vu = float(s.get("pos") or 0), time.monotonic()
        apres = self.proprietes(LECTEUR)
        change = {k: v for k, v in apres.items() if k != "Position" and avant.get(k) != v}
        if change:
            self.envoie(self.j["sig"](self.j["Adr"](CHEMIN, interface=PROPS), "PropertiesChanged", "sa{sv}as", (LECTEUR, change, [])))

    def place(self, pos, saut=False):
        self.pos, self.vu = float(pos), time.monotonic()
        if saut:
            self.envoie(self.j["sig"](self.j["Adr"](CHEMIN, interface=LECTEUR), "Seeked", "x", (self.position(),)))


class Moteur(QObject):
    def __init__(self, app):
        super().__init__()
        self.app = app
        self.fenetres = []
        self.attente = {}
        self.n = 0
        self.pret = False
        self.clients = {}
        self.connexion = None
        self.ouvert = False
        self.etat = {}
        p = QWebEngineProfile("moteur", self)
        p.setPersistentStoragePath(args.profil + "/data")
        p.setCachePath(args.profil + "/cache")
        p.setPersistentCookiesPolicy(QWebEngineProfile.PersistentCookiesPolicy.ForcePersistentCookies)
        p.cookieStore().setCookieFilter(cookie_autorise)
        p.setHttpCacheType(QWebEngineProfile.HttpCacheType.DiskHttpCache)
        p.setHttpCacheMaximumSize(200 * 1024 * 1024)
        p.setSpellCheckEnabled(False)
        self.profil = p
        self.page = Page(p, self, self)
        self.page.setAudioMuted(args.muet)
        s = self.page.settings()
        W = QWebEngineSettings.WebAttribute
        for att, val in (
            (W.PlaybackRequiresUserGesture, False),
            (W.JavascriptCanOpenWindows, False),
            (W.LocalContentCanAccessFileUrls, False),
            (W.JavascriptCanAccessClipboard, False),
            (W.JavascriptCanPaste, False),
            (W.ScreenCaptureEnabled, False),
            (W.WebRTCPublicInterfacesOnly, True),
            (W.PdfViewerEnabled, False),
            (W.DnsPrefetchEnabled, False),
            (W.HyperlinkAuditingEnabled, False),
        ):
            s.setAttribute(att, val)
        if args.leger:
            for att in (W.AutoLoadImages, W.AutoLoadIconsForPage, W.WebGLEnabled, W.Accelerated2dCanvasEnabled, W.ScrollAnimatorEnabled):
                s.setAttribute(att, False)
        self.page.loadFinished.connect(self.charge)
        self.page.renderProcessTerminated.connect(lambda *_: QTimer.singleShot(1000, self.recharge))
        self.injoignable = False
        self.echecs = 0
        self.limite = QTimer(self)
        self.limite.setSingleShot(True)
        self.limite.setInterval(60000)
        self.limite.timeout.connect(lambda: None if self.pret else self.rate())
        self.relance = QTimer(self)
        self.relance.setSingleShot(True)
        self.relance.timeout.connect(self.recharge)
        self.garde = QTimer(self)
        self.garde.setInterval(30000)
        self.garde.timeout.connect(self.veilleur)
        self.garde.start()
        self.decalage = time.clock_gettime(time.CLOCK_BOOTTIME) - time.monotonic()
        self.attend_garde = False
        self.connu = os.path.join(args.profil, ".connecte")
        self.attente_pret = QTimer(self)
        self.attente_pret.setInterval(500)
        self.attente_pret.timeout.connect(self.demande_pret)
        self.veille = QTimer(self)
        self.veille.setSingleShot(True)
        self.veille.setInterval(max(5, args.inactivite) * 1000)
        self.veille.timeout.connect(self.endort)
        self.mpris = None
        if not args.sans_mpris:
            try:
                self.mpris = Mpris(self)
            except Exception:
                self.mpris = None
        self.serveur = QLocalServer(self)
        QLocalServer.removeServer(PRISE)
        self.serveur.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
        if not self.serveur.listen(PRISE):
            sys.exit("socket: " + self.serveur.errorString())
        os.chmod(PRISE, 0o600)
        self.serveur.newConnection.connect(self.nouveau)
        print("prise", flush=True)
        self.page.load(QUrl(ACCUEIL))
        self.surveille()

    def surveille(self):
        joue = self.etat.get("etat") in JOUE
        try:
            if joue or self.ouvert or self.connexion is not None:
                self.veille.stop()
            elif not self.veille.isActive():
                self.veille.start()
        except RuntimeError:
            pass

    def endort(self):
        self.diffuse({"event": "fin", "raison": "inactivite"})
        QTimer.singleShot(200, self.app.quit)

    def charge(self, ok):
        self.pret = False
        if ok:
            self.page.runJavaScript(INIT)
            self.attente_pret.start()
            self.limite.start()
        else:
            self.rate()

    def rate(self):
        self.attente_pret.stop()
        self.limite.stop()
        self.echecs += 1
        self.diffuse({"event": "reseau", "ok": False, "essai": self.echecs})
        self.relance.start(min(60, 5 * 2 ** min(self.echecs - 1, 4)) * 1000)

    def recharge(self):
        if self.pret:
            self.diffuse({"event": "recharge"})
        self.pret = False
        self.attend_garde = False
        self.attente_pret.stop()
        self.page.load(QUrl(ACCUEIL))

    def veilleur(self, force_reveil=False):
        dec = time.clock_gettime(time.CLOCK_BOOTTIME) - time.monotonic()
        dormi = force_reveil or dec - self.decalage > 20
        self.decalage = dec
        if not self.pret:
            return
        if dormi and self.etat.get("etat") not in JOUE:
            return self.recharge()
        if self.attend_garde:
            self.attend_garde = False
            pid = self.page.renderProcessPid()
            if pid > 0:
                try:
                    os.kill(pid, signal.SIGKILL)
                    return None
                except OSError:
                    pass
            return self.recharge()
        self.attend_garde = True

        def r(v):
            self.attend_garde = False
            if not v:
                self.recharge()

        self.page.runJavaScript(PRET, 0, r)

    def demande_pret(self):
        def r(v):
            if v and not self.pret:
                self.pret = True
                self.attente_pret.stop()
                self.limite.stop()
                if self.echecs:
                    self.diffuse({"event": "reseau", "ok": True})
                self.echecs = 0
                self.diffuse({"event": "pret"})
                self.ordre("etat", {})

        self.page.runJavaScript(PRET, 0, r)

    def marqueur(self, m):
        if m.startswith("E"):
            return self.diffuse({"event": "erreur_lecture", "code": re.sub(r"[^A-Za-z0-9_ .-]", "", m[1:])[:80]})
        if m.startswith("V"):
            try:
                d = art_sur(json.loads(m[1:]))
            except (ValueError, RecursionError):
                return
            self.nouvel_etat(d)
        elif m.startswith("P"):
            try:
                a, b = m[1:].split("\t")
                pos, duree = float(a), float(b)
            except ValueError:
                return
            self.etat["pos"] = pos
            if self.mpris:
                self.mpris.place(pos)
            self.diffuse({"event": "position", "pos": pos, "duree": duree})
        elif m.startswith("R"):
            i, _, corps = m[1:].partition("\t")
            e = self.attente.pop(i, None)
            if e:
                e[2].stop()
                try:
                    d = art_sur(json.loads(corps))
                except (ValueError, RecursionError):
                    d = {"ok": False, "erreur": "reponse_illisible"}
                if d.get("ok") and e[3] in POST:
                    try:
                        d["data"] = POST[e[3]](d.get("data"))
                    except Exception:
                        d = {"ok": False, "erreur": "reponse_illisible"}
                if d.get("ok") and isinstance(d.get("data"), dict) and "etat" in d["data"] and "connecte" in d["data"]:
                    self.nouvel_etat(d["data"])
                coupe = not d.get("ok") and HORS_LIGNE.search(str(d.get("erreur", "")))
                if coupe and not self.injoignable:
                    self.injoignable = True
                    self.diffuse({"event": "reseau", "ok": False})
                elif d.get("ok") and self.injoignable:
                    self.injoignable = False
                    self.diffuse({"event": "reseau", "ok": True})
                if e[0] is not None:
                    self.repond(e[0], e[1], d)

    def nouvel_etat(self, d):
        if not isinstance(d, dict):
            return
        saut = abs(float(d.get("pos") or 0) - float(self.etat.get("pos") or 0)) > 3 and d.get("id") == self.etat.get("id")
        if d.get("connecte") is True and not os.path.exists(self.connu):
            try:
                os.close(os.open(self.connu, os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600))
            except OSError:
                pass
        d["expire"] = d.get("connecte") is not True and os.path.exists(self.connu)
        d["cdm"] = bool(args.cdm)
        self.etat = d
        if self.mpris:
            self.mpris.maj(d)
            if saut:
                self.mpris.place(d.get("pos") or 0, saut=True)
        self.diffuse(dict(d, event="etat"))
        self.surveille()

    def ordre(self, cmd, a):
        if self.pret and cmd in CMDS:
            try:
                self.js(None, None, cmd, CMDS[cmd][0](a))
            except (ValueError, TypeError):
                pass

    def js(self, client, idc, cmd, a):
        self.n += 1
        i = str(self.n)
        t = QTimer(self)
        t.setSingleShot(True)
        t.timeout.connect(lambda: self.expire(i))
        t.start(25000)
        self.attente[i] = (client, idc, t, cmd)
        code = (
            "(async()=>{try{%s const A=%s;const r=await (async()=>{%s})();console.debug('\\x01SGR%s\\t'+JSON.stringify({ok:true,data:r}))}"
            "catch(e){console.debug('\\x01SGR%s\\t'+JSON.stringify({ok:false,erreur:String((e&&e.message)||e).slice(0,200)}))}})()"
        ) % (JS, json.dumps(a), CMDS[cmd][1], i, i)
        self.page.runJavaScript(code)

    def expire(self, i):
        e = self.attente.pop(i, None)
        if e and e[0] is not None:
            self.repond(e[0], e[1], {"ok": False, "erreur": "delai"})

    def nouveau(self):
        while self.serveur.hasPendingConnections():
            c = self.serveur.nextPendingConnection()
            c.setReadBufferSize(MAXLIGNE)
            self.clients[c] = {"buf": bytearray(), "abonne": False}
            c.readyRead.connect(lambda c=c: self.lit(c))
            c.disconnected.connect(lambda c=c: self.parti(c))

    def parti(self, c):
        if self.clients.pop(c, None) is None:
            return
        try:
            c.deleteLater()
        except RuntimeError:
            pass
        if not self.clients:
            self.ouvert = False
            self.surveille()

    def lit(self, c):
        st = self.clients.get(c)
        if st is None:
            return
        while True:
            bloc = bytes(c.read(MAXLIGNE))
            if not bloc:
                return
            st["buf"] += bloc
            while (k := st["buf"].find(b"\n")) >= 0:
                if k > MAXLIGNE:
                    return c.disconnectFromServer()
                ligne, st["buf"] = bytes(st["buf"][:k]), st["buf"][k + 1 :]
                self.commande(c, ligne)
            if len(st["buf"]) > MAXLIGNE:
                return c.disconnectFromServer()

    def envoie(self, c, d):
        if c in self.clients:
            c.write((json.dumps(d, ensure_ascii=False, separators=(",", ":")) + "\n").encode())

    def repond(self, c, idc, d):
        d = dict(d)
        d["id"] = idc
        self.envoie(c, d)

    def diffuse(self, d):
        for c, st in list(self.clients.items()):
            if st["abonne"]:
                self.envoie(c, d)

    def commande(self, c, ligne):
        try:
            m = json.loads(ligne)
            if not isinstance(m, dict) or not isinstance(m.get("cmd"), str):
                raise ValueError
        except (ValueError, RecursionError):
            return self.repond(c, None, {"ok": False, "erreur": "ligne_invalide"})
        idc, cmd = m.get("rid"), m["cmd"]
        if idc is not None and (isinstance(idc, bool) or not isinstance(idc, int)):
            idc = None
        a = {k: v for k, v in m.items() if k not in ("rid", "cmd")}
        if cmd == "ping":
            return self.repond(c, idc, {"ok": True, "data": {"pret": self.pret}})
        if cmd == "abonner":
            self.clients[c]["abonne"] = True
            return self.repond(c, idc, {"ok": True, "data": {"pret": self.pret, "connexion": self.connexion is not None}})
        if cmd == "desabonner":
            self.clients[c]["abonne"] = False
            return self.repond(c, idc, {"ok": True})
        if cmd == "presence":
            self.ouvert = a.get("ouvert") is True
            self.surveille()
            return self.repond(c, idc, {"ok": True})
        if cmd == "quitter":
            self.repond(c, idc, {"ok": True})
            return QTimer.singleShot(200, self.app.quit)
        if cmd == "connexion":
            return self.repond(c, idc, self.ouvre_connexion())
        if cmd == "reveil":
            self.veilleur(force_reveil=True)
            return self.repond(c, idc, {"ok": True})
        if cmd == "recharger":
            self.page.triggerAction(QWebEnginePage.WebAction.Reload)
            return self.repond(c, idc, {"ok": True})
        if cmd not in CMDS:
            return self.repond(c, idc, {"ok": False, "erreur": "commande_inconnue"})
        if not self.pret:
            return self.repond(c, idc, {"ok": False, "erreur": "pas_pret"})
        try:
            valide = CMDS[cmd][0](a)
        except (ValueError, TypeError):
            return self.repond(c, idc, {"ok": False, "erreur": "argument_invalide"})
        self.js(c, idc, cmd, valide)

    def ouvre_connexion(self):
        if self.connexion is not None:
            self.connexion.raise_()
            return {"ok": True, "data": "deja_ouverte"}
        from PySide6.QtWebEngineWidgets import QWebEngineView

        class PageConnexion(Page):
            def createWindow(page, typ):
                v = QWebEngineView()
                p = PageConnexion(page.profile(), page.moteur, v)
                v.setPage(p)
                v.resize(520, 760)
                v.show()
                p.windowCloseRequested.connect(v.close)
                page.moteur.fenetres.append(v)
                return p

        v = QWebEngineView()
        p = PageConnexion(self.profil, self, v)
        p.settings().setAttribute(QWebEngineSettings.WebAttribute.JavascriptCanOpenWindows, True)
        v.setPage(p)
        v.setWindowTitle("Apple Music")
        v.resize(1000, 760)
        v.load(QUrl(ACCUEIL))
        v.show()
        self.connexion = v

        def ferme(*_):
            self.connexion = None
            for f in self.fenetres:
                f.close()
            self.fenetres.clear()
            self.page.triggerAction(QWebEnginePage.WebAction.Reload)
            self.diffuse({"event": "connexion", "ouverte": False})
            self.surveille()

        v.destroyed.connect(ferme)
        v.setAttribute(Qt.WidgetAttribute.WA_DeleteOnClose, True)

        guet = QTimer(v)
        guet.setInterval(2000)

        def vu(ok):
            if ok is True and self.connexion is v:
                guet.stop()
                v.close()

        guet.timeout.connect(lambda: p.runJavaScript("(function(){try{return !!MusicKit.getInstance().isAuthorized}catch(e){return false}})()", 0, vu))
        guet.start()
        self.diffuse({"event": "connexion", "ouverte": True})
        self.surveille()
        return {"ok": True, "data": "ouverte"}


SUB = "_platform_specific/linux_x64/libwidevinecdm.so"
CDM_SYSTEM = (
    "/opt/google/chrome/WidevineCdm",
    "/opt/google/chrome-beta/WidevineCdm",
    "/usr/lib/chromium/WidevineCdm",
    "/usr/lib64/chromium/WidevineCdm",
    "/usr/lib/chromium-browser/WidevineCdm",
    "/opt/chromium/WidevineCdm",
    "/opt/brave.com/brave/WidevineCdm",
    "/opt/brave-bin/WidevineCdm",
    "/opt/vivaldi/WidevineCdm",
)
CDM_USER = ("~/.config/google-chrome/WidevineCdm/*", "~/.config/chromium/WidevineCdm/*", "~/.config/BraveSoftware/Brave-Browser/WidevineCdm/*", "~/.config/vivaldi/WidevineCdm/*")


def cdm_version(path):
    return [int(x) for x in re.findall(r"\d+", path.split("WidevineCdm/")[-1].split("/")[0])]


def cdm_valide(lib):
    try:
        st = os.stat(lib)
        if not stat.S_ISREG(st.st_mode) or not 1 << 20 <= st.st_size <= 200 << 20:
            return False
        with open(lib, "rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def cdm_trouve(env=None, system=CDM_SYSTEM, user=CDM_USER):
    env = os.environ if env is None else env
    given = env.get("SILLAGE_WIDEVINE", "")
    if given:
        lib = given if given.endswith(".so") else os.path.join(given, SUB)
        return lib if cdm_valide(lib) else ""
    for base in system:
        lib = os.path.join(base, SUB)
        if cdm_valide(lib):
            return lib
    found = [os.path.join(r, SUB) for m in user for r in glob.glob(os.path.expanduser(m))]
    found = sorted((p for p in found if cdm_valide(p)), key=cdm_version)
    return found[-1] if found else ""


def cdm_choisi(valeur):
    """The module given by --cdm or SILLAGE_WIDEVINE, else a system one; "" when unusable."""
    lib = cdm_trouve({"SILLAGE_WIDEVINE": valeur} if valeur else {})
    if valeur and not lib:
        print("sillage: no Widevine library at " + valeur, file=sys.stderr, flush=True)
    if any(c.isspace() for c in lib):
        # Chromium flags are split on spaces.
        print("sillage: Widevine path with a space is not supported: " + lib, file=sys.stderr, flush=True)
        return ""
    return lib


VITRINE = {c: "fr" for c in ("gp", "mq", "gf", "re", "yt", "pm", "bl", "mf", "nc", "pf", "wf", "tf")}


def pays_auto(env=None, localtime="/etc/localtime", table="/usr/share/zoneinfo/zone.tab"):
    env = os.environ if env is None else env
    zone = env.get("TZ", "").lstrip(":")
    if not zone:
        cible = os.path.realpath(localtime)
        zone = cible.split("/zoneinfo/", 1)[1] if "/zoneinfo/" in cible else ""
    zone = zone.removeprefix("posix/").removeprefix("right/")
    if zone:
        try:
            with open(table, encoding="utf-8") as f:
                for ligne in f:
                    c = ligne.rstrip("\n").split("\t")
                    if not ligne.startswith("#") and len(c) >= 3 and c[2] == zone and re.fullmatch(r"[A-Z]{2}", c[0]):
                        return VITRINE.get(c[0].lower(), c[0].lower())
        except OSError:
            pass
    for v in ("LC_ALL", "LC_MESSAGES", "LANG"):
        m = re.match(r"^[a-z]{2,3}_([A-Z]{2})\b", env.get(v, ""))
        if m:
            return VITRINE.get(m.group(1).lower(), m.group(1).lower())
    return "us"


def dossier_prive(chemin):
    os.makedirs(chemin, mode=0o700, exist_ok=True)
    st = os.lstat(chemin)
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid():
        sys.exit("folder refused (link or other owner): " + chemin)
    if st.st_mode & 0o077:
        os.chmod(chemin, 0o700)


def options(argv=None):
    ap = argparse.ArgumentParser(description="Sillage engine: Apple's web player behind a private Unix socket.")
    data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    ap.add_argument("--cdm", default=os.environ.get("SILLAGE_WIDEVINE", ""), help="Widevine library or folder (default: SILLAGE_WIDEVINE, else a browser's)")
    ap.add_argument("--profile", "--profil", dest="profil", default=os.path.join(data, "sillage", "profile"), help="browser profile folder, holds the Apple session")
    ap.add_argument("--run", default=os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "", "sillage"), help="folder of the socket")
    ap.add_argument("--country", "--pays", dest="pays", default="", help="storefront country; empty: from the time zone")
    ap.add_argument("--mute", "--muet", dest="muet", action="store_true", help="tests: no sound")
    ap.add_argument("--inactivite", type=int, default=600, help="idle seconds, window closed, before exit")
    ap.add_argument("--sans-mpris", action="store_true", help="do not announce a media player (MPRIS)")
    ap.add_argument("--flags", default="", help="extra Chromium flags (tests)")
    ap.add_argument("--leger", type=int, default=1, help="1: page without images or WebGL (tests: 0)")
    return ap.parse_args(argv)


def main():
    global args, PRISE, ACCUEIL
    args = options()
    os.umask(0o077)
    if not os.path.isabs(args.run) or args.run == "/sillage":
        sys.exit("XDG_RUNTIME_DIR is not set")
    pays = re.sub("[^a-z]", "", args.pays.lower())[:2] or pays_auto()
    ACCUEIL = "https://music.apple.com/%s/browse" % pays
    dossier_prive(args.run)
    dossier_prive(args.profil)
    PRISE = os.path.join(args.run, "apple.sock")
    if os.path.lexists(PRISE):
        t = socket.socket(socket.AF_UNIX)
        try:
            t.settimeout(1)
            t.connect(PRISE)
            print("deja", flush=True)
            sys.exit(0)
        except OSError:
            os.unlink(PRISE)
        finally:
            t.close()
    flags = [
        "--disable-logging",
        "--log-level=3",
        "--autoplay-policy=no-user-gesture-required",
        "--disable-features=HardwareMediaKeyHandling,MediaSessionService",
        "--disable-background-networking",
        "--disable-breakpad",
        "--disable-sync",
        "--renderer-process-limit=1",
    ]
    args.cdm = cdm_choisi(args.cdm)
    if args.cdm:
        flags.append("--widevine-path=" + args.cdm)
    if args.muet:
        flags += ["--mute-audio", "--disable-audio-output"]
    if args.flags:
        flags += args.flags.split()
    os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = " ".join(flags)
    os.environ["QT_LOGGING_RULES"] = "*=false"

    QCoreApplication.setAttribute(Qt.ApplicationAttribute.AA_ShareOpenGLContexts)
    app = QApplication([sys.argv[0]])
    app.setQuitOnLastWindowClosed(False)
    m = Moteur(app)
    for sg in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sg, lambda *_: app.quit())
    t = QTimer()
    t.start(500)
    t.timeout.connect(lambda: None)
    code = app.exec()
    del m
    try:
        os.unlink(PRISE)
    except OSError:
        pass
    sys.exit(code)


if __name__ == "__main__":
    main()
