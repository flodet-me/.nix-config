"""A fake OpenAI-compatible server for the opencode flake check (test.sh).

Answers POST .../chat/completions (streamed as server-sent events or as one
JSON body) in llama-server's dialect: a stream starts with the reasoning as
`reasoning_content` deltas (REASONING), each tool call is split over several
chunks (id and name first, then its arguments in pieces) and ends with
`finish_reason: "tool_calls"`. It records every request it gets, as one JSON line per request,
in the file given as the second argument (with its Authorization header). A request that offers tools and has
no tool result yet gets the tool calls listed in the calls file (a JSON list
of {"name", "arguments"}, read per request, so the test can change it between
runs), all at once; every other request gets REPLY. A call with "if" (or
"unless", a list) is only made when the request's system messages contain that
text (or none of those texts), so a parent session and a subagent's child session can
get different calls; call ids are unique across requests. It is also the
HTTP(S) proxy of the opencode under test: a request for any other host
arrives here as CONNECT or with an absolute URL, is recorded and refused.

Usage: fake-openai.py <port file> <request log> <calls file> [<address>:<port>]
(default 127.0.0.1:0, any free port; the jail VM test listens on 0.0.0.0:8000)
"""

import itertools
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

REPLY = "pong from the fake server"
REASONING = "FAKE-REASONING: think briefly, then act."
ids = itertools.count()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def record(self, body=None):
        entry = {
            "method": self.command,
            "path": self.path,
            "host": self.headers.get("Host"),
            "authorization": self.headers.get("Authorization"),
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
        messages = body.get("messages", [])
        answered = any(m.get("role") == "tool" for m in messages)
        system = json.dumps([m for m in messages if m.get("role") == "system"])
        with open(sys.argv[3]) as calls_file:
            calls = [
                call
                for call in json.load(calls_file)
                if call.get("if", "") in system
                and not any(text in system for text in call.get("unless", []))
            ]
        thinking = [
            chunk({"reasoning_content": REASONING[:14]}),
            chunk({"reasoning_content": REASONING[14:]}),
        ]
        if body.get("tools") and not answered and calls:
            middle = []
            for i, call in enumerate(calls):
                head = {
                    "index": i,
                    "id": f"call_{next(ids)}",
                    "type": "function",
                    "function": {"name": call["name"], "arguments": ""},
                }
                middle.append(chunk({"tool_calls": [head]}))
                arguments = json.dumps(call["arguments"])
                third = max(1, len(arguments) // 3)
                for piece in (
                    arguments[:third],
                    arguments[third : 2 * third],
                    arguments[2 * third :],
                ):
                    middle.append(
                        chunk(
                            {
                                "tool_calls": [
                                    {"index": i, "function": {"arguments": piece}}
                                ]
                            }
                        )
                    )
            middle.append(chunk({}, "tool_calls", usage))
        else:
            middle = [chunk({"content": REPLY}), chunk({}, "stop", usage)]
        events = [
            chunk({"role": "assistant", "content": None}),
            *thinking,
            *middle,
            b"data: [DONE]\n\n",
        ]
        self.send(200, "text/event-stream", b"".join(events))

    def log_message(self, format, *args):
        sys.stderr.write("fake-openai: " + (format % args) + "\n")


address, port = (sys.argv[4] if len(sys.argv) > 4 else "127.0.0.1:0").rsplit(":", 1)
server = ThreadingHTTPServer((address, int(port)), Handler)
with open(sys.argv[1], "w") as port_file:
    port_file.write(str(server.server_address[1]))
server.serve_forever()
