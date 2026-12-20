import QtQuick
import QtQuick.Shapes
import ".."

// Something is on its way. Turns only while it is seen.
Item {
    id: root
    property real size: Theme.z.iconM
    property color color: Theme.c.onDim
    implicitWidth: size
    implicitHeight: size

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: Math.max(1.5, root.size / 10)
            strokeColor: root.color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.size / 2
                centerY: root.size / 2
                radiusX: root.size * 0.4
                radiusY: root.size * 0.4
                startAngle: -90
                sweepAngle: 270
            }
        }
        RotationAnimation on rotation {
            from: 0
            to: 360
            duration: 900
            loops: Animation.Infinite
            running: root.visible && !Theme.still
        }
    }
}
