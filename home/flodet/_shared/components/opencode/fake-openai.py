"""A fake OpenAI-compatible server for the opencode flake check (test.sh).

Answers POST .../chat/completions (streamed as server-sent events or as one
JSON body) and records every request it gets, as one JSON line per request,
in the file given as the second argument. A request that offers tools and has
no tool result yet gets a `shell` tool call for PUSH (the config must block
it); every other request gets REPLY. It is also the
HTTP(S) proxy of the opencode under test: a request for any other host
arrives here as CONNECT or with an absolute URL, is recorded and refused.

Usage: fake-openai.py <port file> <request log>
"""

import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

REPLY = "pong from the fake server"
PUSH = "git push origin main"


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def record(self, body=None):
        entry = {
            "method": self.command,
            "path": self.path,
            "host": self.headers.get("Host"),
            "body": body,
        }
        with open(sys.argv[2], "a") as log:
            log.write(json.dumps(entry) + "\n")

    def send(self, status, content_type, data):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_CONNECT(self):
        self.record()
        self.send(403, "text/plain", b"no other host\n")

    def do_GET(self):
        self.record()
        self.send(404, "text/plain", b"not here\n")

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length)
        try:
            body = json.loads(raw)
        except ValueError:
            body = raw.decode(errors="replace")
        self.record(body)
        if not self.path.endswith("/chat/completions") or not isinstance(body, dict):
            self.send(404, "text/plain", b"not here\n")
            return
        model = body.get("model", "")
        created = int(time.time())
        if not body.get("stream"):
            reply = {
                "id": "chatcmpl-fake",
                "object": "chat.completion",
                "created": created,
                "model": model,
                "choices": [
                    {
                        "index": 0,
                        "message": {"role": "assistant", "content": REPLY},
                        "finish_reason": "stop",
                    }
                ],
                "usage": {
                    "prompt_tokens": 1,
                    "completion_tokens": 1,
                    "total_tokens": 2,
                },
            }
            self.send(200, "application/json", json.dumps(reply).encode())
            return

        def chunk(delta, finish=None, usage=None):
            event = {
                "id": "chatcmpl-fake",
                "object": "chat.completion.chunk",
                "created": created,
                "model": model,
                "choices": [{"index": 0, "delta": delta, "finish_reason": finish}],
            }
            if usage:
                event["usage"] = usage
            return f"data: {json.dumps(event)}\n\n".encode()

        usage = {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2}
        answered = any(m.get("role") == "tool" for m in body.get("messages", []))
        if body.get("tools") and not answered:
            call = {
                "index": 0,
                "id": "call_push",
                "type": "function",
                "function": {
                    "name": "shell",
                    "arguments": json.dumps({"command": PUSH}),
                },
            }
            middle = [chunk({"tool_calls": [call]}), chunk({}, "tool_calls", usage)]
        else:
            middle = [chunk({"content": REPLY}), chunk({}, "stop", usage)]
        events = [
            chunk({"role": "assistant", "content": ""}),
            *middle,
            b"data: [DONE]\n\n",
        ]
        self.send(200, "text/event-stream", b"".join(events))

    def log_message(self, format, *args):
        sys.stderr.write("fake-openai: " + (format % args) + "\n")


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w") as port_file:
    port_file.write(str(server.server_address[1]))
server.serve_forever()
