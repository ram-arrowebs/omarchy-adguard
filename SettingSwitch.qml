import QtQuick
import qs.Commons
import qs.Ui

// One setting in the panel: a title and a caption on the left, a switch on
// the right.
Item {
  id: root

  property string title: ""
  property string caption: ""
  property bool checked: false
  property bool available: true
  property bool busy: false
  property bool hasCursor: false
  property color foreground: Color.foreground
  property color dim: Qt.darker(foreground, 1.55)
  property string fontFamily: Style.font.family
  // Space around the switch for its cursor ring; list rows use less.
  property int cursorPad: Style.space(6)

  signal toggled()
  signal hovered(bool on)

  implicitHeight: Math.max(label.implicitHeight, toggle.implicitHeight)
  height: implicitHeight

  Column {
    id: label
    anchors.left: parent.left
    anchors.right: toggle.left
    anchors.rightMargin: Style.space(12)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)
    Text {
      textFormat: Text.PlainText
      width: parent.width
      text: root.title
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
    }
    Text {
      textFormat: Text.PlainText
      width: parent.width
      visible: root.caption !== ""
      text: root.caption
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
    }
  }

  ToggleSwitch {
    id: toggle
    enabled: root.available
    checked: root.checked
    busy: root.busy
    hasCursor: root.hasCursor
    cursorPad: root.cursorPad
    foreground: root.foreground
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    onHovered: function(on) { root.hovered(on) }
    onToggled: root.toggled()
  }
}
