"""Control de sitios simulado, con el protocolo acordado con pc-estudio."""
import json, os, socket, time

p = "/srv/deb/run/pc-estudio/sitios.sock"
os.makedirs(os.path.dirname(p), exist_ok=True)
if os.path.exists(p):
    os.unlink(p)
s = socket.socket(socket.AF_UNIX)
s.bind(p)
os.chmod(p, 0o666)
s.listen()
fin, extra, libre = 0, set(), 0
AJUSTE = "/tmp/ajuste.json"  # regla del tiempo libre, para cambiarla en las pruebas
P = "/srv/deb/etc/brave/policies/managed/monito-prueba.json"


def politica():
    """Reescribe la lista permitida, como hará el script real."""
    from urllib.parse import urlsplit
    ok = ["sep.gob.mx", "127.0.0.1", "juegos.ejemplo.org", "chrome-extension://*"] + [urlsplit(u).hostname for u in extra]
    if time.time() < libre:
        ok = ["*"]
    if time.time() < fin:
        ok.append("youtube.com")
    os.makedirs(os.path.dirname(P), exist_ok=True)
    ident = "fgccpknfdfamnllggpifaifaaihcjlen"
    t = json.dumps({"URLBlocklist": ["*"], "URLAllowlist": ok, "ExtensionInstallBlocklist": ["*"],
                    "ExtensionInstallForcelist": [ident + ";file:///opt/monito/extension.xml"],
                    "NativeMessagingBlocklist": ["*"], "NativeMessagingAllowlist": ["mx.monito.puente"],
                    "NewTabPageLocation": "http://127.0.0.1:8765/inicio.html", "DeveloperToolsAvailability": 2})
    with open(P + ".t", "w") as f:
        f.write(t)
    os.replace(P + ".t", P)


politica()
while True:
    c, _ = s.accept()
    d = json.loads(c.makefile().readline())
    o, r = d["op"], {"ok": True}
    if o == "descanso":
        fin = r["hasta"] = time.time() + d["minutos"] * 60
    if o == "fin_descanso":
        fin = 0
    if o == "enlace":
        extra.add(d["url"])
        r["hasta"] = time.time() + 7200
    aj = json.load(open(AJUSTE)) if os.path.exists(AJUSTE) else {"actividades": 1, "minutos": 60}
    if o == "libre":
        if aj["actividades"] and 1 <= d["minutos"] <= 240:
            libre = r["hasta"] = time.time() + d["minutos"] * 60
        else:
            r = {"ok": False, "error": "El tiempo libre está apagado"}
    if o == "fin_libre":
        libre = 0
    if o == "estado":
        r.update(modo="libre" if time.time() < libre else "abierto", tiempo_libre=aj, hasta_libre=libre if time.time() < libre else 0)
    if o in ("descanso", "fin_descanso", "enlace", "libre", "fin_libre"):
        politica()
    if o == "permitido":
        u = d["url"]
        r["permitido"] = time.time() < libre or "sep.gob.mx" in u or "127.0.0.1" in u or u in extra or (time.time() < fin and "youtube" in u)
    with open("/tmp/sitios.log", "a") as f:
        f.write(json.dumps([d, r]) + "\n")
    c.sendall((json.dumps(r) + "\n").encode())
    c.close()
