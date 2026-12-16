import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Commons as Commons
import qs.Ui

Item {
  id: root
  required property var alerts
  required property bool available
  required property string countValue
  required property string statusText
  required property int countTotal
  required property bool partial
  required property bool canConnect
  property bool busy: false
  property bool canRefresh: false
  property string syncDetail: ""
  signal refreshRequested()
  signal openSlack()
  signal openThreads()
  signal openMessage(string url)
  signal connectSlack()

  readonly property int previewLimit: 6
  readonly property var previews: alerts.filter(alert => alert.title || alert.body).slice(0, previewLimit)
  readonly property bool mixedPreviews: previews.some(alert => alert.kind === "channel")
    && previews.some(alert => alert.kind === "direct" || alert.kind === "group")
  property string previewFilter: "all"
  readonly property var shownPreviews: !mixedPreviews || previewFilter === "all" ? previews
    : previews.filter(alert => previewFilter === "channels" ? alert.kind === "channel"
      : alert.kind === "direct" || alert.kind === "group")
  onPreviewFilterChanged: scroller.contentY = 0
  onMixedPreviewsChanged: if (!mixedPreviews) previewFilter = "all"
  readonly property int extra: Math.max(0, countTotal - previews.length)
  readonly property color foreground: Commons.Color.popups.text
  readonly property color surface: Commons.Color.popups.background
  readonly property color mutedText: Commons.Util.mix(foreground, surface, 0.22)
  readonly property color aubergine: "#4a154b"
  readonly property color brandInk: "#ffffff"
  readonly property color channelBlue: "#36c5f0"
  readonly property color directGreen: "#2eb67d"
  readonly property color otherYellow: "#ecb22e"
  readonly property color cardSurface: Commons.Util.mix(surface, aubergine, 0.14)
  readonly property color line: Commons.Util.mix(cardSurface, foreground, 0.18)

  implicitHeight: header.implicitHeight + footer.implicitHeight
    + Math.min(messagesColumn.implicitHeight, Commons.Style.space(440))
    + Commons.Style.space(24) + (filters.visible ? filters.implicitHeight + Commons.Style.space(8) : 0)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  component PlainLabel: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
  }

  component ActionButton: Button {
    horizontalPadding: Commons.Style.space(7)
    focusable: true
    foreground: root.foreground
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: if (enabled) clicked()
  }

  RowLayout {
    id: header
    width: parent.width
    spacing: Commons.Style.space(10)

    IconImage {
      implicitSize: Commons.Style.space(36)
      source: Quickshell.iconPath("slack")
      Accessible.ignored: true
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Commons.Style.space(3)
      RowLayout {
        spacing: Commons.Style.space(8)
        PlainLabel {
          text: strings.t("title")
          font.pixelSize: Commons.Style.font.subtitle
          font.bold: true
        }
        Rectangle {
          visible: root.available && (!root.partial || root.countTotal > 0)
          implicitHeight: count.implicitHeight + Commons.Style.space(4)
          implicitWidth: Math.max(implicitHeight, count.implicitWidth + Commons.Style.space(14))
          radius: height / 2
          color: root.countTotal ? "#8b3c85" : root.cardSurface
          PlainLabel {
            id: count
            anchors.centerIn: parent
            text: root.countValue
            color: root.countTotal ? root.brandInk : root.foreground
            font.bold: true
          }
        }
      }
      PlainLabel {
        Layout.fillWidth: true
        text: [root.statusText, root.syncDetail].filter(Boolean).join(width < Commons.Style.space(290) ? "\n" : "  ·  ")
        color: root.mutedText
        font.pixelSize: Commons.Style.font.bodySmall
        wrapMode: Text.Wrap
      }
    }

    ActionButton {
      visible: !root.canConnect
      enabled: root.canRefresh
      opacity: enabled || root.busy ? 1 : 0.55
      iconText: "󰑐"
      iconSpinning: root.busy
      horizontalPadding: Commons.Style.space(10)
      tooltipText: root.busy ? root.statusText : strings.t("refresh")
      Accessible.name: tooltipText
      onClicked: root.refreshRequested()
    }
  }

  RowLayout {
    id: filters
    anchors.top: header.bottom
    anchors.topMargin: Commons.Style.space(8)
    width: parent.width
    visible: root.available && root.mixedPreviews
    spacing: Commons.Style.space(3)

    PlainLabel {
      visible: filters.width >= Commons.Style.space(400)
      text: strings.t("previews")
      color: root.mutedText
      font.pixelSize: Commons.Style.font.bodySmall
    }

    Repeater {
      model: ["all", "channels", "dms"]
      delegate: ActionButton {
        required property string modelData
        Layout.fillWidth: true
        readonly property int total: root.previews.filter(item => modelData === "all"
          || (modelData === "channels" ? item.kind === "channel" : item.kind === "direct" || item.kind === "group")).length
        text: strings.t(modelData) + (filters.width >= Commons.Style.space(400) ? "  " + Commons.I18n.formatNumber(total) : "")
        selected: root.previewFilter === modelData
        bordered: selected
        horizontalPadding: Commons.Style.space(6)
        Accessible.checkable: true
        Accessible.checked: selected
        Accessible.name: strings.t("filterPreviews").arg(text)
        onClicked: root.previewFilter = modelData
      }
    }
  }

  Flickable {
    id: scroller
    anchors.top: filters.visible ? filters.bottom : header.bottom
    anchors.topMargin: Commons.Style.space(12)
    anchors.bottom: footer.top
    anchors.bottomMargin: Commons.Style.space(12)
    width: parent.width
    contentHeight: messagesColumn.implicitHeight
    contentWidth: width
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    WheelScroll { flickable: scroller }

    Rectangle {
      parent: scroller
      anchors.right: parent.right
      width: Commons.Style.space(3)
      height: scroller.height * scroller.visibleArea.heightRatio
      y: scroller.height * scroller.visibleArea.yPosition
      visible: scroller.contentHeight > scroller.height
      radius: width / 2
      color: root.mutedText
      opacity: 0.6
    }

    Column {
      id: messagesColumn
      width: scroller.width - Commons.Style.space(8)
      spacing: Commons.Style.space(root.canConnect ? 10 : 2)

      Rectangle {
        width: parent.width
        height: emptyLabel.implicitHeight + Commons.Style.space(32)
        visible: !root.available || root.previews.length === 0
        radius: Commons.Style.space(9)
        color: root.cardSurface
        border.color: root.line

        PlainLabel {
          id: emptyLabel
          anchors.centerIn: parent
          width: parent.width - Commons.Style.space(24)
          horizontalAlignment: Text.AlignHCenter
          text: root.busy && !root.available ? strings.t("loading") : root.available ? strings.t(root.countTotal ? "noPreviews" : root.partial ? "partialEmpty" : "empty") : strings.t(root.canConnect ? "setup" : "retry")
          color: root.mutedText
          wrapMode: Text.Wrap
        }
      }

      ActionButton {
        visible: root.canConnect
        anchors.horizontalCenter: parent.horizontalCenter
        text: strings.t("connect")
        bordered: true
        onActiveFocusChanged: if (activeFocus)
          scroller.contentY = Math.max(0, y + height - scroller.height)
        onClicked: root.connectSlack()
      }

      Repeater {
        model: root.available ? root.shownPreviews : []
        delegate: Rectangle {
          id: messageCard
          required property var modelData
          readonly property bool linkAvailable: typeof modelData.desktopUrl === "string" && modelData.desktopUrl !== ""
          activeFocusOnTab: linkAvailable
          readonly property string displayTitle: modelData.kind === "direct" && modelData.title === "Direct message" ? strings.t("direct")
            : modelData.kind === "group" && modelData.title === "Group direct message" ? strings.t("group") : modelData.title
          Accessible.role: linkAvailable ? Accessible.Link : Accessible.StaticText
          Accessible.name: displayTitle + " · " + modelData.body + " · " + timestamp.text
          onActiveFocusChanged: {
            if (!activeFocus) return
            if (y < scroller.contentY) scroller.contentY = y
            else if (y + height > scroller.contentY + scroller.height)
              scroller.contentY = Math.max(0, y + height - scroller.height)
          }
          Accessible.onPressAction: if (linkAvailable) root.openMessage(modelData.desktopUrl)
          Keys.onReturnPressed: if (linkAvailable) root.openMessage(modelData.desktopUrl)
          Keys.onEnterPressed: if (linkAvailable) root.openMessage(modelData.desktopUrl)
          Keys.onSpacePressed: if (linkAvailable) root.openMessage(modelData.desktopUrl)

          HoverHandler {
            id: hover
            enabled: messageCard.linkAvailable
            cursorShape: Qt.PointingHandCursor
          }

          TapHandler {
            id: tap
            enabled: messageCard.linkAvailable
            onTapped: root.openMessage(messageCard.modelData.desktopUrl)
          }

          width: messagesColumn.width
          height: Math.max(landmark.height, preview.implicitHeight) + Commons.Style.space(20)
          radius: Commons.Style.space(7)
          color: tap.pressed ? Commons.Util.mix(root.surface, root.foreground, 0.17)
            : hover.hovered || activeFocus ? Commons.Util.mix(root.surface, root.foreground, 0.09) : "transparent"
          border.color: activeFocus ? root.foreground : "transparent"

          Rectangle {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: preview.width
            height: 1
            color: Commons.Util.mix(root.surface, root.foreground, 0.14)
            visible: !messageCard.activeFocus && !hover.hovered
          }

          Rectangle {
            id: landmark
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: Commons.Style.space(10)
            width: Commons.Style.space(28)
            height: width
            radius: Commons.Style.space(7)
            readonly property color accent: modelData.kind === "channel" ? root.channelBlue
              : modelData.kind === "direct" ? root.directGreen : root.otherYellow
            color: Commons.Util.mix(root.aubergine, accent, 0.16)
            Accessible.ignored: true

            PlainLabel {
              anchors.centerIn: parent
              text: modelData.kind === "channel" ? "#" : modelData.kind === "direct" ? "󰀄" : "󰍩"
              color: landmark.accent
              font.pixelSize: Commons.Style.font.subtitle
              font.bold: true
            }
          }

          ColumnLayout {
            id: preview
            anchors.top: parent.top
            anchors.topMargin: Commons.Style.space(10)
            anchors.right: parent.right
            anchors.rightMargin: Commons.Style.space(10)
            anchors.left: landmark.right
            anchors.leftMargin: Commons.Style.space(9)
            spacing: Commons.Style.space(5)

            RowLayout {
              Layout.fillWidth: true
              spacing: Commons.Style.space(8)

              PlainLabel {
                Layout.fillWidth: true
                text: messageCard.displayTitle
                elide: Text.ElideRight
                font.bold: true
              }

              PlainLabel {
                id: timestamp
                readonly property date sent: new Date(modelData.ts * 1000)
                color: root.mutedText
                font.pixelSize: Commons.Style.font.bodySmall
                text: sent.toDateString() === new Date().toDateString()
                  ? sent.toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
                  : sent.toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
              }

              PlainLabel {
                visible: messageCard.linkAvailable
                text: ""
                color: hover.hovered ? root.foreground : root.mutedText
                Accessible.ignored: true
              }
            }

            PlainLabel {
              Layout.fillWidth: true
              visible: text !== ""
              text: modelData.body
              wrapMode: Text.Wrap
              maximumLineCount: 2
              elide: Text.ElideRight
              color: root.mutedText
            }
          }
        }
      }
      PlainLabel {
        width: parent.width
        visible: root.available && !root.partial && root.extra > 0 && root.previewFilter === "all"
        text: strings.tn("more", root.extra).arg(Commons.I18n.formatNumber(root.extra))
        horizontalAlignment: Text.AlignHCenter
        color: root.mutedText
      }
    }
  }

  RowLayout {
    id: footer
    anchors.bottom: parent.bottom
    width: parent.width
    spacing: Commons.Style.space(width < Commons.Style.space(290) ? 3 : 8)

    ActionButton {
      Layout.fillWidth: true
      Layout.preferredWidth: 1
      iconText: "󰍩"
      text: strings.t("threads")
      bordered: true
      onClicked: root.openThreads()
    }

    ActionButton {
      Layout.fillWidth: true
      Layout.preferredWidth: 1
      text: strings.t("open")
      iconText: "󰇮"
      foreground: root.brandInk
      background: root.aubergine
      accent: "#c888ca"
      bordered: true
      onClicked: root.openSlack()
    }
  }
}
