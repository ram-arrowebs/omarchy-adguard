import QtQuick
import qs.Commons
import qs.Ui

// The Blocked tab: the hosts AdGuard blocked most often in the last ten
// minutes or today, each with a button that allows it, and the hosts already
// allowed, each with a button that switches the rule off again.
Column {
  id: root

  property var widget
  property var adguard

  spacing: Style.space(10)

  readonly property bool idle: adguard.actionStatus === ""
  function isAllowed(host) { return adguard.allowedDomains.indexOf(host) >= 0 }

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
        readonly property bool allowed: root.isAllowed(modelData.host)
        width: root.width
        height: allowButton.implicitHeight

        Text {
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
          anchors.right: allowButton.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
        }
        Button {
          id: allowButton
          text: row.allowed ? "Allowed" : "Allow"
          enabled: !row.allowed && root.idle
          hasCursor: root.widget.cursorStop === "allow:" + row.modelData.host
          foreground: root.widget.foreground
          fontFamily: root.widget.fontFamily
          fontSize: Style.font.caption
          verticalPadding: Style.space(4)
          bordered: true
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          onHovered: function(on) { if (on) root.widget.selectStop("allow:" + row.modelData.host) }
          onClicked: root.adguard.allow(row.modelData.host)
        }
      }
    }
  }

  PanelSeparator {
    width: parent.width
    foreground: root.widget.foreground
    visible: root.adguard.allowedDomains.length > 0
  }

  PanelSectionHeader {
    width: parent.width
    visible: root.adguard.allowedDomains.length > 0
    text: "Allowed"
    foreground: root.widget.foreground
    fontFamily: root.widget.fontFamily
  }

  Column {
    width: parent.width
    spacing: Style.space(2)
    visible: root.adguard.allowedDomains.length > 0

    Repeater {
      model: root.adguard.allowedDomains
      Item {
        id: allowedRow
        required property string modelData
        width: root.width
        height: removeButton.implicitHeight

        Text {
          textFormat: Text.PlainText
          text: allowedRow.modelData
          color: root.widget.foreground
          font.family: root.widget.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideMiddle
          anchors.left: parent.left
          anchors.right: removeButton.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
        }
        Button {
          id: removeButton
          text: "Remove"
          enabled: root.idle
          hasCursor: root.widget.cursorStop === "unallow:" + allowedRow.modelData
          foreground: root.widget.foreground
          fontFamily: root.widget.fontFamily
          fontSize: Style.font.caption
          verticalPadding: Style.space(4)
          bordered: true
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          onHovered: function(on) { if (on) root.widget.selectStop("unallow:" + allowedRow.modelData) }
          onClicked: root.adguard.unallow(allowedRow.modelData)
        }
      }
    }
  }

  Text {
    textFormat: Text.PlainText
    width: parent.width
    text: "Allowing a domain adds one rule to AdGuard's user rules; removing it turns that rule into a comment. Both restart the proxy."
    color: root.widget.dim
    font.family: root.widget.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
}
