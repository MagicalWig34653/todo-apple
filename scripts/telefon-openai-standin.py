#!/usr/bin/env python3
"""Stand-in for OpenAI Realtime (wss://api.openai.com/v1/realtime) for the telephone smoke: no real key, no network.

Mirrors the stand-in of the server tests (RealtimeProxyTests.testEndToEndOverRealWebSocketsWithTheKeyFromTheEnvironmentOnly):
a WebSocket on loopback that closes on the beta header (like the GA service), answers session.update, turns every
input_audio_buffer.append into a transcript and every response.create into an audio delta plus response.done with usage.
The spoken answer to the free question comes after 0.4 s and has a 0.6 s hole (times per turn, card 017E91CF).
Standard library only. Usage: telefon-openai-standin.py PORT [LOGFILE]   (LOGFILE gets event types only, never contents)
"""
import base64, hashlib, json, socketserver, struct, sys, threading, time

GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"


def read_exact(sock, n):
    buf = b""
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise ConnectionError
        buf += chunk
    return buf


def read_frame(sock):
    b1, b2 = read_exact(sock, 2)
    opcode, masked, length = b1 & 0x0F, b2 & 0x80, b2 & 0x7F
    if length == 126:
        length = struct.unpack(">H", read_exact(sock, 2))[0]
    elif length == 127:
        length = struct.unpack(">Q", read_exact(sock, 8))[0]
    mask = read_exact(sock, 4) if masked else b"\0\0\0\0"
    data = bytearray(read_exact(sock, length))
    for i in range(length):
        data[i] ^= mask[i % 4]
    return opcode, bytes(data)


def frame(opcode, payload):
    head = bytes([0x80 | opcode])
    n = len(payload)
    head += bytes([n]) if n < 126 else b"\x7e" + struct.pack(">H", n) if n < 65536 else b"\x7f" + struct.pack(">Q", n)
    return head + payload


class Handler(socketserver.BaseRequestHandler):
    def log(self, text):
        if LOG:
            with LOCK, open(LOG, "a") as f:
                f.write(text + "\n")

    def send(self, event):
        with self.lock:
            self.request.sendall(frame(1, json.dumps(event).encode()))

    def handle(self):
        self.lock = threading.Lock()
        sock = self.request
        raw = b""
        while b"\r\n\r\n" not in raw:
            chunk = sock.recv(4096)
            if not chunk:
                return
            raw += chunk
        lines = raw.decode("latin1").split("\r\n")
        request = lines[0]
        headers = {l.split(":", 1)[0].strip().lower(): l.split(":", 1)[1].strip() for l in lines[1:] if ":" in l}
        key = headers.get("sec-websocket-key")
        if not request.startswith("GET /v1/realtime") or not key:
            sock.sendall(b"HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n")
            return
        accept = base64.b64encode(hashlib.sha1((key + GUID).encode()).digest()).decode()
        sock.sendall(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                      f"Sec-WebSocket-Accept: {accept}\r\n\r\n").encode())
        # Never write the key: only whether the server sent one.
        self.log(f"connect auth={'bearer' if headers.get('authorization', '').startswith('Bearer ') else 'none'} "
                 f"beta={'yes' if 'openai-beta' in headers else 'no'}")
        if "openai-beta" in headers:  # GA service: the beta shape is switched off
            sock.sendall(frame(8, struct.pack(">H", 4000)))
            return
        responses = 0
        heard = answer_next = False
        try:
            while True:
                opcode, data = read_frame(sock)
                if opcode == 8:
                    sock.sendall(frame(8, data[:2]))
                    return
                if opcode == 9:
                    sock.sendall(frame(10, data))
                    continue
                if opcode != 1:
                    continue
                kind = json.loads(data).get("type")
                self.log(f"event {kind}")
                if kind == "session.update":
                    # A flag, never the text: did the server put the marked reason of a call into the instructions?
                    instructions = json.loads(data).get("session", {}).get("instructions", "")
                    self.log(f"instructions call-reason={'yes' if 'E2E-Anrufgrund' in instructions else 'no'}")
                    self.send({"type": "session.updated", "session": {}})
                elif kind == "input_audio_buffer.append":
                    if heard:
                        continue
                    heard = True
                    self.send({"type": "input_audio_buffer.speech_started", "item_id": "i1"})
                    self.send({"type": "input_audio_buffer.speech_stopped", "item_id": "i1"})
                    self.send({"type": "conversation.item.input_audio_transcription.completed", "item_id": "i1",
                               "transcript": "Wie steht es?"})
                    # The free question: the model looks the board up and then speaks the answer.
                    answer_next = True
                    self.send({"type": "response.created", "response": {"id": "f1"}})
                    self.send({"type": "response.function_call_arguments.done", "call_id": "c1", "name": "look_up",
                               "arguments": "{}"})
                    self.send({"type": "response.done", "response": {"id": "f1", "usage": {}}})
                elif kind == "response.create":
                    responses += 1
                    rid = f"r{responses}"
                    self.send({"type": "response.created", "response": {"id": rid}})
                    if answer_next:  # thinking time, so the app's time to the first tone has a floor the test can check
                        time.sleep(0.4)
                    self.send({"type": "response.audio.delta", "response_id": rid, "delta": "UklGRg=="})
                    if answer_next:  # a hole of more than 200 ms in the voice: one dropout for the app to count
                        time.sleep(0.6)
                        self.send({"type": "response.audio.delta", "response_id": rid, "delta": "UklGRg=="})
                    if answer_next:
                        answer_next = False
                        self.send({"type": "response.output_audio_transcript.done", "response_id": rid,
                                   "transcript": "Eine Frage wartet auf dich."})
                    self.send({"type": "response.done", "response": {"id": rid, "status": "completed", "usage": {
                        "input_token_details": {"audio_tokens": 100, "text_tokens": 10, "cached_tokens": 0},
                        "output_token_details": {"audio_tokens": 200, "text_tokens": 5}}}})
        except (ConnectionError, OSError):
            return


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


if __name__ == "__main__":
    LOG = sys.argv[2] if len(sys.argv) > 2 else None
    LOCK = threading.Lock()
    with Server(("127.0.0.1", int(sys.argv[1])), Handler) as server:
        server.serve_forever()
