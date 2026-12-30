# Pruebas del servicio por el socket, con cuentas distintas
import time, os, base64, io, json, subprocess, zipfile

D = "/srv/deb"
PY = ('import socket,sys\ns=socket.socket(socket.AF_UNIX);s.connect("/run/monito/app.sock")\n'
      's.sendall(sys.stdin.buffer.read()+b"\\n")\nsys.stdout.write(s.makefile().read())')


def q(u, d):
    r = subprocess.run(["chroot", f"--userspec={u}", D, "python3", "-c", PY], input=json.dumps(d).encode(), capture_output=True, timeout=20)
    return json.loads(r.stdout.decode().strip().split("\n")[-1])


def doc(ruta, xml):
    z = io.BytesIO()
    with zipfile.ZipFile(z, "w") as w:
        w.writestr(ruta, xml)
    return z.getvalue()


def ext(nombre, datos):
    return q("alumno", {"op": "extraer", "nombre": nombre, "b64": base64.b64encode(datos).decode()})


mal = 0


def ok(t, c, x=""):
    global mal
    mal += not c
    print("ok   " if c else "FALLA", t, "" if c else x)


r = q("alumno", {"op": "hola"})
ok("hola alumno", r["ok"] and r["rol"] == "alumno", r)
g0 = r["gasto"]
ok("otra cuenta no entra", q("nobody", {"op": "hola"}).get("code") == "sin_permiso")
ok("alumno no cambia el tope", not q("alumno", {"op": "tope", "tope": 50})["ok"])
ok("alumno no da órdenes", not q("alumno", {"op": "orden", "orden": {"tipo": "borrar"}})["ok"])
r = q("alumno", {"op": "ia", "modelo": "claude-haiku-5-5", "texto": "hola"})
ok("IA Haiku y gasto real", r["ok"] and abs(r["gasto"] - g0 - 0.00025) < 1e-6, r)
r = q("alumno", {"op": "ia", "modelo": "claude-sonnet-5-6", "esfuerzo": "medium", "texto": "hola"})
ok("IA Sonnet", r["ok"], r)
ok("otro modelo no", not q("alumno", {"op": "ia", "modelo": "claude-opus-5-6", "texto": "x"})["ok"])
q("maestro", {"op": "tope", "tope": 0.02})
ok("el tope corta Sonnet", q("alumno", {"op": "ia", "modelo": "claude-sonnet-5-6", "texto": "x"}).get("code") == "tope")
q("maestro", {"op": "tope", "tope": 5})
W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
r = ext("a.docx", doc("word/document.xml", f"<w:document {W}><w:body><w:p><w:r><w:t>Actividad </w:t></w:r><w:r><w:t>integradora</w:t></w:r></w:p><w:tbl><w:tr><w:tc><w:p><w:r><w:t>Criterio</w:t></w:r></w:p></w:tc></w:tr></w:tbl></w:body></w:document>"))
ok("docx", r.get("texto") == "Actividad integradora\nCriterio", r)
r = ext("a.odt", doc("content.xml", '<o xmlns:t="u"><t:h>Título</t:h><t:p>Hola <t:span>mundo</t:span> fin</t:p></o>'))
ok("odt", r.get("texto") == "Título\nHola mundo fin", r)
r = ext("g.pdf", open("/tmp/guia.pdf", "rb").read())
ok("pdf", "cuadro comparativo" in r.get("texto", ""), r)
r = ext("x", b"PK\3\4basura")
ok("documento dañado", r.get("code") == "documento", r)
ok("descanso sin haber trabajado no abre sitios", q("alumno", {"op": "descanso", "minutos": 5}).get("code") == "descanso")
ok("descanso de 60 no", not q("alumno", {"op": "descanso", "minutos": 60})["ok"])
ok("enlace fuera del portal no", q("alumno", {"op": "enlace", "url": "https://x.com", "origen": "https://malo.com/sep.gob.mx"}).get("code") == "enlace")
ok("dominio parecido no", q("alumno", {"op": "enlace", "url": "https://x.com", "origen": "https://nosep.gob.mx/"}).get("code") == "enlace")
ok("petición rara", q("alumno", [1]).get("code") == "invalid_request")
import json as J
P, E, AJ = D + "/var/lib/monito/alumno/premio.json", D + "/var/lib/monito/alumno/estado.json", "/tmp/ajuste.json"
[os.unlink(f) for f in (P, AJ) if os.path.exists(f)]
antes = open(E).read() if os.path.exists(E) else None
q("alumno", {"op": "guardar", "estado": {"S": {"v": 1, "n": 0}}})
ok("sin metas no hay premio", q("alumno", {"op": "terminada", "act": "a"}).get("code") == "terminada")
ok("sin saldo no hay tiempo libre", q("alumno", {"op": "libre"}).get("code") == "libre")
q("alumno", {"op": "guardar", "estado": {"S": {"v": 1, "n": 3}}})
ok("una actividad da 1 hora", q("alumno", {"op": "terminada", "act": "a"})["premio"]["saldo"] == 60)
ok("la misma no cuenta dos veces", q("alumno", {"op": "terminada", "act": "a"})["premio"]["saldo"] == 60)
ok("se acumulan", q("alumno", {"op": "terminada", "act": "b"})["premio"]["saldo"] == 120)
r = q("alumno", {"op": "libre"})
ok("se usa el saldo", r["ok"] and r["premio"]["saldo"] == 0 and 7190 < r["hasta"] - time.time() <= 7200, r)
ok("durante el tiempo libre todo se permite", q("alumno", {"op": "permitido", "url": "https://x.com"})["permitido"])
ok("lo que sobra vuelve", q("alumno", {"op": "fin_libre"})["premio"]["saldo"] == 119)
ok("al terminar se cierra", not q("alumno", {"op": "permitido", "url": "https://x.com"})["permitido"])
[q("alumno", {"op": "terminada", "act": x}) for x in "cde"]
r = q("alumno", {"op": "libre"})
ok("nunca más de 4 horas seguidas", r["premio"]["saldo"] == 59 and r["hasta"] - time.time() <= 14400, r)
q("alumno", {"op": "fin_libre"})
J.dump({"actividades": 2, "minutos": 30}, open(AJ, "w"))
a, b = [q("alumno", {"op": "terminada", "act": x})["premio"] for x in "fg"]
ok("respeta la regla del panel", (a["cuenta"], a["saldo"], b["cuenta"], b["saldo"]) == (1, 298, 0, 328), [a, b])
J.dump({"actividades": 0, "minutos": 30}, open(AJ, "w"))
ok("apagado no abre", not q("alumno", {"op": "libre"})["ok"] and q("alumno", {"op": "premio"})["premio"]["saldo"] == 328)
os.unlink(AJ)
q("alumno", {"op": "libre"})
time.sleep(max(0, 46 - (time.time() - os.path.getmtime("/tmp/serv.log"))) if os.path.getsize("/tmp/serv.log") else 0)
z = __import__("socket").socket(1); z.connect(D + "/run/pc-estudio/sitios.sock"); z.sendall(b'{"op":"fin_libre"}\n'); z.recv(99)
p = q("alumno", {"op": "premio"})["premio"]
ok("si el maestro lo corta, vuelve al saldo", p["hasta"] == 0 and 326 <= p["saldo"] < 328, p)
os.unlink(P)
if antes: open(E, "w").write(antes)
q("alumno", {"op": "ordenes"})
q("maestro", {"op": "orden", "orden": {"tipo": "atendidas"}})
a, b = q("alumno", {"op": "ordenes"})["ordenes"], q("alumno", {"op": "ordenes"})["ordenes"]
ok("las órdenes llegan una vez", len(a) == 1 and b == [], [a, b])
for f in ["/etc/monito/clave", "/var/lib/monito/gasto.json", "/etc/monito/config.json"]:
    ok("alumno no lee " + f, subprocess.run(["chroot", "--userspec=alumno", D, "cat", f], capture_output=True).returncode != 0)
print("fallas", mal)
