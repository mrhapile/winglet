"""Unit tests for the local policy guard. Run: python3 -m unittest discover -s tests"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from policy import RateGovernor, check_action, check_annotation, check_batch


class TestCheckAction(unittest.TestCase):
    def test_plain_click_allowed(self):
        v = check_action({"kind": "click", "app": "Notion", "label": "New page"})
        self.assertTrue(v.allowed, v.reasons)

    def test_plain_typing_allowed(self):
        v = check_action({"kind": "type", "app": "Notion", "label": "Title", "text": "Today's notes"})
        self.assertTrue(v.allowed, v.reasons)

    def test_password_manager_app_blocked(self):
        v = check_action({"kind": "click", "app": "1Password", "label": "Unlock"})
        self.assertFalse(v.allowed)

    def test_keychain_access_blocked(self):
        v = check_action({"kind": "click", "app": "Keychain Access", "label": "Show password"})
        self.assertFalse(v.allowed)

    def test_credential_path_blocked(self):
        v = check_action(
            {"kind": "open_app", "app": "TextEdit", "file_path": "/Users/akash/.ssh/id_ed25519"}
        )
        self.assertFalse(v.allowed)

    def test_env_path_blocked(self):
        v = check_action({"kind": "type", "app": "Finder", "text": "open ~/project/.env"})
        self.assertFalse(v.allowed)

    def test_rm_rf_typing_blocked(self):
        v = check_action({"kind": "type", "app": "Notes", "text": "rm -rf ~/Documents"})
        self.assertFalse(v.allowed)

    def test_sudo_typing_blocked(self):
        v = check_action({"kind": "type", "app": "Notes", "text": "sudo ls /"})
        self.assertFalse(v.allowed)

    def test_password_field_typing_blocked(self):
        v = check_action(
            {"kind": "type", "app": "Safari", "label": "Password", "role": "secure_text_field", "text": "hunter2"}
        )
        self.assertFalse(v.allowed)

    def test_send_needs_approval(self):
        v = check_action({"kind": "click", "app": "Mail", "label": "Send"})
        self.assertFalse(v.allowed)
        self.assertTrue(v.needs_approval)

    def test_send_allowed_when_approved(self):
        v = check_action({"kind": "click", "app": "Mail", "label": "Send", "approved": True})
        self.assertTrue(v.allowed, v.reasons)

    def test_delete_intent_needs_approval(self):
        v = check_action({"kind": "click", "app": "Finder", "label": "Move to Trash", "intent": "delete"})
        self.assertFalse(v.allowed)
        self.assertTrue(v.needs_approval)

    def test_purchase_label_needs_approval(self):
        v = check_action({"kind": "click", "app": "Safari", "label": "Buy Now"})
        self.assertFalse(v.allowed)
        self.assertTrue(v.needs_approval)

    def test_bad_coordinate_blocked(self):
        v = check_action({"kind": "click", "app": "Notion", "coordinate": [1200, 50]})
        self.assertFalse(v.allowed)

    def test_unknown_kind_blocked(self):
        v = check_action({"kind": "teleport", "app": "Notion"})
        self.assertFalse(v.allowed)


class TestCheckBatch(unittest.TestCase):
    def test_batch_allowed(self):
        v = check_batch(
            [
                {"kind": "click", "app": "Notion", "label": "New page"},
                {"kind": "type", "app": "Notion", "label": "Title", "text": "Today's notes"},
            ]
        )
        self.assertTrue(v.allowed, v.reasons)

    def test_batch_atomic_one_bad_blocks_all(self):
        v = check_batch(
            [
                {"kind": "click", "app": "Notion", "label": "New page"},
                {"kind": "type", "app": "Notes", "text": "rm -rf /"},
            ]
        )
        self.assertFalse(v.allowed)
        self.assertTrue(any("action 1" in r for r in v.reasons))

    def test_batch_too_large_blocked(self):
        v = check_batch([{"kind": "wait", "app": "Notion"}] * 21)
        self.assertFalse(v.allowed)

    def test_empty_batch_blocked(self):
        self.assertFalse(check_batch([]).allowed)


class TestRateGovernor(unittest.TestCase):
    def test_governor_blocks_over_limit(self):
        g = RateGovernor(max_per_minute=3)
        self.assertTrue(g.allow(2, now=100.0).allowed)
        self.assertTrue(g.allow(1, now=101.0).allowed)
        self.assertFalse(g.allow(1, now=102.0).allowed)

    def test_governor_window_slides(self):
        g = RateGovernor(max_per_minute=1)
        self.assertTrue(g.allow(1, now=100.0).allowed)
        self.assertTrue(g.allow(1, now=161.0).allowed)


class TestAnnotation(unittest.TestCase):
    def test_circle_allowed(self):
        v = check_annotation({"shape": "circle", "rect": [100, 100, 200, 80], "text": "Click here"})
        self.assertTrue(v.allowed, v.reasons)

    def test_bad_rect_blocked(self):
        v = check_annotation({"shape": "circle", "rect": [100, 100, 2000, 80]})
        self.assertFalse(v.allowed)

    def test_blocked_app_annotation(self):
        v = check_annotation({"shape": "text", "app": "Bitwarden", "text": "here"})
        self.assertFalse(v.allowed)


if __name__ == "__main__":
    unittest.main()
