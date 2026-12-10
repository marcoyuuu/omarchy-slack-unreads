import QtQuick
import Quickshell.Io

Item {
  id: root
  property var snapshot: ({ status: "disconnected", count: 0, alerts: [] })
  property double checkedAt: 0
  property double retryAt: 0
  property double nextRequestAt: 0
  property double clock: Date.now()
  readonly property bool busy: sync.running
  readonly property bool canRefresh: !busy && clock >= nextRequestAt
  readonly property bool inBackoff: clock < retryAt
  readonly property int automaticRefreshAge: 60000

  function refresh(manual) {
    clock = Date.now()
    if (!canRefresh) return
    if (!manual && clock - checkedAt < automaticRefreshAge) return
    sync.running = true
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 300000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Timer {
    interval: 1000
    running: root.clock < root.nextRequestAt
    repeat: true
    onTriggered: root.clock = Date.now()
  }

  Process {
    id: sync
    command: ["timeout", "110", "python3", "-B", Qt.resolvedUrl("read_unreads.py").toString().replace(/^file:\/\//, "")]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        let result
        try { result = JSON.parse(text) } catch (_) {}
        if (!result || !Array.isArray(result.alerts) || !Number.isInteger(result.count) || result.count < 0)
          result = { status: "error", count: 0, alerts: [] }
        root.snapshot = result
        root.clock = Date.now()
        root.checkedAt = result.status === "ok" || result.status === "partial" ? root.clock : 0
        const retryAfter = Number(result.retryAfter) || (result.status === "limited" ? 300 : 0)
        root.retryAt = retryAfter > 0 ? root.clock + retryAfter * 1000 : 0
        root.nextRequestAt = Math.max(root.retryAt,
          root.clock + (result.status === "disconnected" ? 0 : 5000))
      }
    }
  }
}
