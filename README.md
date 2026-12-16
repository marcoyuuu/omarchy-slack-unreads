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

Run these commands from the folder containing this README. If the plugin ID is already installed, use that copy and proceed to **Connect Slack**.

```bash
plugin_dir="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/yu.slack-inbox"
if [[ ! -e $plugin_dir && ! -L $plugin_dir ]]; then
  mkdir -p "$plugin_dir/i18n"
  cp -p Inbox.qml Service.qml SlackAlerts.qml manifest.json open-unreads open-view open_setup.py read_unreads.py slack-app-manifest.json "$plugin_dir/"
  cp -p i18n/{en,es}.json "$plugin_dir/i18n/"
  omarchy plugin validate "$plugin_dir" && omarchy bar put yu.slack-inbox --section right
fi
```

## Updating

For a manual installation, first validate the new checkout with `omarchy plugin validate "$PWD"` and confirm both `open-view` and `open-unreads` are executable. Move the old plugin directory outside the plugins folder as a backup so the directory guard lets the new copy install. Repeat the local checkout steps with the new files. If copying fails or either helper is missing, move the incomplete copy aside and restore your backup. Keep the existing keyring entry.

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
