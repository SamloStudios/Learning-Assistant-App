"""Portal inventado, solo para probar la lectura. No imita la página real."""
import http.server, ssl
from pathlib import Path
A = Path("/tmp/portal")
T = """<!doctype html><meta charset=utf-8><title>Actividad integradora 3</title><nav>Inicio Mensajes Salir</nav><main><h1>Actividad integradora 3. La célula</h1>
<h2>Instrucciones</h2><p>Lee el documento con las indicaciones y elabora en un procesador de textos una comparación entre célula animal y célula vegetal. Incluye tres diferencias, un esquema propio y una conclusión de cinco líneas. Cuida la ortografía y cita tus fuentes.</p>
<p>Fecha de entrega: 12 de enero. Criterios de evaluación: contenido, esquema y conclusión.</p>
<p><a href="/doc/instrucciones.pdf">Instrucciones de la actividad (PDF)</a></p><p><a id=e href="https://biblioteca.ejemplo.org/celula">Lectura de apoyo</a></p></main>"""
MOODLE = """<!doctype html><meta charset=utf-8><title>Actividad integradora 1. La célula | Aula</title><body id="page-mod-assign-view"><nav>NOMBRE_DEL_ALUMNO</nav><header id="page-header"><h1>Actividad integradora 1. La célula</h1></header>
<section id="region-main"><div role="main"><div data-region="activity-dates">Cierre: domingo, 11 de enero de 2027, 23:59</div><div class="activity-description" id="intro"><p>Compara la célula animal y la vegetal en una cuartilla. Investiga en dos fuentes.</p>
<p><a href="/c1/mod/resource/view.php?id=20">Instrucciones completas<span class="accesshide"> Archivo</span></a></p><p><a href="/c1/mod/url/view.php?id=30">Lectura de apoyo</a></p></div>
<div class="submissionstatustable"><table><tr><th>Estatus</th><td>Enviado por NOMBRE_DEL_ALUMNO</td></tr></table></div></div></section>"""
INCRUSTADO = '<!doctype html><body id="page-mod-resource-view"><div role="main"><object data="https://g01.prepaenlinea.sep.gob.mx/c1/pluginfile.php/7/mod_resource/content/1/i.pdf"></object></div>'

QUIZ = """<!doctype html><meta charset=utf-8><title>Submódulo 1 G1: Cuestionario formativo 1 | SEP</title><body id="page-mod-quiz-view"><header id="page-header"><h1>Submódulo 1</h1></header><section id="region-main"><div role="main"><div data-region="completion-info">Hecho: Por hacer:</div><div data-region="activity-dates">Cierra: domingo, 17 de enero de 2027, 23:59</div><div class="activity-description" id="intro"><h2>Cuestionario formativo 1</h2><p>Propósito formativo: reconocer los usos de la cultura digital en la vida diaria y sus riesgos.</p></div><p>Método de calificación: Calificación más alta</p>%s</div></section>"""
INTENTO = "<!doctype html><meta charset=utf-8><title>Cuestionario formativo 1 (página 1 de 3)</title><body id=page-mod-quiz-attempt><div role=main><div class=que><h1>PREGUNTA_SECRETA</h1></div></div>"


def _wav():  # un minuto de silencio, para que la página tenga un reproductor de verdad
    import base64, struct
    n = 3000 * 60
    return base64.b64encode(b"RIFF" + struct.pack("<I", 36 + n) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 1, 1, 3000, 3000, 1, 8) + b"data" + struct.pack("<I", n) + b"\x80" * n).decode()


VIDEO = "<meta charset=utf-8><title>Video - YouTube</title><video class=html5-main-video src='data:audio/wav;base64," + _wav() + "' onloadedmetadata='this.currentTime=42'></video>"


class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        h = self.headers.get("Host", "")
        if self.path.endswith(".pdf"):
            b, t = (A / "i.pdf").read_bytes(), "application/pdf"
        elif "/cuelga" in self.path:  # nunca contesta
            import time; time.sleep(600); return
        elif "/assign/" in self.path and "id=90" in self.path:  # variantes: 901 marco bloqueado, 902 marco que cuelga, 903 imagen que cuelga
            n = self.path.split("id=")[1][:3]
            extra = {"901": '<iframe src="https://bloqueado.ejemplo.org/x"></iframe>', "902": '<iframe src="https://g01.prepaenlinea.sep.gob.mx/cuelga"></iframe>', "903": '<img src="https://g01.prepaenlinea.sep.gob.mx/cuelga">', "904": "", "905": ""}[n]
            M = MOODLE
            if n == "904":  # instrucciones fuera de la región principal
                M = M.replace('<section id="region-main"><div role="main">', "").replace('<div class="submissionstatustable">', '<section id="region-main"><div role="main"><div class="submissionstatustable">')
            if n == "905":  # página que no deja reconocer su plantilla
                M = "<!doctype html><meta charset=utf-8><title>Submódulo 1 G1: Actividad rara | SEP</title><body><p>Hola</p></section>"
            b, t = M.replace("</section>", extra + "</section>").replace("integradora 1.", "integradora " + n + ".").encode(), "text/html"
        elif self.path.startswith("/c1/mod/url"):  # Moodle manda los enlaces externos por una página suya
            self.send_response(303); self.send_header("Location", "https://revista.ejemplo.org/celula"); self.send_header("Content-Length", "0"); self.end_headers(); return
        elif "/quiz/attempt" in self.path:
            b, t = INTENTO.encode(), "text/html"
        elif "id=2682" in self.path:
            b, t = (QUIZ % "").replace("page-mod-quiz-view", "page-mod-quiz-inicio").replace("formativo 1", "formativo 3").encode(), "text/html"
        elif "/quiz/" in self.path:
            b, t = (QUIZ % ("<h3>Sus intentos</h3><div>Estado: Terminado</div>" if Path("/tmp/hecho").exists() else "")).encode(), "text/html"
        elif self.path.startswith("/c1/"):
            b, t = (INCRUSTADO if "resource" in self.path else MOODLE).encode(), "text/html"
        elif "youtube.com" in h and self.path.startswith("/watch"):
            b, t = VIDEO.encode(), "text/html"
        elif "sep.gob.mx" in h:
            b, t = T.encode(), "text/html"
        else:
            b, t = ("<meta charset=utf-8><title>" + h + "</title><h1>Sitio " + h + "</h1>").encode(), "text/html"
        self.send_response(200); self.send_header("Content-Type", t); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
s = http.server.ThreadingHTTPServer(("127.0.0.1", 9443), H)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(A / "c.pem", A / "k.pem")
s.socket = c.wrap_socket(s.socket, server_side=True); s.serve_forever()
