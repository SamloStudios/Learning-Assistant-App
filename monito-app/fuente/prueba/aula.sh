# Abre cada variante de página del aula y muestra lo que quedó en la agenda
cd /home/user/app/prueba; P=${1:-pC1}; shift
U='https://g01.prepaenlinea.sep.gob.mx/c1/mod/assign/view.php?id='
for n in "$@"; do bash brave.sh --user-data-dir=/home/alumno/$P "$U$n"; sleep ${ESPERA:-16}; echo "== $n"; bash ver.sh; done
