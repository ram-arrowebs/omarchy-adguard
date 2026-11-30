import QtQuick
import qs.Commons

// The panel's main tabs: equal-width labels over a hairline, the current one
// in full colour with an accent bar under it. Deliberately not buttons, so
// the smaller choices inside a tab cannot be mistaken for more tabs.
Item {
  id: root

  property var options: []                   // [{value, label}]
  property string value: ""
  property color foreground: Color.foreground
  property color accent: Color.accent
  property string fontFamily: Style.font.family

  signal changed(string value)

  implicitHeight: Style.space(34)
  height: implicitHeight

  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: 1
    color: root.foreground
    opacity: 0.18
  }

  Row {
    anchors.fill: parent

    Repeater {
      model: root.options
      Item {
        id: tab
        required property var modelData
        readonly property bool current: modelData.value === root.value
        width: root.width / Math.max(1, root.options.length)
        height: root.height

        Text {
          textFormat: Text.PlainText
          text: tab.modelData.label
          color: root.foreground
          opacity: tab.current ? 1.0 : (pointer.containsMouse ? 0.85 : 0.55)
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: tab.current
          anchors.centerIn: parent
        }

        Rectangle {
          visible: tab.current
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: Math.max(2, Style.space(2))
          color: root.accent
        }

        MouseArea {
          id: pointer
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.changed(tab.modelData.value)
        }
      }
    }
  }
}
