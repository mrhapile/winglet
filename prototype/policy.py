"""Local policy guard for the Muse local-bridge prototype.

Design rule (see ../../DESIGN.md, "Safety model"): the guard is
deterministic and local. It never asks the model whether an action is
safe. It blocks destructive patterns outright, and it requires an
explicit approval flag for send / delete / purchase class actions.

Nothing in this module performs I/O or network calls. It only
inspects proposed actions and returns a verdict.
"""

from __future__ import annotations

import re
import time
from dataclasses import dataclass, field
from typing import Any, Iterable

# ---------------------------------------------------------------------------
# Blocklists (conservative defaults; user-editable in a later phase)
# ---------------------------------------------------------------------------

# Apps the bridge must never drive. Password managers and the system
# credential store are blocked unconditionally in Phase 0.
BLOCKED_APPS: frozenset[str] = frozenset(
    {
        "1password",
        "bitwarden",
        "dashlane",
        "keepassxc",
        "keychain access",
        "lastpass",
        "nordpass",
        "proton pass",
        "muse",  # the bridge must never drive Muse's own app
    }
)

# Path fragments that mark credential material. Any action that names
# one of these paths (open, type into, fill from) is blocked.
BLOCKED_PATH_FRAGMENTS: tuple[str, ...] = (
    "/.ssh/",
    "/.aws/",
    "/.gnupg/",
    "/keychains/",
    "id_rsa",
    "id_ed25519",
    ".env",
    "credentials",
    "secrets.",
    ".pem",
    ".key",
    ".netrc",
)

# Destructive text patterns. Typing any of these into any field is
# blocked, wherever the field is. This is deliberately blunt: Phase 0
# has no legitimate need to type shell-destructive text through the
# GUI bridge (the future dev bridge will allowlist commands instead).
DESTRUCTIVE_TEXT_PATTERNS: tuple[re.Pattern[str], ...] = tuple(
    re.compile(p, re.IGNORECASE)
    for p in (
        r"\brm\s+-[a-z]*r[a-z]*f\b",  # rm -rf and friends
        r"\brm\s+-[a-z]*f[a-z]*r\b",
        r"\bsudo\b",
        r"\bmkfs\b",
        r"\bdd\s+.*\bof=/dev/",
        r"\bdiskutil\s+(erase|partition)",
        r"\bshutdown\b",
        r"\breboot\b",
        r"\bchmod\s+777\b",
        r":\(\)\s*\{",  # fork bomb
        r">\s*/dev/(sd|disk)",
        r"\bformat\s+[a-z]:",
    )
)

# Intents that need an explicit approval flag on the action.
APPROVAL_INTENTS: frozenset[str] = frozenset(
    {"send", "delete", "purchase", "pay", "submit_payment"}
)

# Label fragments that imply an approval-class intent even when the
# caller did not declare one (e.g. clicking a button labelled "Send").
APPROVAL_LABEL_FRAGMENTS: tuple[str, ...] = (
    "send",
    "delete",
    "remove permanently",
    "purchase",
    "buy now",
    "pay now",
    "checkout",
    "place order",
    "confirm order",
    "empty trash",
)

MAX_BATCH_ACTIONS = 20
MAX_TEXT_CHARS = 4096
MAX_ACTIONS_PER_MINUTE = 60


@dataclass
class Verdict:
    allowed: bool
    reasons: list[str] = field(default_factory=list)
    needs_approval: bool = False

    def merge(self, other: "Verdict") -> "Verdict":
        return Verdict(
            allowed=self.allowed and other.allowed,
            reasons=self.reasons + other.reasons,
            needs_approval=self.needs_approval or other.needs_approval,
        )


def _norm(value: Any) -> str:
    return str(value or "").strip().lower()


def _action_app(action: dict[str, Any]) -> str:
    return _norm(action.get("app"))


def _action_text(action: dict[str, Any]) -> str:
    parts = [
        str(action.get("text") or ""),
        str(action.get("value") or ""),
        str(action.get("file_path") or ""),
        str(action.get("path") or ""),
    ]
    fields = action.get("fields") or []
    if isinstance(fields, Iterable):
        for item in fields:
            if isinstance(item, dict):
                parts.append(str(item.get("value") or ""))
    return "\n".join(parts)


def _action_label(action: dict[str, Any]) -> str:
    return _norm(action.get("label") or action.get("element") or "")


def _is_approval_class(action: dict[str, Any]) -> bool:
    intent = _norm(action.get("intent"))
    if intent in APPROVAL_INTENTS:
        return True
    label = _action_label(action)
    return any(fragment in label for fragment in APPROVAL_LABEL_FRAGMENTS)


def _is_password_field(action: dict[str, Any]) -> bool:
    role = _norm(action.get("role") or action.get("field_role"))
    label = _action_label(action)
    return "password" in role or "secure" in role or "password" in label


def check_action(action: dict[str, Any]) -> Verdict:
    """Check a single proposed ui.act action."""
    reasons: list[str] = []
    needs_approval = False

    if not isinstance(action, dict):
        return Verdict(False, ["action is not an object"])

    kind = _norm(action.get("kind") or action.get("action"))
    if kind not in {"click", "type", "key", "scroll", "fill", "open_app", "drag", "wait"}:
        reasons.append(f"unsupported action kind: {kind or '<missing>'}")

    app = _action_app(action)
    if app and app in BLOCKED_APPS:
        reasons.append(f"app is blocklisted: {action.get('app')}")

    text = _action_text(action)
    lowered = text.lower()
    for fragment in BLOCKED_PATH_FRAGMENTS:
        if fragment in lowered:
            reasons.append(f"credential path blocked: {fragment}")
            break
    for pattern in DESTRUCTIVE_TEXT_PATTERNS:
        if pattern.search(text):
            reasons.append("destructive text pattern blocked")
            break
    if len(text) > MAX_TEXT_CHARS:
        reasons.append(f"text exceeds {MAX_TEXT_CHARS} characters")

    if kind in {"type", "fill"} and _is_password_field(action):
        reasons.append("typing into a password field is blocked; the user types passwords")

    coordinate = action.get("coordinate")
    if coordinate is not None:
        if (
            not isinstance(coordinate, (list, tuple))
            or len(coordinate) != 2
            or not all(isinstance(v, (int, float)) and 0 <= v <= 1000 for v in coordinate)
        ):
            reasons.append("coordinate must be [x, y] with each value in 0..1000")

    if _is_approval_class(action):
        needs_approval = True
        if action.get("approved") is not True:
            reasons.append("send/delete/purchase class action requires approved=true")

    return Verdict(allowed=not reasons, reasons=reasons, needs_approval=needs_approval)


def check_batch(actions: list[dict[str, Any]]) -> Verdict:
    """Check a batch atomically: one bad action blocks the whole batch."""
    if not isinstance(actions, list) or not actions:
        return Verdict(False, ["batch must be a non-empty list"])
    if len(actions) > MAX_BATCH_ACTIONS:
        return Verdict(False, [f"batch exceeds {MAX_BATCH_ACTIONS} actions"])

    verdict = Verdict(True)
    for index, action in enumerate(actions):
        single = check_action(action)
        if not single.allowed:
            single = Verdict(
                False,
                [f"action {index}: {r}" for r in single.reasons],
                single.needs_approval,
            )
        verdict = verdict.merge(single)
    return verdict


class RateGovernor:
    """Caps executed actions per rolling minute (speed governor)."""

    def __init__(self, max_per_minute: int = MAX_ACTIONS_PER_MINUTE) -> None:
        self.max_per_minute = max_per_minute
        self._stamps: list[float] = []

    def allow(self, count: int, now: float | None = None) -> Verdict:
        now = time.monotonic() if now is None else now
        self._stamps = [t for t in self._stamps if now - t < 60.0]
        if len(self._stamps) + count > self.max_per_minute:
            return Verdict(
                False,
                [f"rate governor: more than {self.max_per_minute} actions per minute"],
            )
        self._stamps.extend([now] * count)
        return Verdict(True)


def check_annotation(annotation: dict[str, Any]) -> Verdict:
    """Validate an overlay.annotate request."""
    reasons: list[str] = []
    if not isinstance(annotation, dict):
        return Verdict(False, ["annotation is not an object"])
    shape = _norm(annotation.get("shape") or "circle")
    if shape not in {"circle", "box", "arrow", "text"}:
        reasons.append(f"unsupported annotation shape: {shape}")
    rect = annotation.get("rect")
    if rect is not None:
        if (
            not isinstance(rect, (list, tuple))
            or len(rect) != 4
            or not all(isinstance(v, (int, float)) and 0 <= v <= 1000 for v in rect)
        ):
            reasons.append("rect must be [x, y, w, h] with each value in 0..1000")
    text = str(annotation.get("text") or "")
    if len(text) > 200:
        reasons.append("annotation text exceeds 200 characters")
    app = _action_app(annotation)
    if app and app in BLOCKED_APPS:
        reasons.append(f"app is blocklisted: {annotation.get('app')}")
    return Verdict(allowed=not reasons, reasons=reasons)
