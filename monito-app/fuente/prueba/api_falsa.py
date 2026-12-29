"""API de Claude simulada: contesta con el mismo formato de eventos que la real."""
import base64, json, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_POST(self):
        b = json.loads(self.rfile.read(int(self.headers["content-length"])))
        partes = b["messages"][0]["content"]
        with open("/tmp/pedidos.jsonl", "a") as f:
            f.write(json.dumps({**{k: v for k, v in b.items() if k != "messages"}, "partes": [c if c["type"] == "text" else {"imagen": len(c["source"]["data"])} for c in partes]}) + "\n")
        for c in partes:
            if c["type"] == "image":
                open("/tmp/enviada.jpg", "wb").write(base64.b64decode(c["source"]["data"])); time.sleep(3)
        t = [c["text"] for c in partes if c["type"] == "text"][0]
        if "a media meta" in t:
            r = {"avance": 40, "claro": True, "mensaje": "Ya veo tu introducción sobre las causas. ¿Qué ejemplo pondrías para la primera?", "cara": "feliz"}
        elif "capturas" in t:
            r = {"avance": "si", "mensaje": "Lograste dos causas con su ejemplo.", "cara": "fiesta"}
        elif "¿Se nota que lo distrae?" in t:
            r = {"distrae": "juegos" in t}
        elif "Saca la actividad" in t:
            r = {"titulo": "Actividad integradora 2: La célula", "instrucciones": "Elabora un cuadro comparativo de la célula animal y la vegetal." + (" DEL PDF" if "[Guía" in t else ""), "rubrica": "Claridad 40%", "es_tarea": True}
        elif "parte la tarea" in t:
            r = {"metas": ["Anotar cinco partes de cada célula", "Armar el cuadro"], "pistas": ["Empieza por lo que comparten"], "tips": ["Las plantas también respiran"]}
        else:
            r = {"mensaje": "ok", "tipo": "pregunta"}
        out = json.dumps(r, ensure_ascii=False)
        self.send_response(200)
        self.send_header("content-type", "text/event-stream")
        self.end_headers()

        def e(n, d):
            self.wfile.write(f"event: {n}\ndata: {json.dumps({'type': n, **d})}\n\n".encode())

        e("message_start", {"message": {"id": "m", "type": "message", "role": "assistant", "model": b["model"], "content": [], "stop_reason": None, "stop_sequence": None, "usage": {"input_tokens": 1500, "output_tokens": 1}}})
        e("content_block_start", {"index": 0, "content_block": {"type": "text", "text": ""}})
        for i in range(0, len(out), 40):
            e("content_block_delta", {"index": 0, "delta": {"type": "text_delta", "text": out[i:i + 40]}})
        e("content_block_stop", {"index": 0})
        e("message_delta", {"delta": {"stop_reason": "end_turn", "stop_sequence": None}, "usage": {"output_tokens": 200}})
        e("message_stop", {})


ThreadingHTTPServer(("127.0.0.1", 9100), H).serve_forever()
