import QtQuick
import QtQuick.Effects
import ".."

// The soft shadow under a cover or the player. Place it before what it lifts.
Item {
    id: root
    property real radius: Theme.r.card
    property real drop: Theme.px(10)
    property real strength: Theme.light ? 0.28 : 0.55

    Rectangle {
        id: shape
        anchors.fill: parent
        anchors.margins: 1
        radius: root.radius
        color: "#000000"
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: shape
        source: shape
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: root.strength
        shadowBlur: 1
        blurMax: 48
        shadowVerticalOffset: root.drop
    }
}
