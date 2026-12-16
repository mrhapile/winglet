"""Phase 0 MCP-style bridge prototype for the Muse local bridge.

This is a prototype that runs anywhere Python 3.10+ runs. It speaks
a small MCP-style JSON-RPC 2.0 protocol over stdio (initialize,
tools/list, tools/call) so the tool surface can be exercised and
tested on this Linux VM before the Mac app exists.

On akash's Mac, the same tool surface will be served by the Swift
app (see MacApp/) over HTTPS via Tailscale Serve, and Muse will
connect to it as a custom connector. The Swift side replaces the
StubExecutor below with real Accessibility / CGEvent execution.

Tools:
  screen.state      structured UI state (stub provider here)
  ui.act            batched click/type/key/... behind the policy guard
  session.stop      stop agent input immediately (idempotent)
  session.start     begin a new session after a stop
  overlay.annotate  draw teaching annotations (stub here)

No secrets live in this file. The connector API key belongs in
Muse's Secure Vault and is injected by Muse's connector
machinery; the bridge only ever sees that a request was authorised.
"""

from __future__ import annotations

import json
import sys
from dataclasses import dataclass, field
from typing import Any, Callable

from policy import RateGovernor, check_annotation, check_batch

PROTOCOL_VERSION = "2024-11-05"
SERVER_NAME = "muse-local-bridge-prototype"
SERVER_VERSION = "0.1.0"


# ---------------------------------------------------------------------------
# State providers and executors (stubs on Linux; real ones live in Swift)
# ---------------------------------------------------------------------------


@dataclass
class StubScreenProvider:
    """Returns a fixed, clearly-labelled fake screen state.

    TODO(Mac): replaced by the Swift app's ScreenCaptureKit +
    Accessibility tree reader, which returns the real selected
    window's controls and, on request, a frame.
    """

    state: dict[str, Any] = field(
        default_factory=lambda: {
            "stub": True,
            "app": "Notion",
            "window_title": "Today's notes (stub)",
            "elements": [
                {"id": 1, "role": "button", "label": "New page", "enabled": True},
                {"id": 2, "role": "text_field", "label": "Title", "enabled": True},
                {"id": 3, "role": "button", "label": "Send", "enabled": True},
            ],
        }
    )

    def screen_state(self) -> dict[str, Any]:
        return dict(self.state)


@dataclass
class StubExecutor:
    """Records actions instead of performing them.

    TODO(Mac): replaced by the Swift ActionExecutor, which resolves
    each action against the live Accessibility tree (pre-grounding:
    control exists and is enabled) and performs AX actions /
    CGEvents, verifying the result after each batch.
    """

    executed: list[dict[str, Any]] = field(default_factory=list)
    annotations: list[dict[str, Any]] = field(default_factory=list)

    def execute_batch(self, actions: list[dict[str, Any]]) -> dict[str, Any]:
        self.executed.extend(actions)
        return {"executed": len(actions), "stub": True}

    def annotate(self, annotation: dict[str, Any]) -> dict[str, Any]:
        self.annotations.append(annotation)
        return {"annotated": True, "stub": True}


# ---------------------------------------------------------------------------
# Bridge
# ---------------------------------------------------------------------------


class Bridge:
    def __init__(
        self,
        screen: StubScreenProvider | None = None,
        executor: StubExecutor | None = None,
        governor: RateGovernor | None = None,
    ) -> None:
        self.screen = screen or StubScreenProvider()
        self.executor = executor or StubExecutor()
        self.governor = governor or RateGovernor()
        self.stopped = False
        self.action_log: list[dict[str, Any]] = []

    # -- tools ---------------------------------------------------------

    def tool_screen_state(self, _args: dict[str, Any]) -> dict[str, Any]:
        return self.screen.screen_state()

    def tool_ui_act(self, args: dict[str, Any]) -> dict[str, Any]:
        if self.stopped:
            return {"ok": False, "error": "session is stopped; call session.start first"}
        actions = args.get("actions") or []
        verdict = check_batch(actions)
        if not verdict.allowed:
            self.action_log.append({"tool": "ui.act", "blocked": verdict.reasons})
            return {"ok": False, "blocked": verdict.reasons, "needs_approval": verdict.needs_approval}
        rate = self.governor.allow(len(actions))
        if not rate.allowed:
            self.action_log.append({"tool": "ui.act", "blocked": rate.reasons})
            return {"ok": False, "blocked": rate.reasons}
        result = self.executor.execute_batch(actions)
        self.action_log.append({"tool": "ui.act", "executed": len(actions)})
        return {"ok": True, **result}

    def tool_session_stop(self, _args: dict[str, Any]) -> dict[str, Any]:
        self.stopped = True
        self.action_log.append({"tool": "session.stop"})
        return {"ok": True, "stopped": True}

    def tool_session_start(self, _args: dict[str, Any]) -> dict[str, Any]:
        self.stopped = False
        self.action_log.append({"tool": "session.start"})
        return {"ok": True, "stopped": False}

    def tool_overlay_annotate(self, args: dict[str, Any]) -> dict[str, Any]:
        verdict = check_annotation(args)
        if not verdict.allowed:
            return {"ok": False, "blocked": verdict.reasons}
        result = self.executor.annotate(args)
        self.action_log.append({"tool": "overlay.annotate"})
        return {"ok": True, **result}

    # -- MCP-style dispatch ---------------------------------------------

    def tools(self) -> list[dict[str, Any]]:
        return [
            {
                "name": "screen.state",
                "description": "Structured state of the selected Mac window: app, title, controls. Frames only on request.",
                "inputSchema": {"type": "object", "properties": {}},
            },
            {
                "name": "ui.act",
                "description": "Execute a batch of UI actions (click/type/key/scroll/fill/open_app). Send/delete/purchase class actions require approved=true.",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "actions": {
                            "type": "array",
                            "items": {"type": "object"},
                            "maxItems": 20,
                        }
                    },
                    "required": ["actions"],
                },
            },
            {
                "name": "session.stop",
                "description": "Stop agent input immediately. Idempotent.",
                "inputSchema": {"type": "object", "properties": {}},
            },
            {
                "name": "session.start",
                "description": "Begin a new session after a stop.",
                "inputSchema": {"type": "object", "properties": {}},
            },
            {
                "name": "overlay.annotate",
                "description": "Draw a teaching annotation (circle/box/arrow/text) over the selected window.",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "shape": {"type": "string"},
                        "rect": {"type": "array", "items": {"type": "number"}},
                        "text": {"type": "string"},
                    },
                },
            },
        ]

    def call_tool(self, name: str, args: dict[str, Any]) -> dict[str, Any]:
        handlers: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
            "screen.state": self.tool_screen_state,
            "ui.act": self.tool_ui_act,
            "session.stop": self.tool_session_stop,
            "session.start": self.tool_session_start,
            "overlay.annotate": self.tool_overlay_annotate,
        }
        handler = handlers.get(name)
        if handler is None:
            return {"ok": False, "error": f"unknown tool: {name}"}
        return handler(args or {})

    def handle(self, message: dict[str, Any]) -> dict[str, Any] | None:
        """Handle one JSON-RPC message; returns the response or None."""
        method = message.get("method")
        msg_id = message.get("id")
        params = message.get("params") or {}

        def reply(result: Any) -> dict[str, Any]:
            return {"jsonrpc": "2.0", "id": msg_id, "result": result}

        def error(code: int, text: str) -> dict[str, Any]:
            return {"jsonrpc": "2.0", "id": msg_id, "error": {"code": code, "message": text}}

        if method == "initialize":
            return reply(
                {
                    "protocolVersion": PROTOCOL_VERSION,
                    "serverInfo": {"name": SERVER_NAME, "version": SERVER_VERSION},
                    "capabilities": {"tools": {}},
                }
            )
        if method == "notifications/initialized":
            return None
        if method == "tools/list":
            return reply({"tools": self.tools()})
        if method == "tools/call":
            name = params.get("name") or ""
            args = params.get("arguments") or {}
            result = self.call_tool(name, args)
            return reply(
                {
                    "content": [{"type": "text", "text": json.dumps(result)}],
                    "isError": result.get("ok") is False,
                }
            )
        return error(-32601, f"method not found: {method}")


def serve_stdio(bridge: Bridge | None = None) -> None:
    bridge = bridge or Bridge()
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            message = json.loads(line)
        except json.JSONDecodeError:
            continue
        response = bridge.handle(message)
        if response is not None:
            sys.stdout.write(json.dumps(response) + "\n")
            sys.stdout.flush()


if __name__ == "__main__":
    serve_stdio()
