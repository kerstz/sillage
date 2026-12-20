import QtQuick
import QtQuick.Effects
import "ui"

// The ground of the now playing page: the cover itself, blurred until only its
// colours are left, under a dark veil. The veil keeps white text above a 4.5
// to 1 contrast even over a white cover.
Item {
    id: root
    property string source: ""
    readonly property bool tinted: root.source !== "" && small.status !== Image.Error
    clip: true

    Rectangle {
        anchors.fill: parent
        color: root.tinted ? "#1c1c1f" : Theme.c.bg
    }
    Image {
        id: small
        width: 128
        height: 128
        source: root.source
        sourceSize.width: 128
        sourceSize.height: 128
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
        layer.enabled: true
        layer.smooth: true
    }
    // Blurred small, then enlarged: no shape of the cover is left, only colours,
    // and the cost does not grow with the window.
    MultiEffect {
        anchors.centerIn: parent
        width: 480
        height: 480
        scale: Math.max(root.width, root.height) * 1.5 / width
        source: small
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: 64
        blurMultiplier: 2
        saturation: 0.1
        layer.enabled: true
        layer.smooth: true
        opacity: small.status === Image.Ready ? 1 : 0
        // a new title changes the light of the page slowly
        Behavior on opacity { NumberAnimation { duration: Theme.still ? 0 : 700; easing.type: Theme.ease } }
    }
    Rectangle {
        anchors.fill: parent
        visible: root.tinted
        color: "#000000"
        opacity: 0.62
    }
}
