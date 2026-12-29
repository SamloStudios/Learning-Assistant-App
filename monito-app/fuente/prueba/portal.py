"""Portal inventado, solo para probar la lectura. No imita la página real."""
import http.server, ssl
from pathlib import Path
A = Path("/tmp/portal")
T = """<!doctype html><meta charset=utf-8><title>Actividad integradora 3</title><nav>Inicio Mensajes Salir</nav><main><h1>Actividad integradora 3. La célula</h1>
<h2>Instrucciones</h2><p>Lee el documento con las indicaciones y elabora en un procesador de textos una comparación entre célula animal y célula vegetal. Incluye tres diferencias, un esquema propio y una conclusión de cinco líneas. Cuida la ortografía y cita tus fuentes.</p>
<p>Fecha de entrega: 12 de enero. Criterios de evaluación: contenido, esquema y conclusión.</p>
<p><a href="/doc/instrucciones.pdf">Instrucciones de la actividad (PDF)</a></p><p><a id=e href="https://biblioteca.ejemplo.org/celula">Lectura de apoyo</a></p></main>"""
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        h = self.headers.get("Host", "")
        if self.path.endswith(".pdf"):
            b, t = (A / "i.pdf").read_bytes(), "application/pdf"
        elif "sep.gob.mx" in h:
            b, t = T.encode(), "text/html"
        else:
            b, t = ("<meta charset=utf-8><title>" + h + "</title><h1>Sitio " + h + "</h1>").encode(), "text/html"
        self.send_response(200); self.send_header("Content-Type", t); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
s = http.server.ThreadingHTTPServer(("127.0.0.1", 9443), H)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(A / "c.pem", A / "k.pem")
s.socket = c.wrap_socket(s.socket, server_side=True); s.serve_forever()
