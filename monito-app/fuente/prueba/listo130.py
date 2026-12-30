# Deja al alumno de prueba a media meta, con su plan. listo130.py [segundos que quedan]
import json, sys, time
t = int(time.time() * 1000); q = int(sys.argv[1]) if len(sys.argv) > 1 else 1500
u = "https://g01.prepaenlinea.sep.gob.mx/c1/mod/assign/view.php?id=700"
metas = ["Anotar cinco partes de cada célula", "Armar el cuadro comparativo", "Citar las fuentes", "Revisar y entregar"]
T = {"titulo": "Actividad integradora 2. La célula", "pregunta": "Elabora un cuadro.", "rubrica": "", "metas": metas, "tiempos": dict(zip(metas, [15, 25, 10, 10])), "pistas": ["p"], "tips": ["t"], "auto": [],
     "plan": {"situacion": "", "resumen": "Vas a comparar dos células.", "entrega": [], "obligatorio": ["El cuadro"], "cuida": [], "opcional": []}}
ident = "g01.prepaenlinea.sep.gob.mx/c1/mod/assign/view.php?id=700"
S = {"v": 1, "nombre": "Didacta", "enterado": True, "tarea": T, "act": ident, "fase": "trabajo", "meta": metas[1], "min": 25, "fin": t + q * 1000, "hechas": [metas[0]], "n": 1, "puntos": 75, "frase": "Vamos con el cuadro.",
     "agenda": [{"id": ident, "url": u, "titulo": T["titulo"], "estado": "curso", "cierra": 0, "f": t, "min": 12, "n": 1, "tarea": T, "hechas": [metas[0]], "propias": {}}],
     "log": [{"f": t, "e": "si", "min": 15, "real": 12, "meta": metas[0], "ay": 0, "pn": 0}]}
json.dump({"S": S, "img": {}, "visto": t}, open("/srv/deb/var/lib/monito/alumno/estado.json", "w"))
