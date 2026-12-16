#!/usr/bin/env python3
"""Read only Slack unreads for the Omarchy Slack inbox widget."""

from __future__ import annotations

import json
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from decimal import Decimal, InvalidOperation
from typing import Any

API_ROOT = "https://slack.com/api/"
SECRET_SERVICE = "yu.slack-inbox"
SECRET_KEY = "user-token"
MAX_BODY_BYTES = 1_000_000
MAX_CONVERSATIONS = 2_000
MAX_CONVERSATION_INFO_CALLS = 45
MAX_HISTORY_CALLS = 35
MAX_HISTORY_PAGES_PER_CONVERSATION = 4
PAGE_LIMIT = 15
DISPLAY_LIMIT = 6
TOTAL_BUDGET_SECONDS = 96
REQUEST_TIMEOUT_SECONDS = 8

CONVERSATION_ID_RE = re.compile(r"^[CDG][A-Z0-9]{7,31}$")
MESSAGE_TS_RE = re.compile(r"^\d{1,16}\.\d{1,9}$")
TOKEN_RE = re.compile(r"^(?:xoxp-|xoxe\.xoxp-)[A-Za-z0-9.-]{16,500}$")
SLACK_HOST_RE = re.compile(r"^(?:[a-z0-9][a-z0-9-]*\.slack\.com|app\.slack\.com)$")
WORKSPACE_ID_RE = re.compile(r"^T[A-Z0-9]{7,31}$")
ALLOWED_API_METHODS = frozenset(
    {
        "auth.test",
        "users.conversations",
        "conversations.info",
        "conversations.history",
        "chat.getPermalink",
    }
)
READ_ONLY_SCOPES = frozenset(
    {
        "channels:read",
        "groups:read",
        "im:read",
        "mpim:read",
        "channels:history",
        "groups:history",
        "im:history",
        "mpim:history",
    }
)


class SlackFailure(Exception):
    def __init__(self, reason: str, retry_after: int | None = None) -> None:
        super().__init__(reason)
        self.reason = reason
        self.retry_after = retry_after


class RejectRedirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, response, code, message, headers, new_url):
        return None


def _opener() -> urllib.request.OpenerDirector:
    return urllib.request.build_opener(
        urllib.request.ProxyHandler({}),
        RejectRedirects(),
        urllib.request.HTTPSHandler(),
    )


def _read_response(response: Any) -> bytes:
    data = response.read(MAX_BODY_BYTES + 1)
    if len(data) > MAX_BODY_BYTES:
        raise SlackFailure("response_too_large")
    return data


def _retry_after(headers: Any) -> int:
    try:
        value = int(headers.get("Retry-After", "60"))
    except (TypeError, ValueError):
        value = 60
    return max(1, min(value, 600))


def api_call(method: str, token: str, params: dict[str, str] | None = None) -> dict[str, Any]:
    if method not in ALLOWED_API_METHODS:
        raise SlackFailure("unsupported_api_method")

    body = urllib.parse.urlencode(params or {}).encode("ascii")
    request = urllib.request.Request(
        API_ROOT + method,
        data=body,
        headers={
            "Authorization": "Bearer " + token,
            "Accept": "application/json",
            "Content-Type": "application/x-www-form-urlencoded",
            "User-Agent": "Omarchy-Slack-Unreads/1.0",
        },
        method="POST",
    )
    try:
        with _opener().open(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
            payload = json.loads(_read_response(response).decode("utf-8"))
            if method == "auth.test" and isinstance(payload, dict):
                payload["_oauth_scopes"] = response.headers.get("x-oauth-scopes")
    except urllib.error.HTTPError as error:
        if error.code == 429:
            raise SlackFailure("rate_limited", _retry_after(error.headers)) from None
        if 300 <= error.code < 400:
            raise SlackFailure("redirect_rejected") from None
        raise SlackFailure("http_error") from None
    except (urllib.error.URLError, TimeoutError, OSError):
        raise SlackFailure("network_error") from None
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise SlackFailure("invalid_response") from None

    if not isinstance(payload, dict) or payload.get("ok") is not True:
        reason = payload.get("error") if isinstance(payload, dict) else None
        reason = reason if isinstance(reason, str) and re.fullmatch(r"[a-z_]{1,64}", reason) else "api_error"
        if reason in {"ratelimited", "rate_limited"}:
            raise SlackFailure("rate_limited", 60)
        if reason in {"invalid_auth", "not_authed", "token_revoked", "account_inactive"}:
            raise SlackFailure("disconnected")
        raise SlackFailure(reason)
    return payload


def get_token() -> str:
    try:
        result = subprocess.run(
            ["secret-tool", "lookup", "service", SECRET_SERVICE, "key", SECRET_KEY],
            check=False,
            capture_output=True,
            timeout=5,
            text=True,
        )
    except (FileNotFoundError, subprocess.TimeoutExpired, OSError):
        raise SlackFailure("credential_store_unavailable") from None

    token = result.stdout.strip()
    if result.returncode != 0 or not TOKEN_RE.fullmatch(token):
        raise SlackFailure("not_connected")
    return token


def parse_ts(value: Any) -> Decimal | None:
    if not isinstance(value, str) or not MESSAGE_TS_RE.fullmatch(value):
        return None
    try:
        parsed = Decimal(value)
    except InvalidOperation:
        return None
    return parsed if parsed.is_finite() and parsed >= 0 else None


def _plain_text(value: Any, limit: int) -> str:
    if not isinstance(value, str):
        return ""
    cleaned = "".join(char if char in "\n\t" or ord(char) >= 0x20 else " " for char in value)
    cleaned = re.sub(r"[ \t\r\f\v]+", " ", cleaned)
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned).strip()
    return "".join(list(cleaned)[:limit])


def _conversation_kind(channel: dict[str, Any]) -> tuple[str, str] | None:
    channel_id = channel.get("id")
    if not isinstance(channel_id, str) or not CONVERSATION_ID_RE.fullmatch(channel_id):
        return None
    if channel.get("is_im") is True:
        return "direct", "Direct message"
    if channel.get("is_mpim") is True:
        return "group", "Group direct message"
    if channel.get("is_channel") is True or channel.get("is_group") is True:
        name = channel.get("name")
        if isinstance(name, str) and re.fullmatch(r"[a-zA-Z0-9._-]{1,80}", name):
            return "channel", "#" + name
        return "channel", "Channel"
    return None


def _fetch_conversations(token: str, deadline: float) -> tuple[list[dict[str, Any]], bool, int | None]:
    conversations: list[dict[str, Any]] = []
    cursor = ""
    partial = False
    seen_cursors: set[str] = set()

    for _ in range(10):
        if time.monotonic() >= deadline:
            return conversations, True, None
        params = {
            "types": "public_channel,private_channel,im,mpim",
            "exclude_archived": "true",
            "exclude_muted": "true",
            "limit": "200",
        }
        if cursor:
            params["cursor"] = cursor
        try:
            page = api_call("users.conversations", token, params)
        except SlackFailure as failure:
            retry_after = failure.retry_after if failure.reason == "rate_limited" else None
            return conversations, True, retry_after
        rows = page.get("channels")
        if not isinstance(rows, list):
            return conversations, True, None
        for channel in rows:
            if isinstance(channel, dict):
                conversations.append(channel)
                if len(conversations) >= MAX_CONVERSATIONS:
                    return conversations, True, None
        metadata = page.get("response_metadata")
        next_cursor = metadata.get("next_cursor", "") if isinstance(metadata, dict) else ""
        if not next_cursor:
            return conversations, partial, None
        if not isinstance(next_cursor, str) or next_cursor in seen_cursors:
            return conversations, True, None
        seen_cursors.add(next_cursor)
        cursor = next_cursor
    return conversations, True, None


def _validate_permalink(
    value: Any,
    channel_id: str,
    message_ts: str,
    workspace_id: str,
) -> str | None:
    if not isinstance(value, str) or len(value) > 2_048:
        return None
    try:
        parsed = urllib.parse.urlsplit(value)
        host = parsed.hostname or ""
        if parsed.scheme != "https" or not SLACK_HOST_RE.fullmatch(host):
            return None
        if parsed.username or parsed.password or parsed.port:
            return None
    except ValueError:
        return None

    timestamp_parts = message_ts.split(".", 1)
    if len(timestamp_parts) != 2 or len(timestamp_parts[1]) > 6:
        return None
    permalink_ts = timestamp_parts[0] + timestamp_parts[1].ljust(6, "0")
    archive_path = re.fullmatch(
        rf"/archives/{re.escape(channel_id)}/p{re.escape(permalink_ts)}",
        parsed.path,
    )
    client_path = (
        re.fullmatch(
            rf"/client/{re.escape(workspace_id)}/{re.escape(channel_id)}/p{re.escape(permalink_ts)}",
            parsed.path,
        )
        if WORKSPACE_ID_RE.fullmatch(workspace_id)
        else None
    )
    if not archive_path and not client_path:
        return None
    if parsed.fragment or parsed.query:
        return None
    return value


def _message_subtype_is_displayable(message: dict[str, Any]) -> bool:
    subtype = message.get("subtype")
    return subtype in (None, "", "bot_message", "thread_broadcast", "file_share", "me_message")


def _collect_unread_messages(
    channel_id: str,
    read_ts: Decimal,
    own_user_id: str,
    token: str,
    deadline: float,
    history_budget: list[int],
) -> tuple[list[dict[str, Any]], bool, int | None]:
    messages_by_ts: dict[str, dict[str, Any]] = {}
    partial = False
    cursor = ""
    seen_cursors: set[str] = set()

    for _ in range(MAX_HISTORY_PAGES_PER_CONVERSATION):
        if time.monotonic() >= deadline or history_budget[0] <= 0:
            return list(messages_by_ts.values()), True, None
        params = {
            "channel": channel_id,
            "oldest": str(read_ts),
            "inclusive": "false",
            "limit": str(PAGE_LIMIT),
        }
        if cursor:
            params["cursor"] = cursor
        history_budget[0] -= 1
        try:
            page = api_call("conversations.history", token, params)
        except SlackFailure as failure:
            retry_after = failure.retry_after if failure.reason == "rate_limited" else None
            return list(messages_by_ts.values()), True, retry_after
        rows = page.get("messages")
        if not isinstance(rows, list):
            return list(messages_by_ts.values()), True, None

        for message in rows:
            if not isinstance(message, dict) or message.get("type") != "message":
                continue
            if not _message_subtype_is_displayable(message):
                continue
            if isinstance(message.get("thread_ts"), str):
                # Thread replies need conversations.replies; do not invent a preview
                # from the parent message or claim the reply itself was fetched.
                if message["thread_ts"] != message.get("ts"):
                    partial = True
                    continue
            if message.get("user") == own_user_id:
                continue
            message_ts = parse_ts(message.get("ts"))
            if message_ts is None or message_ts <= read_ts:
                continue
            body = _plain_text(message.get("text"), 220)
            if not body:
                if message.get("files"):
                    body = "Shared a file"
                elif message.get("attachments"):
                    body = "Shared an attachment"
            ts_text = message.get("ts")
            messages_by_ts[ts_text] = {
                "ts": ts_text,
                "sort_ts": message_ts,
                "body": body,
            }

        metadata = page.get("response_metadata")
        next_cursor = metadata.get("next_cursor", "") if isinstance(metadata, dict) else ""
        if not next_cursor:
            if page.get("has_more") is True:
                partial = True
            return list(messages_by_ts.values()), partial, None
        if not isinstance(next_cursor, str) or next_cursor in seen_cursors:
            return list(messages_by_ts.values()), True, None
        seen_cursors.add(next_cursor)
        cursor = next_cursor
    return list(messages_by_ts.values()), True, None


def build_result(token: str) -> dict[str, Any]:
    deadline = time.monotonic() + TOTAL_BUDGET_SECONDS
    auth = api_call("auth.test", token)
    raw_scopes = auth.get("_oauth_scopes")
    if not isinstance(raw_scopes, str):
        raise SlackFailure("scope_unverified")
    scopes = frozenset(scope.strip() for scope in raw_scopes.split(",") if scope.strip())
    if scopes - {"identify"} != READ_ONLY_SCOPES:
        raise SlackFailure("scope_mismatch")
    own_user_id = auth.get("user_id")
    team_id = auth.get("team_id")
    if not isinstance(own_user_id, str) or not re.fullmatch(r"U[A-Z0-9]{7,31}", own_user_id):
        raise SlackFailure("invalid_user_identity")
    if not isinstance(team_id, str) or not WORKSPACE_ID_RE.fullmatch(team_id):
        raise SlackFailure("invalid_workspace_identity")

    conversations, partial, limited_retry_after = _fetch_conversations(token, deadline)
    if not conversations:
        if limited_retry_after is not None:
            return {
                "status": "limited",
                "count": 0,
                "alerts": [],
                "reason": "rate_limited",
                "retryAfter": limited_retry_after,
            }
        return {
            "status": "partial" if partial else "ok",
            "count": 0,
            "alerts": [],
            "reason": "conversation_list_incomplete" if partial else "",
        }

    metadata_by_id: dict[str, tuple[dict[str, Any], str, str, Decimal]] = {}
    info_budget = MAX_CONVERSATION_INFO_CALLS
    for channel in conversations:
        if time.monotonic() >= deadline or info_budget <= 0:
            partial = True
            break
        kind_and_title = _conversation_kind(channel)
        if kind_and_title is None or channel.get("is_archived") is True:
            continue
        kind, title = kind_and_title
        channel_id = channel["id"]
        info_budget -= 1
        try:
            info_payload = api_call("conversations.info", token, {"channel": channel_id})
        except SlackFailure as failure:
            if failure.reason == "rate_limited":
                limited_retry_after = failure.retry_after or 60
                break
            partial = True
            continue

        info = info_payload.get("channel")
        if not isinstance(info, dict):
            partial = True
            continue
        # A user-level read cursor is the proof that a message is unread.
        read_ts = parse_ts(info.get("last_read"))
        if read_ts is None:
            # A DM with an explicit zero is conclusively clear even without a cursor.
            if info.get("unread_count") == 0:
                continue
            partial = True
            continue
        latest = info.get("latest")
        latest_ts = parse_ts(latest.get("ts")) if isinstance(latest, dict) else None
        has_unread_count = isinstance(info.get("unread_count"), int) and info.get("unread_count", 0) > 0
        if latest_ts is not None and latest_ts <= read_ts and not has_unread_count:
            continue
        if info.get("unread_count") == 0:
            continue
        metadata_by_id[channel_id] = (info, kind, title, read_ts)

    candidates = sorted(
        metadata_by_id.items(),
        key=lambda item: parse_ts(
            item[1][0].get("latest", {}).get("ts")
            if isinstance(item[1][0].get("latest"), dict)
            else None
        ) or Decimal(0),
        reverse=True,
    )

    verified: list[dict[str, Any]] = []
    history_budget = [MAX_HISTORY_CALLS]
    for channel_id, (info, kind, title, read_ts) in candidates:
        try:
            unread_messages, channel_partial, history_retry_after = _collect_unread_messages(
                channel_id,
                read_ts,
                own_user_id,
                token,
                deadline,
                history_budget,
            )
        except SlackFailure as failure:
            if failure.reason == "rate_limited":
                limited_retry_after = failure.retry_after or 60
                break
            partial = True
            continue
        if channel_partial:
            partial = True
        if history_retry_after is not None:
            limited_retry_after = history_retry_after
        for message in unread_messages:
            verified.append(
                {
                    "channel": channel_id,
                    "title": title,
                    "kind": kind,
                    "ts": message["ts"],
                    "sort_ts": message["sort_ts"],
                    "body": message["body"],
                }
            )
        if history_retry_after is not None:
            break
        if history_budget[0] <= 0:
            if any(candidate_id != channel_id for candidate_id, _ in candidates):
                partial = True
            break

    verified.sort(key=lambda item: item["sort_ts"], reverse=True)
    alerts: list[dict[str, Any]] = []
    for item in verified[:DISPLAY_LIMIT]:
        if time.monotonic() >= deadline:
            partial = True
            break
        try:
            permalink_payload = api_call(
                "chat.getPermalink",
                token,
                {"channel": item["channel"], "message_ts": item["ts"]},
            )
        except SlackFailure as failure:
            if failure.reason == "rate_limited":
                limited_retry_after = failure.retry_after or 60
                break
            partial = True
            continue
        permalink = _validate_permalink(
            permalink_payload.get("permalink"),
            item["channel"],
            item["ts"],
            team_id,
        )
        if not permalink:
            partial = True
            continue
        alerts.append(
            {
                "title": item["title"],
                "body": item["body"],
                "kind": item["kind"],
                "ts": item["ts"],
                "url": permalink,
                "desktopUrl": (
                    f"slack://channel?team={team_id}&id={item['channel']}"
                    f"&message={item['ts']}"
                ),
            }
        )

    count = len(verified)
    if limited_retry_after is not None:
        limited_status = "partial" if count > 0 else "limited"
        return {
            "status": limited_status,
            "count": count,
            "alerts": alerts,
            "reason": "rate_limited",
            "retryAfter": limited_retry_after,
        }
    return {
        "status": "partial" if partial else "ok",
        "count": count,
        "alerts": alerts,
        "reason": "incomplete_scan" if partial else "",
    }


def _error_result(failure: SlackFailure) -> dict[str, Any]:
    status = "limited" if failure.reason == "rate_limited" else "error"
    if failure.reason in {
        "not_connected",
        "disconnected",
        "scope_unverified",
        "scope_mismatch",
        "missing_scope",
        "credential_store_unavailable",
    }:
        status = "disconnected"
    if failure.reason in {
        "not_connected",
        "disconnected",
        "scope_unverified",
        "scope_mismatch",
        "missing_scope",
        "credential_store_unavailable",
    }:
        status = "disconnected"
    result: dict[str, Any] = {
        "status": status,
        "count": 0,
        "alerts": [],
        "reason": failure.reason,
    }
    if failure.retry_after is not None:
        result["retryAfter"] = failure.retry_after
    return result


def main() -> int:
    result: dict[str, Any]
    try:
        token = get_token()
        result = build_result(token)
    except SlackFailure as failure:
        result = _error_result(failure)
    except Exception:
        # Keep credentials and response payloads out of logs and stdout.
        result = {
            "status": "error",
            "count": 0,
            "alerts": [],
            "reason": "unexpected_error",
        }
    try:
        sys.stdout.write(json.dumps(result, ensure_ascii=False, separators=(",", ":")) + "\n")
    except (BrokenPipeError, OSError):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
