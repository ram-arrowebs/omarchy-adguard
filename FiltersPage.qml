import QtQuick
import qs.Commons
import qs.Ui

// The Filters tab: how fresh the filter lists are, a button that has AdGuard
// fetch newer ones, and a switch for every installed list under AdGuard's own
// group headings. The list scrolls when it is taller than the panel allows.
Column {
  id: root

  property var widget
  property var adguard

  spacing: Style.space(12)

  // Scrolls the list so the row the keyboard cursor is on is fully in view.
  function reveal() {
    var match = /^filter:([0-9]+)$/.exec(widget.cursorStop)
    if (!match) return
    for (var i = 0; i < adguard.filters.length; i++) {
      if (adguard.filters[i].id !== Number(match[1])) continue
      var item = rows.itemAt(i)
      if (!item) return
      if (item.y < flick.contentY) flick.contentY = item.y
      else if (item.y + item.height > flick.contentY + flick.height) flick.contentY = item.y + item.height - flick.height
      return
    }
  }
  Connections {
    target: root.widget
    function onCursorStopChanged() { root.reveal() }
  }

  Item {
    width: parent.width
    height: Math.max(summary.implicitHeight, checkButton.implicitHeight)

    Column {
      id: summary
      anchors.left: parent.left
      anchors.right: checkButton.left
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: root.adguard.filterCount < 0 ? "Filter lists unavailable"
              : root.adguard.filterCount + " of " + root.adguard.filters.length + " lists on"
        color: root.widget.foreground
        font.family: root.widget.fontFamily
        font.pixelSize: Style.font.body
      }
      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: root.adguard.checkingUpdates ? "Checking AdGuard for newer rules…" : root.widget.filtersText
        color: root.widget.dim
        font.family: root.widget.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
      }
    }

    Button {
      id: checkButton
      text: "Check"
      iconText: String.fromCodePoint(0xF06B0)
      iconSpinning: root.adguard.checkingUpdates
      enabled: root.adguard.cliPath !== "" && root.adguard.actionStatus === ""
      hasCursor: root.widget.cursorStop === "check"
      foreground: root.widget.foreground
      fontFamily: root.widget.fontFamily
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      onHovered: function(on) { if (on) root.widget.selectStop("check") }
      onClicked: root.adguard.checkUpdates()
    }
  }

  PanelSeparator {
    width: parent.width
    foreground: root.widget.foreground
    visible: root.adguard.filters.length > 0
  }

  Flickable {
    id: flick
    width: parent.width
    height: Math.min(list.implicitHeight, Style.space(380))
    visible: root.adguard.filters.length > 0
    contentWidth: width
    contentHeight: list.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
      id: list
      width: flick.width - (scrollbar.visible ? Style.space(10) : 0)
      spacing: Style.space(2)

      Repeater {
        id: rows
        model: root.adguard.filters
        Column {
          id: entry
          required property var modelData
          required property int index
          readonly property bool startsGroup: index === 0 || root.adguard.filters[index - 1].group !== modelData.group
          width: list.width
          spacing: Style.space(2)

          PanelSectionHeader {
            width: parent.width
            visible: entry.startsGroup && entry.modelData.group !== ""
            text: entry.modelData.group
            foreground: root.widget.foreground
            fontFamily: root.widget.fontFamily
            topPadding: entry.index === 0 ? Math.ceil(fontSize * 0.15) : Style.space(8)
            bottomPadding: Style.space(2)
          }

          SettingSwitch {
            width: parent.width
            title: entry.modelData.title
            checked: root.adguard.filterOn(entry.modelData)
            busy: root.adguard._filterPending === entry.modelData.id
            available: root.adguard.cliPath !== "" && (root.adguard.actionStatus === "" || busy)
            hasCursor: root.widget.cursorStop === "filter:" + entry.modelData.id
            cursorPad: Style.space(3)
            foreground: root.widget.foreground
            dim: root.widget.dim
            fontFamily: root.widget.fontFamily
            onHovered: function(on) { if (on) root.widget.selectStop("filter:" + entry.modelData.id) }
            onToggled: root.adguard.toggleFilter(entry.modelData.id)
          }
        }
      }
    }

    // A thin position marker; the list scrolls by wheel, drag or the cursor.
    Rectangle {
      id: scrollbar
      visible: flick.contentHeight > flick.height + 1
      width: Style.space(3)
      radius: width / 2
      color: root.widget.foreground
      opacity: 0.35
      x: flick.width - width
      y: flick.contentY + flick.contentY / flick.contentHeight * flick.height
      height: Math.max(Style.space(24), flick.height / flick.contentHeight * flick.height)
    }
  }

  Text {
    textFormat: Text.PlainText
    width: parent.width
    visible: root.adguard.filters.length === 0
    text: "AdGuard's filter lists could not be read."
    color: root.widget.dim
    font.family: root.widget.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
}
