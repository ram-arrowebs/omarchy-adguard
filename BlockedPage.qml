import QtQuick
import qs.Commons
import qs.Ui

// The Blocked tab: the hosts AdGuard blocked most often in the last ten
// minutes or today. Read-only; nothing here changes AdGuard's rules.
Column {
  id: root

  property var widget
  property var adguard

  spacing: Style.space(10)

  // Heading for the list, with the period it covers chosen on the right.
  Item {
    width: parent.width
    height: period.height

    PanelSectionHeader {
      text: "Most blocked"
      foreground: root.widget.foreground
      fontFamily: root.widget.fontFamily
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }
    Segmented {
      id: period
      options: [
        {value: "recent", label: "Last 10 min"},
        {value: "today", label: "Today"}
      ]
      value: root.adguard.blockedWindow
      hasCursor: root.widget.cursorStop === "window"
      foreground: root.widget.foreground
      fontFamily: root.widget.fontFamily
      anchors.right: parent.right
      onChanged: function(value) { root.adguard.blockedWindow = value }
      onHovered: function(on) { if (on) root.widget.selectStop("window") }
    }
  }

  Text {
    textFormat: Text.PlainText
    width: parent.width
    visible: root.adguard.blockedDomains.length === 0
    text: !root.adguard.blockedLoaded ? "Reading AdGuard's log…"
          : root.adguard.blockedWindow === "today" ? "Nothing has been blocked today."
          : "Nothing was blocked in the last ten minutes."
    color: root.widget.dim
    font.family: root.widget.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }

  Column {
    width: parent.width
    spacing: Style.space(2)
    visible: root.adguard.blockedDomains.length > 0

    Repeater {
      model: root.adguard.blockedDomains
      Item {
        id: row
        required property var modelData
        width: root.width
        height: Math.max(host.implicitHeight, hits.implicitHeight) + Style.space(8)

        Text {
          id: host
          textFormat: Text.PlainText
          text: row.modelData.host
          color: root.widget.foreground
          font.family: root.widget.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideMiddle
          anchors.left: parent.left
          anchors.right: hits.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
        }
        Text {
          id: hits
          textFormat: Text.PlainText
          text: root.widget.grouped(row.modelData.count)
          color: root.widget.foreground
          font.family: root.widget.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }
  }

  Text {
    textFormat: Text.PlainText
    width: parent.width
    text: "To let a domain through, add @@||domain^ to AdGuard's user rules (user.txt) and restart the proxy."
    color: root.widget.dim
    font.family: root.widget.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
}
