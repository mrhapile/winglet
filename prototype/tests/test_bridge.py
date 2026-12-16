"""Tests for the MCP-style bridge dispatch and tool behaviour."""

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from bridge import Bridge


class TestBridge(unittest.TestCase):
    def setUp(self):
        self.bridge = Bridge()

    def test_tools_list_includes_required_tools(self):
        names = {t["name"] for t in self.bridge.tools()}
        self.assertTrue({"screen.state", "ui.act", "session.stop", "overlay.annotate"} <= names)

    def test_screen_state_returns_stub(self):
        result = self.bridge.call_tool("screen.state", {})
        self.assertTrue(result["stub"])
        self.assertIn("elements", result)

    def test_ui_act_executes_safe_batch(self):
        result = self.bridge.call_tool(
            "ui.act",
            {
                "actions": [
                    {"kind": "click", "app": "Notion", "label": "New page"},
                    {"kind": "type", "app": "Notion", "label": "Title", "text": "Today's notes"},
                ]
            },
        )
        self.assertTrue(result["ok"], result)
        self.assertEqual(result["executed"], 2)
        self.assertEqual(len(self.bridge.executor.executed), 2)

    def test_ui_act_blocks_destructive_batch(self):
        result = self.bridge.call_tool(
            "ui.act",
            {"actions": [{"kind": "type", "app": "Notes", "text": "rm -rf ~/Documents"}]},
        )
        self.assertFalse(result["ok"])
        self.assertEqual(len(self.bridge.executor.executed), 0)

    def test_ui_act_requires_approval_for_send(self):
        result = self.bridge.call_tool(
            "ui.act",
            {"actions": [{"kind": "click", "app": "Notion", "label": "Send"}]},
        )
        self.assertFalse(result["ok"])
        self.assertTrue(result["needs_approval"])

    def test_session_stop_blocks_then_start_allows(self):
        self.assertTrue(self.bridge.call_tool("session.stop", {})["ok"])
        blocked = self.bridge.call_tool(
            "ui.act", {"actions": [{"kind": "click", "app": "Notion", "label": "New page"}]}
        )
        self.assertFalse(blocked["ok"])
        self.assertTrue(self.bridge.call_tool("session.start", {})["ok"])
        allowed = self.bridge.call_tool(
            "ui.act", {"actions": [{"kind": "click", "app": "Notion", "label": "New page"}]}
        )
        self.assertTrue(allowed["ok"], allowed)

    def test_annotate_stub_records(self):
        result = self.bridge.call_tool(
            "overlay.annotate", {"shape": "circle", "rect": [10, 10, 100, 50], "text": "Here"}
        )
        self.assertTrue(result["ok"], result)
        self.assertEqual(len(self.bridge.executor.annotations), 1)

    def test_unknown_tool(self):
        self.assertFalse(self.bridge.call_tool("nope", {})["ok"])

    def test_jsonrpc_round_trip(self):
        init = self.bridge.handle({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}})
        self.assertEqual(init["id"], 1)
        self.assertIn("serverInfo", init["result"])

        call = self.bridge.handle(
            {
                "jsonrpc": "2.0",
                "id": 2,
                "method": "tools/call",
                "params": {"name": "screen.state", "arguments": {}},
            }
        )
        payload = json.loads(call["result"]["content"][0]["text"])
        self.assertTrue(payload["stub"])


if __name__ == "__main__":
    unittest.main()
