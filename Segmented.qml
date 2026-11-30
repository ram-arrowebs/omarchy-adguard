import QtQuick
import qs.Commons

// A small either-or control inside a tab: one outlined box split into
// segments, the chosen one filled. Sized like a caption so it reads as a
// filter on the list beside it, not as navigation.
Item {
  id: root

  property var options: []                   // [{value, label}]
  property string value: ""
  property bool hasCursor: false
  property color foreground: Color.foreground
  property color accent: Color.accent
  property string fontFamily: Style.font.family

  signal changed(string value)
  signal hovered(bool on)

  implicitWidth: segments.implicitWidth + 2
  implicitHeight: Style.space(22)
  width: implicitWidth
  height: implicitHeight

  Row {
    id: segments
    x: 1
    height: parent.height

    Repeater {
      model: root.options
      Item {
        id: segment
        required property var modelData
        readonly property bool current: modelData.value === root.value
        width: label.implicitWidth + Style.space(16)
        height: segments.height

        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          color: root.foreground
          opacity: segment.current ? 0.22 : (pointer.containsMouse ? 0.08 : 0)
        }
        Text {
          id: label
          textFormat: Text.PlainText
          text: segment.modelData.label
          color: root.foreground
          opacity: segment.current ? 1.0 : 0.6
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          anchors.centerIn: parent
        }
        MouseArea {
          id: pointer
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onContainsMouseChanged: root.hovered(containsMouse)
          onClicked: root.changed(segment.modelData.value)
        }
      }
    }
  }

  Rectangle {
    anchors.fill: parent
    color: "transparent"
    border.width: 1
    border.color: root.hasCursor ? root.accent : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.35)
  }
}
