"""Check both versions of the preview contract without contacting Slack."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import read_unreads as reader

channel = dict(id="C12345678", name="demo", is_channel=True, is_member=True,
               last_read="1700000000.000000", unread_count=1)
url = "https://demo.slack.com/archives/C12345678/p1700000001123456"
responses = {
    "auth.test": dict(_oauth_scopes=",".join(reader.READ_ONLY_SCOPES),
                      team_id="T12345678", user_id="U12345678"),
    "users.conversations": dict(channels=[channel]),
    "conversations.info": dict(channel=channel),
    "conversations.history": dict(messages=[dict(type="message", text="demo",
                                 ts="1700000001.123456", user="U98765432")]),
    "chat.getPermalink": dict(permalink=url),
}
reader.api_call = lambda method, *args: responses[method]
alert, = reader.build_result("demo")["alerts"]
assert alert["url"] == url
assert alert["desktopUrl"] == "slack://channel?team=T12345678&id=C12345678&message=1700000001.123456"
