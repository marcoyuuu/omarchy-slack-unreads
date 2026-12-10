import QtQuick
import QtQuick.Layouts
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
  property bool canRefresh: false
  property string syncDetail: ""
  signal refreshRequested()
  signal openSlack()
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
  onMixedPreviewsChanged: if (!mixedPreviews) previewFilter = "all"
  readonly property int extra: Math.max(0, countTotal - previews.length)
  readonly property color foreground: Commons.Color.popups.text
  readonly property color surface: Commons.Color.popups.background
  readonly property color mutedText: Commons.Util.mix(foreground, surface, 0.22)
  readonly property color aubergine: "#4a154b"
  readonly property color brandInk: "#ffffff"
  readonly property color brandMuted: "#efdaef"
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

  Rectangle {
    id: header
    width: parent.width
    height: implicitHeight
    implicitHeight: heading.implicitHeight + Commons.Style.space(28)
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: "#351036" }
      GradientStop { position: 1; color: root.aubergine }
    }
    border.color: "#7c427e"
    radius: Commons.Style.space(13)
    Accessible.role: Accessible.Grouping
    Accessible.name: countBadge.visible ? root.countValue + " · " + root.statusText : root.statusText

    RowLayout {
      id: heading
      anchors.fill: parent
      anchors.margins: Commons.Style.space(12)
      spacing: Commons.Style.space(11)

      Rectangle {
        Layout.preferredWidth: Commons.Style.space(44)
        Layout.preferredHeight: width
        radius: Commons.Style.space(10)
        color: root.brandInk

        PlainLabel {
          anchors.centerIn: parent
          text: "󰂚"
          color: root.aubergine
          font.pixelSize: Commons.Style.space(24)
          Accessible.ignored: true
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Commons.Style.space(2)

        PlainLabel {
          text: strings.t("title")
          color: root.brandInk
          font.pixelSize: Math.round(Commons.Style.font.subtitle * 1.2)
          font.bold: true
        }

        PlainLabel {
          Layout.fillWidth: true
          text: root.statusText
          color: root.brandMuted
          wrapMode: Text.Wrap
        }

        PlainLabel {
          Layout.fillWidth: true
          visible: text !== ""
          text: root.syncDetail
          color: root.brandMuted
          font.pixelSize: Commons.Style.font.bodySmall
          wrapMode: Text.Wrap
        }
      }

      Rectangle {
        id: countBadge
        visible: root.available && (!root.partial || root.countTotal > 0)
        Layout.preferredWidth: Math.max(Commons.Style.space(44), count.implicitWidth + Commons.Style.space(18))
        Layout.preferredHeight: Commons.Style.space(38)
        radius: Commons.Style.space(10)
        color: "#6b306c"
        border.color: "#9b609c"

        PlainLabel {
          id: count
          anchors.centerIn: parent
          text: root.countValue
          color: root.brandInk
          font.pixelSize: Math.round(Commons.Style.font.subtitle * 1.45)
          font.bold: true
          Accessible.ignored: true
        }
      }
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
      Layout.fillWidth: true
      text: strings.t("previews")
      font.bold: true
      elide: Text.ElideRight
    }

    Repeater {
      model: ["all", "channels", "dms"]
      delegate: ActionButton {
        required property string modelData
        text: strings.t(modelData)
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

    Column {
      id: messagesColumn
      width: parent.width
      spacing: Commons.Style.space(7)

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
          text: root.available ? strings.t(root.countTotal ? "noPreviews" : root.partial ? "partialEmpty" : "empty") : strings.t(root.canConnect ? "setup" : "retry")
          color: root.mutedText
          wrapMode: Text.Wrap
        }
      }

      Repeater {
        model: root.available ? root.shownPreviews : []
        delegate: Rectangle {
          id: messageCard
          required property var modelData
          readonly property bool linkAvailable: typeof modelData.url === "string" && modelData.url !== ""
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
          Accessible.onPressAction: if (linkAvailable) root.openMessage(modelData.url)
          Keys.onReturnPressed: if (linkAvailable) root.openMessage(modelData.url)
          Keys.onEnterPressed: if (linkAvailable) root.openMessage(modelData.url)
          Keys.onSpacePressed: if (linkAvailable) root.openMessage(modelData.url)

          HoverHandler {
            id: hover
            enabled: messageCard.linkAvailable
            cursorShape: Qt.PointingHandCursor
          }

          TapHandler {
            enabled: messageCard.linkAvailable
            onTapped: root.openMessage(messageCard.modelData.url)
          }

          width: messagesColumn.width
          height: Math.max(landmark.height, preview.implicitHeight) + Commons.Style.space(20)
          radius: Commons.Style.space(9)
          color: hover.hovered || activeFocus
            ? Commons.Util.mix(root.cardSurface, root.aubergine, 0.28) : root.cardSurface
          border.color: hover.hovered || activeFocus ? "#c888ca" : root.line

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
                text: "󰏌"
                color: root.mutedText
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
      visible: !root.canConnect
      enabled: root.canRefresh
      opacity: enabled ? 1 : 0.55
      text: strings.t("refresh")
      iconText: "󰑐"
      bordered: true
      onClicked: root.refreshRequested()
    }

    ActionButton {
      visible: root.canConnect
      text: strings.t("connect")
      foreground: root.foreground
      bordered: true
      onClicked: root.connectSlack()
    }

    Item { Layout.fillWidth: true }

    ActionButton {
      text: strings.t("open")
      iconText: "󰏌"
      foreground: root.brandInk
      background: root.aubergine
      accent: "#c888ca"
      bordered: true
      onClicked: root.openSlack()
    }
  }
}
