import QtQuick
import Quickshell
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "yu.slack-inbox"

  property bool popupOpen: false
  readonly property var source: bar?.shell?.serviceFor(moduleName) ?? null
  readonly property var snapshot: source?.snapshot ?? ({ status: "disconnected", count: 0, alerts: [] })
  readonly property bool wrongToken: snapshot.reason === "scope_mismatch" || snapshot.reason === "scope_unverified"
  readonly property bool busy: source?.busy ?? false
  readonly property bool available: snapshot.status === "ok" || snapshot.status === "partial"
  readonly property string statusKey: busy ? "syncing" : available
    ? (snapshot.status === "partial" ? "partial" : "unread")
    : (snapshot.status === "limited" ? "limited" : wrongToken ? "wrongToken" : snapshot.status === "error" ? "unavailable" : "disconnected")
  readonly property string statusText: strings.t(statusKey)
  readonly property string countLabel: (snapshot.status === "partial" ? "≥" : "")
    + Commons.I18n.formatNumber(snapshot.count)
  readonly property string syncDetail: busy || !source ? "" : source.inBackoff
    ? strings.t("retryAt").arg(formatTime(source.retryAt))
    : available && source.checkedAt > 0 ? strings.t("lastChecked").arg(formatTime(source.checkedAt)) : ""

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function close() { popupOpen = false }

  function formatTime(timestamp) {
    return new Date(timestamp).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
  }

  function toggle() {
    popupOpen = !popupOpen
    if (popupOpen) source?.refresh()
  }

  function launchAfterClose(args) {
    close()
    // Wait for the popup to release the compositor's focus grab.
    launcher.command = args
    launcher.restart()
  }

  Timer {
    id: launcher
    interval: 300
    property var command: []
    onTriggered: Quickshell.execDetached(command)
  }

  function localPath(file) {
    return Qt.resolvedUrl(file).toString().replace(/^file:\/\//, "")
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    labelText: root.available && !root.vertical && root.snapshot.count > 0 ? root.countLabel : ""
    tooltipText: strings.t("title") + " · " + (root.available && (root.snapshot.status !== "partial" || root.snapshot.count > 0)
      ? root.countLabel + " · " + root.statusText
      : root.statusText)
    Accessible.role: Accessible.Button
    Accessible.name: tooltipText
    Accessible.onPressAction: root.toggle()
    onPressed: function(button) {
      if (button === Qt.LeftButton) root.toggle()
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: fittedContentWidth(Commons.Style.space(440))
    contentHeight: fittedContentHeight(inbox.implicitHeight)

    Inbox {
      id: inbox
      anchors.fill: parent
      alerts: root.available ? root.snapshot.alerts : []
      available: root.available
      countValue: root.countLabel
      statusText: root.statusText
      countTotal: root.snapshot.count
      partial: root.snapshot.status === "partial"
      syncDetail: root.syncDetail
      busy: root.busy
      canRefresh: root.source?.canRefresh ?? false
      onRefreshRequested: root.source?.refresh(true)
      canConnect: !root.busy && root.snapshot.status === "disconnected"
      onOpenThreads: root.launchAfterClose([root.localPath("open-view"), "threads"])
      onOpenSlack: root.launchAfterClose([root.localPath("open-unreads")])
      onConnectSlack: {
        if (root.wrongToken) root.launchAfterClose(["xdg-open", "https://api.slack.com/apps"])
        else root.launchAfterClose(["python3", "-B", root.localPath("open_setup.py")])
      }
      onOpenMessage: function(url) {
        if (!/^slack:\/\/channel\?team=T[A-Z0-9]+&id=[CDG][A-Z0-9]+&message=[0-9]{1,16}\.[0-9]{1,6}$/.test(url)) return
        root.launchAfterClose([root.localPath("open-view"), "message", url])
      }
    }
  }
}
