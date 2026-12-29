# pon.py trabajo|resultado : deja al alumno de prueba en ese paso
import json, sys, time
f = '/srv/deb/var/lib/monito/alumno/estado.json'
e = json.load(open(f)); S = e['S']; t = int(time.time() * 1000)
S.update(fase=sys.argv[1], frase='', cara='feliz')
if sys.argv[1] == 'trabajo': S.update(fin=t + 14 * 60000, desde=t, prog=[])
else: S['log'][0]['f'] = t
json.dump(e, open(f, 'w'))
json.dump({"fin": 0, "f": 0}, open('/srv/deb/var/lib/monito/alumno/descanso.json', 'w'))
