python3 -c "
import json;S=json.load(open('/srv/deb/var/lib/monito/alumno/estado.json'))['S'];print(S['fase'],S['frase'],'| act',S['act'],[(a['titulo'],a['estado'],a['n'],bool(a['cierra'])) for a in S['agenda']])"; cat /srv/deb/var/lib/monito/alumno/premio.json 2>/dev/null
