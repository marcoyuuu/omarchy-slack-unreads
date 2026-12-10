import getpass
import json
import re
import subprocess
import sys
import warnings
from pathlib import Path
from urllib.parse import urlencode


def open_setup():
    manifest = json.loads(Path(__file__).with_name("slack-app-manifest.json").read_text())
    query = urlencode({"new_app": 1, "manifest_json": json.dumps(manifest, separators=(",", ":"))})
    subprocess.run(["xdg-open", "https://api.slack.com/apps?" + query], check=True)


def store_token():
    if not sys.stdin.isatty():
        raise SystemExit("Run --store in a private terminal.")
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", getpass.GetPassWarning)
            token = getpass.getpass("Slack User OAuth Token (hidden): ").strip()
    except (getpass.GetPassWarning, EOFError, KeyboardInterrupt):
        raise SystemExit("Could not read the token securely. Use a private terminal with echo control.") from None
    if not re.fullmatch(r"(?:xoxe\.)?xoxp-[A-Za-z0-9_.=-]{10,500}", token):
        raise SystemExit("Invalid User OAuth Token. Use the xoxp- token from OAuth & Permissions.")
    subprocess.run(
        ["secret-tool", "store", "--label=Omarchy Slack Unreads", "service", "yu.slack-inbox", "key", "user-token"],
        input=token, text=True, check=True, timeout=60,
    )
    print("Saved to the local keyring. Reopen Slack Unreads to sync.")


if __name__ == "__main__":
    if sys.argv[1:] == ["--store"]:
        store_token()
    elif not sys.argv[1:]:
        open_setup()
    else:
        raise SystemExit("Usage: open_setup.py [--store]")
