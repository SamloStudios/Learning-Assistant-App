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
- YouTube se abre en un descanso solo después de 8 minutos de trabajo y de mostrar una meta. Al terminar se cierra.
- Los enlaces que el alumno toca dentro de `sep.gob.mx` se abren por 2 horas.
- En la cuenta del maestro, el mismo programa muestra la vista del maestro.

## Datos para el script pc-estudio

| Dato | Valor |
|---|---|
| Extensión | `fgccpknfdfamnllggpifaifaaihcjlen` |
| Actualización | `file:///opt/monito/extension.xml` |
| Programa nativo permitido | `mx.monito.puente` |
| Servicio | `monito.service` |

`fuente/` tiene el código de la página, la extensión, su llave y las pruebas. No se copia a la PC del alumno.
