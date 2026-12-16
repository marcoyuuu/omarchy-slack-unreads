# Slack Unreads for Omarchy

Slack Unreads adds a counter and a popup to the Omarchy bar. The popup shows up to six recent unread-message previews from channels and DMs. Click a preview to send a native message link to Slack Desktop. Slack controls whether the conversation scrolls to the exact message.

![Slack inbox with fictional channel and direct message previews](preview.png)

The bar hides the number when there are no unread messages. Open the Slack icon to check sync status or refresh. Filter counts cover the previews shown, while the badge counts all confirmed unread messages. Use **Threads** or **Unreads** to jump to the corresponding view in the most recently focused Slack window.

If Slack is closed, either shortcut launches Slack. Once the workspace loads, select the view again. The tests check native link construction and simulate shortcut dispatch. Exact message positioning in Slack Desktop remains unverified.

## Requirements

- Omarchy 4.6.1 with the Quickshell bar.
- Python 3, `xdg-open`, and `secret-tool` (Arch package `libsecret`) with an unlocked Secret Service keyring.
- Permission to install a custom Slack app in the workspace you want to check.
- Slack Desktop with the `slack.desktop` launcher, `gtk-launch`, `hyprctl repl` with the Hyprland Lua API. Previews use native Slack links. Threads and Unreads focus a Slack window (class `slack`, case-insensitive) and send Ctrl+Shift+T or Ctrl+Shift+A. Browser-only Slack setups cannot open these destinations.

## Install

```bash
omarchy plugin add https://github.com/marcoyuuu/omarchy-slack-unreads.git --enable
```

The panel has a **Connect Slack** button, and the setup steps below use your own Slack app.

### Install from a local checkout

From the checkout, prepare a complete copy outside the live plugins folder. Stop on any error. Use these steps for a new manual install or to replace a manual copy. Keep Git-managed installs on the update path below.

```bash
(
  set -eu
  config="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
  mkdir -p "$config/plugins"
  stage=$(mktemp -d "$config/slack-stage.XXXXXXXX")
  echo "Staging directory $stage"
  candidate="$stage/yu.slack-inbox"
  mkdir -p "$candidate/i18n"
  cp -p Inbox.qml Service.qml SlackAlerts.qml manifest.json open-unreads open-view open_setup.py read_unreads.py slack-app-manifest.json "$candidate/"
  cp -p i18n/{en,es}.json "$candidate/i18n/"
  test -x "$candidate/open-view"
  test -x "$candidate/open-unreads"
  omarchy plugin validate "$candidate"
)
```

After successful validation, use a file manager to move any existing manual `yu.slack-inbox` folder from the plugins directory to a separate backup directory. Move the staged `yu.slack-inbox` folder into the plugins directory without merging folders. For a new install, run `omarchy bar put yu.slack-inbox --section right`. Restart the shell and check that the popup opens. If the move, registration or activation fails, move the replacement back to staging, restore the backup to its original path if present and restart the shell. Keep the existing keyring entry.

## Updating

For a manual installation, repeat the staged installation above. Keep the backup until the new version works.

For a Git-managed install, back up local work first. Omarchy can discard edits when rolling back a failed validation. Run `git -C "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/yu.slack-inbox" status --short` and proceed only if it succeeds with no output. Then run `omarchy plugin update yu.slack-inbox`.

Restart the shell with `omarchy restart shell` after updating or rolling back so the widget and helpers run the same version. Previews from a cached 2.0 scan are read-only until the next refresh. A 2.0 widget uses its original HTTPS behavior until reloaded.

## Connect Slack

1. Open [Your Apps](https://api.slack.com/apps), select **Create New App**, then **Paste a manifest**. Paste the contents of [slack-app-manifest.json](slack-app-manifest.json) into the JSON editor.
2. Select your workspace, review the user permissions, and create the app. If Slack did not install it during creation, open **OAuth & Permissions**, select **Install to Workspace**, and approve the installation. If your workspace restricts custom apps, follow its approval process.
3. In **OAuth & Permissions**, copy the **User OAuth Token**. The supported token is the one beginning with `xoxp-` or `xoxe.xoxp-`. This setup uses Slack's own installation page and a user token. It requires no OAuth callback server, Slack CLI, bot token, or App Configuration Token.
4. In a private terminal, run the command below and paste the token at the hidden prompt. The helper saves it in the desktop keyring. You can then clear your clipboard.
5. Open the Slack panel and select **Refresh**, or reopen it after linking for the first time.

```bash
python3 "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/yu.slack-inbox/open_setup.py" --store
```

The manifest requests `read` and `history` user scopes for public channels, private channels, DMs and group DMs. Slack scopes the token to the authorizing user and workspace. [Slack app manifests](https://docs.slack.dev/reference/app-manifest/) · [Slack OAuth](https://docs.slack.dev/authentication/installing-with-oauth/) · [Slack token types](https://docs.slack.dev/authentication/tokens/)

## What the counter covers

The plugin checks messages after Slack's conversation read marker and asks Slack to exclude muted channels. A count prefixed with `≥` is a lower bound because the scan was incomplete. The popup shows top-level messages and can filter the loaded previews by channels or DMs. Slack's own **Unreads** view is the reference for filters and thread state outside that coverage. [Slack conversations API](https://docs.slack.dev/reference/methods/users.conversations/) · [Slack Unreads](https://slack.com/help/articles/226410907-View-all-your-unread-messages)

## Disconnect and remove

Remove the plugin from the bar and clear the keyring entry.

```bash
omarchy plugin disable yu.slack-inbox
secret-tool clear service yu.slack-inbox key user-token
omarchy plugin remove yu.slack-inbox
```

Uninstall the custom app in [Slack app settings](https://api.slack.com/apps) if you no longer need the Slack authorization.
