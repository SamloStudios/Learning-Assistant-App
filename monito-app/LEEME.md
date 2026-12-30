# Monito de estudio: app para Debian 13 con Xfce

El script `pc-estudio` ya lo instala: sigue el LEEME de esa carpeta. Los pasos de abajo son para instalarlo por separado; sin `pc-estudio`, los descansos no abren YouTube.

## Instalar

En la cuenta con permisos de administrador, dentro de esta carpeta:

    sudo bash instalar.sh --instalar --alumno CUENTA_ALUMNO --maestro CUENTA_MAESTRO
    sudo monito-clave
    sudo bash instalar.sh --verificar

`monito-clave` pide la clave de la API y la guarda donde la cuenta del alumno no puede leerla. No la pegues en un chat. Sin clave, el monito funciona con sus frases fijas.

En la cuenta de la API conviene usar crédito prepagado sin recarga automática. Así el tope de 5 dólares al mes queda puesto en dos lugares.

Para quitarlo: `sudo bash instalar.sh --quitar`. Con `--todo` también borra los datos del alumno y la clave.

## Qué hace

- Se abre solo al entrar a la cuenta del alumno y flota sobre las ventanas. Se arrastra, se oculta en una pestaña del borde y con un clic abre la app.
- «Mostrar mi progreso» captura solo la ventana que está al frente, la envía a la IA y actualiza el avance.
- Lee la tarea de la página abierta en Brave y sus documentos PDF, DOCX u ODT.
- En el aula de Prepa en Línea (Moodle) reconoce tareas, foros y documentos. No lee el nombre del alumno, sus calificaciones, sus entregas ni los mensajes de otros.
- Durante una meta, si el alumno pasa un minuto en un sitio que distrae, le recuerda la meta. Avisa cada 4 minutos como mucho y 4 veces por meta, y el alumno puede contestar «Sí me sirve». Para decidirlo, la IA recibe el nombre del sitio, el título de la página, la tarea y la meta. Los sitios no se guardan en la PC ni se muestran al maestro. Sin clave de la IA no hay recordatorio.
- YouTube se abre en un descanso solo después de 8 minutos de trabajo y de mostrar una meta. Avisa un minuto antes de terminar, guarda los videos abiertos con el segundo donde iban y los abre en el siguiente descanso o tiempo libre. Si en el Panel del maestro YouTube está abierto siempre, el descanso no abre ni cierra nada.
- Los enlaces que el alumno toca dentro de `sep.gob.mx` se abren por 2 horas.
- Plan de la actividad: resume las instrucciones por secciones (lo que se entrega, lo obligatorio, lo que hay que cuidar y lo que es de apoyo), ordena las metas, las numera y calcula los minutos de cada una. La flechita debajo del resumen muestra el texto original que leyó la IA.
- Situación de aprendizaje: si está en la misma página, se envía a la IA como contexto. Si está en otra página del curso, basta con abrirla en Brave.
- «Dame una pista» está a la vista durante toda la meta, también en el menú del monito flotante.
- Barra de la actividad: arriba al centro, sobre todas las ventanas. Muestra las metas cumplidas y alterna con el tiempo que queda. Los clics la atraviesan y se aclara al acercar el mouse. Se apaga en Ajustes y no se dibuja mientras la app está al frente.
- Consejo por inactividad: tras 3 minutos sin teclado ni mouse en OnlyOffice, toma una sola captura de esa ventana y la envía a la IA. No hay otra hasta que el alumno se mueva, ni después de 5 minutos quieto. Son 3 por meta como máximo. Se apaga en Ajustes.
- Puntos: 5 por cada minuto estimado de la meta cumplida, no del tiempo que tardó.
- Ajustes del alumno: colores (incluye modo oscuro), letra, tamaño del texto, fondo del personaje o una imagen propia.
- La primera vez que cada alumno usa la app sale un aviso con lo que ve el monito y lo que se envía a la IA. Después queda en Ajustes.
- Bandeja de actividades: cada tarea o cuestionario del aula que se abre queda anotado con su dirección, su fecha de cierre y las metas cumplidas. Desde ahí se retoma donde se quedó o se abre en el aula. Se puede cambiar de actividad a media meta: la meta queda en pausa con su tiempo y lo escrito, sin romper la racha. Las capturas de esa meta no se guardan.
- En los cuestionarios solo lee la página de inicio. No lee, captura ni contesta las preguntas de un intento. Da consejos de estrategia para prepararlos.
- Para cerrar una tarea, el monito compara el trabajo completo (documento o capturas) con las instrucciones y la rúbrica. Si falta algo, lo convierte en metas. Un cuestionario se cierra cuando el aula muestra el intento terminado. Sin clave de la IA no se pueden cerrar tareas.
- Tiempo libre: cada actividad terminada da 1 hora, que se usa o se acumula, con 4 horas seguidas como máximo. La misma actividad no cuenta dos veces y una tarea debe tener al menos una meta cumplida. Un cuestionario cuenta cuando el aula muestra un intento terminado; la insignia «Hecho» no basta. La regla se cambia en el Panel del maestro de `pc-estudio`.
- Si una actividad no aparece, la bandeja dice si Brave está conectado y cuál fue la última página del aula que vio. «Anotar la que tengo abierta en Brave» la agrega a mano.
- En la cuenta del maestro, el mismo programa muestra el seguimiento del alumno: avance, actividades y tope de gasto. El bloqueo de páginas y la regla del tiempo libre están en otro programa, el Panel del maestro, y hay un botón para abrirlo.

## Datos para el script pc-estudio

| Dato | Valor |
|---|---|
| Extensión | `fgccpknfdfamnllggpifaifaaihcjlen` |
| Actualización | `file:///opt/monito/extension.xml` |
| Programa nativo permitido | `mx.monito.puente` |
| Servicio | `monito.service` |

`fuente/` tiene el código de la página, la extensión, su llave y las pruebas. No se copia a la PC del alumno.
