#!/usr/bin/python3 -I
"""Puente entre la extensión de Brave (mensajes nativos por stdin/stdout) y el servicio."""
import json, os, socket, struct, sys, threading, time

RUTA = os.environ.get("MONITO_SOCKET", "/run/monito/app.sock")
sal = threading.Lock()


def a_brave(d):
    b = json.dumps(d).encode()
    if len(b) > 1_000_000:  # límite de Brave por mensaje
        b = json.dumps({"id": d.get("id"), "ok": False, "error": "Respuesta demasiado grande"}).encode()
    with sal:
        sys.stdout.buffer.write(struct.pack("=I", len(b)) + b)
        sys.stdout.buffer.flush()


def pregunta(m):
    ident = m.pop("id", None)
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(60)
            s.connect(RUTA)
            s.sendall((json.dumps(m) + "\n").encode())
            r = json.loads(s.makefile().readline())
    except (OSError, ValueError):
        r = {"ok": False, "error": "El servicio del monito no responde"}
    a_brave({"id": ident, **r})


def escucha():
    while True:
        try:
            with socket.socket(socket.AF_UNIX) as s:
                s.connect(RUTA)
                s.sendall(b'{"op":"escucha","como":"ext"}\n')
                for linea in s.makefile():
                    a_brave(json.loads(linea))
        except (OSError, ValueError):
            pass
        time.sleep(3)


threading.Thread(target=escucha, daemon=True).start()
while True:
    n = sys.stdin.buffer.read(4)
    if len(n) < 4:
        os._exit(0)
    m = json.loads(sys.stdin.buffer.read(struct.unpack("=I", n)[0]))
    if m.get("op") in ("a_app", "permitido", "enlace", "extraer"):
        threading.Thread(target=pregunta, args=(m,), daemon=True).start()
