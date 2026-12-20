import QtQuick
import QtQuick.Shapes
import ".."

// Sillage's own icons, drawn on a 24 by 24 grid. `text` is the name.
Item {
    id: root
    property string text: ""
    property real size: Theme.z.iconM
    property color color: Theme.c.on

    width: size
    height: size
    implicitWidth: size
    implicitHeight: size

    readonly property var filled: ({
        play: "M7 4.5 L20 12 L7 19.5 Z",
        pause: "M6.5 5 H10 V19 H6.5 Z M14 5 H17.5 V19 H14 Z",
        previous: "M5 5 H7.5 V19 H5 Z M20 5 L9 12 L20 19 Z",
        next: "M4 5 L15 12 L4 19 Z M16.5 5 H19 V19 H16.5 Z",
        heart: "M12 20 C5 15 3 11.5 3 8.5 C3 6 5 4.5 7.3 4.5 C9.2 4.5 11 5.6 12 7.3 C13 5.6 14.8 4.5 16.7 4.5 C19 4.5 21 6 21 8.5 C21 11.5 19 15 12 20 Z",
        note: "M9 5 L20 3 V16 A3 3 0 1 1 18 13.2 V7.4 L11 8.7 V18 A3 3 0 1 1 9 15.2 Z",
        artist: "M12 4 A4 4 0 1 1 11.99 4 Z M4 20 C4 15.5 8 14 12 14 C16 14 20 15.5 20 20 Z"
    })
    readonly property var stroked: ({
        "heart-outline": "M12 20 C5 15 3 11.5 3 8.5 C3 6 5 4.5 7.3 4.5 C9.2 4.5 11 5.6 12 7.3 C13 5.6 14.8 4.5 16.7 4.5 C19 4.5 21 6 21 8.5 C21 11.5 19 15 12 20 Z",
        search: "M10.5 4 A6.5 6.5 0 1 1 10.49 4 Z M15.5 15.5 L20 20",
        close: "M6 6 L18 18 M18 6 L6 18",
        "chevron-left": "M14.5 5.5 L8 12 L14.5 18.5",
        "chevron-right": "M9.5 5.5 L16 12 L9.5 18.5",
        "chevron-down": "M5 9 L12 16 L19 9",
        lyrics: "M6.5 4.5 H17.5 A3 3 0 0 1 20.5 7.5 V13.5 A3 3 0 0 1 17.5 16.5 H12 L7.5 20 V16.5 H6.5 A3 3 0 0 1 3.5 13.5 V7.5 A3 3 0 0 1 6.5 4.5 Z M8 9 H16 M8 12.5 H13",
        wave: "M4 10.5 V13.5 M8 7 V17 M12 4 V20 M16 8 V16 M20 10.5 V13.5",
        plus: "M12 5 V19 M5 12 H19",
        download: "M12 4 V15 M7 10.5 L12 15.5 L17 10.5 M5 20 H19",
        folder: "M3 7 V18 H21 V9 H12 L10 6 H3 Z",
        shuffle: "M3 7 H7 L17 17 H21 M3 17 H7 L17 7 H21 M18 4 L21 7 L18 10 M18 14 L21 17 L18 20",
        repeat: "M5 11 V9 A2 2 0 0 1 7 7 H20 M17 4 L20 7 L17 10 M19 13 V15 A2 2 0 0 1 17 17 H4 M7 14 L4 17 L7 20",
        "repeat-off": "M5 11 V9 A2 2 0 0 1 7 7 H20 M17 4 L20 7 L17 10 M19 13 V15 A2 2 0 0 1 17 17 H4 M7 14 L4 17 L7 20",
        "repeat-one": "M5 11 V9 A2 2 0 0 1 7 7 H20 M17 4 L20 7 L17 10 M19 13 V15 A2 2 0 0 1 17 17 H4 M7 14 L4 17 L7 20 M11 10.5 L12.5 9.8 V14.5",
        volume: "M4 9.5 H7.5 L12 5.5 V18.5 L7.5 14.5 H4 Z M15.5 9 C17 10.5 17 13.5 15.5 15 M18 6.5 C21 9.5 21 14.5 18 17.5",
        home: "M4 11 L12 4 L20 11 V20 H14.5 V14 H9.5 V20 H4 Z",
        library: "M5 4 V20 M9.5 4 V20 M14 5 L19 19.5",
        playlist: "M4 7 H15 M4 12 H15 M4 17 H11 M18.5 9 V17.5 M18.5 9 L21 8",
        queue: "M4 6 H20 M4 11 H20 M4 16 H12 M15 14 L20 17 L15 20 Z",
        album: "M12 3.5 A8.5 8.5 0 1 1 11.99 3.5 Z M12 9.5 A2.5 2.5 0 1 1 11.99 9.5 Z"
    })
    readonly property bool solid: root.filled[root.text] !== undefined

    Shape {
        width: 24
        height: 24
        scale: root.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            // a filled glyph keeps a thin stroke: it rounds its corners
            strokeWidth: root.solid ? 1.4 : 1.6
            strokeColor: root.color
            fillColor: root.solid ? root.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.filled[root.text] ?? root.stroked[root.text] ?? "" }
        }
    }
}
