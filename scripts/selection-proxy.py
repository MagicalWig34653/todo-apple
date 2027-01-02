#!/usr/bin/env python3
"""Loopback proxy for UI tests of pending states (SelectionPendingTests, PipelineExecutionUITests, PushAccountUITests,
PushDeepLinkUITests, AccountSwitchUITests,
TabSwitchUITests, DeployCompareUITests, QuestionLinkUITests, IncomingCallUITests, DeletionBundleUITests, LogoutUnsentUITests): forwards to a local
backend, but the test can delay or fail the selection preview, the mandate save and the pipeline actions, so the pending,
failed and cancelled states can be seen and asserted.

  selection-proxy.py <listen port> <backend port>

  POST /__control {"preview": {"delay": 5, "status": 200}, "save": {...}}   replaces the rules and clears the log
                  (rules: preview, save, exec-start, exec-stop, exec-continue, exec-retry, push-register, push-revoke,
                  push-prefs-get, push-prefs-set, logout, live, live-head, favorite, feed, command-center, for-me, assign,
                  up-next, deploy-targets, deploy-github, deploy-compare, deploy-plan, admin-settings, attachment-preview, chat-threads, chat-unread, project-comments, calls-list, calls-get, calls-outcome, milestones, filters, assignees, assistant-status, assistant-send, assistant-action, decide, questions, phone-start, mutations,
                  avatar-put, avatar-remove, attachment-begin)
                  The rule "all" ({"delay": 2}) delays every request (measuring a slow connection), {"drop": true} drops every one (offline).
                  A rule may hold a request ({"hold": true}) until the next /__control. With "keepalive": true the held
                  request is answered at once with 200 and a space every few seconds, so the app's 60 s idle timeout does
                  not end it; the backend's answer follows after the release.
                  A rule with "drop": true closes the connection without an answer (a broken-off request).
                A rule with "body" answers that JSON (with "status", default 200) without asking the backend.
  GET  /__log     [{"rule": "preview", "status": 200, "forwarded": true, "request": {...}}, ...] answered requests of a
                  rule, oldest first ("request": the JSON body the app sent, if any)

A forced status other than 200 is answered without asking the backend, so nothing is stored.
"""
import http.client
import json
import socket
import threading
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

listen, backend = int(sys.argv[1]), int(sys.argv[2])
RULES = {("POST", "/v1/project-selection/preview"): "preview", ("PUT", "/v1/settings/brain-mandate"): "save",
         ("POST", "/v1/push/devices"): "push-register", ("GET", "/v1/me/push-prefs"): "push-prefs-get",
         ("POST", "/v1/me/push-prefs"): "push-prefs-set", ("POST", "/v1/auth/logout"): "logout", ("GET", "/v1/sync/wait"): "live", ("GET", "/v1/sync/head"): "live-head",
         ("GET", "/v1/feed"): "feed", ("GET", "/v1/command-center"): "command-center",
         ("GET", "/v1/for-me"): "for-me", ("GET", "/v1/me/chat/unread"): "chat-unread", ("GET", "/v1/questions"): "questions", ("GET", "/v1/planning/milestones"): "milestones", ("GET", "/v1/filters"): "filters", ("GET", "/v1/planning/up-next"): "up-next", ("GET", "/v1/admin/settings"): "admin-settings", ("GET", "/v1/admin/assistant-access"): "assistant-access",
         ("GET", "/v1/assistant/status"): "assistant-status", ("POST", "/v1/assistant/messages"): "assistant-send",
         ("POST", "/v1/action-requests/decide"): "decide", ("POST", "/v1/voice/conversations"): "phone-start",
         ("POST", "/v1/sync/mutations"): "mutations",
         ("PUT", "/v1/me/avatar"): "avatar-put", ("DELETE", "/v1/me/avatar"): "avatar-remove",
         ("POST", "/v1/attachments/begin"): "attachment-begin"}
PIPELINE = (("/execution", "exec-start"), ("/execution/stop", "exec-stop"), ("/execution/continue", "exec-continue"), ("/retry", "exec-retry"))
rules, log = {}, []


def rule_name(method, path):
    if method == "DELETE" and path.startswith("/v1/push/devices/"):
        return "push-revoke"
    if method == "POST" and "/pipeline/" in path:
        return next((name for end, name in PIPELINE if path.endswith(end)), None)
    if method == "GET" and path.startswith("/v1/projects/") and path.endswith("/deploy-targets"):
        return "deploy-targets"
    if path.startswith("/v1/deploy-targets/") and (method, path.rsplit("/", 1)[1]) in (("GET", "github"), ("POST", "compare")):
        return "deploy-github" if method == "GET" else "deploy-compare"
    if method == "GET" and path.startswith("/v1/deploy-plans/"):
        return "deploy-plan"
    if method == "GET" and path.startswith("/v1/projects/") and path.endswith("/assignees"):
        return "assignees"
    if method == "GET" and path.startswith("/v1/projects/") and path.endswith("/chat/threads"):
        return "chat-threads"
    if method == "GET" and path.startswith("/v1/projects/") and path.endswith("/comments"):
        return "project-comments"  # the messages of the project chat
    if method == "POST" and path.startswith("/v1/questions/") and path.endswith("/answer"):
        return "answer"
    if method == "PUT" and path.endswith("/assignee"):
        return "assign"
    if method == "PUT" and path.startswith("/v1/me/favorites/"):
        return "favorite"
    if path == "/v1/calls" and method == "GET":
        return "calls-list"
    if path.startswith("/v1/calls/"):
        if method == "GET" and path.count("/") == 3:
            return "calls-get"
        if method == "POST" and path.endswith("/outcome"):
            return "calls-outcome"
    if method == "POST" and path.startswith("/v1/assistant/messages/") and "/action/" in path:
        return "assistant-action"
    if method == "GET" and path.startswith("/v1/attachments/") and path.endswith("/preview"):
        return "attachment-preview"
    return RULES.get((method, path))


class Proxy(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def reply(self, status, headers, data):
        self.send_response(status)
        for k, v in headers:
            if k.lower() not in ("connection", "content-length", "transfer-encoding", "date", "server"):
                self.send_header(k, v)
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def tunnel(self):  # the conversation's WebSocket (card 6135A4BD): bytes both ways, untouched
        upstream = socket.create_connection(("127.0.0.1", backend))
        head = f"{self.command} {self.path} HTTP/1.1\r\n" + "".join(f"{k}: {v}\r\n" for k, v in self.headers.items()) + "\r\n"
        upstream.sendall(head.encode("latin-1"))

        def pipe(read, target):
            try:
                while data := read(65536):
                    target.sendall(data)
                target.shutdown(socket.SHUT_WR)
            except OSError:
                pass

        back = threading.Thread(target=pipe, args=(upstream.recv, self.connection), daemon=True)
        back.start()
        pipe(self.rfile.read1, upstream)
        back.join(10)
        upstream.close()
        self.close_connection = True

    def forward(self):
        if (self.headers.get("upgrade") or "").lower() == "websocket":
            return self.tunnel()
        body = self.rfile.read(int(self.headers.get("content-length") or 0))
        path = self.path.split("?")[0]
        if path == "/__control":
            rules.clear()
            rules.update(json.loads(body))
            log.clear()
            return self.reply(200, [], b"{}")
        if path == "/__log":
            return self.reply(200, [("content-type", "application/json")], json.dumps(log).encode())
        name = rule_name(self.command, path)
        rule = rules.get(name, {}) if name else {}
        time.sleep(rules.get("all", {}).get("delay", 0) + rule.get("delay", 0))
        # "hold": true keeps the request until the next /__control replaces the rules (the app gives up after its 60 s timeout);
        # the rule that replaces it then applies to the held request.
        streaming = bool(rule.get("hold") and rule.get("keepalive"))
        if streaming:   # headers now, without a length: the body ends when the connection closes
            self.send_response(200)
            self.send_header("content-type", "application/json")
            self.send_header("connection", "close")
            self.end_headers()
        if rule.get("hold"):
            waited = 0.0
            while rules.get(name) is rule:
                time.sleep(0.2)
                waited += 0.2
                if streaming and waited >= 5:   # leading white space is valid JSON
                    self.wfile.write(b" ")
                    waited = 0.0
            rule = rules.get(name, {})   # the new rule decides how the held request ends (e.g. loading, then failed)
        if rule.get("drop") or rules.get("all", {}).get("drop"):   # the request breaks off without any answer (connection closed)
            if name: log.append({"rule": name, "status": 0, "forwarded": False}); print(log[-1], flush=True)
            self.close_connection = True
            return self.connection.close()
        status = rule.get("status", 200)
        if "body" in rule:
            headers, data, forwarded = [("content-type", "application/json")], json.dumps(rule["body"]).encode(), False
        elif status != 200:
            headers, data, forwarded = [("content-type", "application/json")], b'{"error":true,"reason":"forced"}', False
        else:
            conn = http.client.HTTPConnection("127.0.0.1", backend, timeout=90)
            sent = {k: v for k, v in self.headers.items() if k.lower() not in ("connection", "content-length")}
            if streaming:   # the headers are out already, so the body must come uncompressed
                sent = {k: v for k, v in sent.items() if k.lower() != "accept-encoding"}
            conn.request(self.command, self.path, body=body or None, headers=sent)
            res = conn.getresponse()
            status, headers, data, forwarded = res.status, res.getheaders(), res.read(), True
            conn.close()
        if name:
            entry = {"rule": name, "status": status, "forwarded": forwarded}
            try:
                if body:
                    entry["request"] = json.loads(body)
            except ValueError:
                pass
            log.append(entry)
            print(entry, flush=True)
        if streaming:
            self.close_connection = True
            return self.wfile.write(data)
        self.reply(status, headers, data)

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = forward

    def log_message(self, *args):
        pass


class Server(ThreadingHTTPServer):
    def handle_error(self, request, client_address):  # the app drops cancelled requests and closes on quit
        if not isinstance(sys.exc_info()[1], (BrokenPipeError, ConnectionResetError)):
            super().handle_error(request, client_address)


Server(("127.0.0.1", listen), Proxy).serve_forever()
