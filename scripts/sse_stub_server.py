#!/usr/bin/env python3
"""Local OpenAI-compatible SSE stub for BYOK integration tests.

Speaks just enough of /chat/completions to drive the real client:
- reads the system prompt, derives genre/stage/first candidate from it;
- streams a valid CoachOutput JSON split across several `data:` lines;
- splits those lines across TCP writes mid-UTF-8, to exercise buffering;
- emits a usage chunk and `[DONE]`;
- records request headers/body to --log for assertions.

Usage:
    python3 scripts/sse_stub_server.py --port-file /tmp/port --log /tmp/req.log
"""

import argparse
import json
import re
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    log_path = None

    def log_message(self, *_args):
        pass

    def _record(self, raw: bytes):
        entry = {
            "method": self.command,
            "path": self.path,
            "authorization": self.headers.get("Authorization"),
            "accept": self.headers.get("Accept"),
            "content_type": self.headers.get("Content-Type"),
            "body": raw.decode("utf-8", "replace"),
        }
        if self.log_path:
            with open(self.log_path, "a", encoding="utf-8") as handle:
                handle.write(json.dumps(entry, ensure_ascii=False) + "\n")

    def _write_line(self, payload: str, slice_size: int = 41):
        line = ("data: " + payload + "\n\n").encode("utf-8")
        for start in range(0, len(line), slice_size):
            self.wfile.write(line[start:start + slice_size])
            self.wfile.flush()
            time.sleep(0.01)

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        self._record(raw)

        try:
            body = json.loads(raw or b"{}")
        except json.JSONDecodeError:
            body = {}
        prompt = ""
        messages = body.get("messages") or []
        if messages and isinstance(messages[0], dict):
            prompt = messages[0].get("content") or ""

        genre = re.search(r"^genre:\s*([a-z_]+)$", prompt, re.M)
        stage = re.search(r"^当前阶段：([a-z]+)$", prompt, re.M)
        move = re.search(r"^- ([a-z0-9_]+):", prompt, re.M)

        output = {
            "profile": genre.group(1) if genre else "practical",
            "stage": stage.group(1) if stage else "retell",
            "move_id": move.group(1) if move else "prac_problem",
            "acknowledgment": "你在给理由了，我先不替你收尾。",
            "question": "如果那次他没借，你觉得关系会变成什么样？",
            "stop": False,
        }
        text = json.dumps(output, ensure_ascii=False, separators=(",", ":"))
        # Three deltas, split at arbitrary character boundaries.
        third = max(1, len(text) // 3)
        pieces = [text[:third], text[third:third * 2], text[third * 2:]]

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()

        self.wfile.write(b": keep-alive\n\n")
        for piece in pieces:
            self._write_line(
                json.dumps({"choices": [{"delta": {"content": piece}}]}, ensure_ascii=False)
            )
        self._write_line(
            json.dumps(
                {
                    "choices": [],
                    "usage": {"prompt_tokens": 12, "completion_tokens": 9},
                }
            )
        )
        self.wfile.write(b"data: [DONE]\n\n")
        self.wfile.flush()
        self.close_connection = True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=0)
    parser.add_argument("--port-file", required=True)
    parser.add_argument("--log", required=True)
    args = parser.parse_args()

    Handler.log_path = args.log
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    with open(args.port_file, "w", encoding="utf-8") as handle:
        handle.write(str(server.server_address[1]))
    server.serve_forever()


if __name__ == "__main__":
    main()
