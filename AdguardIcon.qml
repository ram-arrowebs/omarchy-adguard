import QtQuick
import QtQuick.Shapes

// The shield, drawn as vector paths instead of a font glyph so its edges stay
// sharp at any bar size and display scale. Three faces: a solid shield with a
// check cut out while blocking, a hollow struck-through shield while stopped,
// and a solid shield with an exclamation mark cut out when the service failed.
//
// Each face is one filled path: the shield, with cut-outs wound the other way
// round. Nothing overlaps, so a dimmed icon has no darker patches. The strike
// is not drawn; it is what is left between the two halves cut from the shield.
Item {
  id: root

  property real iconSize: 16
  property color color: "white"
  property string face: "on"                 // on | off | failed

  // The artwork is laid out in an 18 x 20 box and fills this item exactly.
  readonly property real unit: iconSize / 20
  width: 18 * unit
  height: iconSize
  implicitWidth: width
  implicitHeight: height

  readonly property string shield: "M9 0 C12.2 0 15.1 0.6 17.7 1.7 C18 7 17.7 10.6 16.2 13.6 C14.6 16.5 12.1 18.5 9 20 C5.9 18.5 3.4 16.5 1.8 13.6 C0.3 10.6 0 7 0.3 1.7 C2.9 0.6 5.8 0 9 0 Z"
  readonly property string check: "M3.87 10.1 L7.95 14.3 L14.27 6.95 L12.53 5.45 L7.85 10.9 L5.53 8.5 Z"
  readonly property string halves: "M2.2 2.96 C2.11 3 2.03 3.03 1.94 3.07 C1.7 7.36 1.94 10.27 3.16 12.7 C4.46 15.04 6.49 16.66 9 17.88 C10.34 17.23 11.54 16.46 12.57 15.54 Z M13.75 14.3 C14.16 13.81 14.52 13.27 14.84 12.7 C16.06 10.27 16.3 7.36 16.06 3.07 C13.95 2.19 11.6 1.7 9 1.7 C7.19 1.7 5.5 1.94 3.92 2.38 Z"
  readonly property string bang: "M7.85 11.4 L10.15 11.4 L10.15 4.6 L7.85 4.6 Z M7.85 15.6 L10.15 15.6 L10.15 13.3 L7.85 13.3 Z"

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      fillColor: root.color
      fillRule: ShapePath.WindingFill
      strokeColor: "transparent"
      strokeWidth: 0
      scale: Qt.size(root.unit, root.unit)
      PathSvg {
        path: root.shield + " " + (root.face === "off" ? root.halves
                                   : root.face === "failed" ? root.bang : root.check)
      }
    }
  }
}
