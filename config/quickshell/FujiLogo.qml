import QtQuick
import QtQuick.Shapes

// The Fuji mark: a broad Mount Fuji filling the tile edge to edge (shaded right flank, big snow cap)
// under a sun in the upper right. Vector shapes, crisp at any size; theme colors.
//   badge: true  → on a rounded accent-gradient tile (bar button, app icons)
//   badge: false → just the mark
// Geometry (100 × 100 units) is shared with fuji-assets.py (lock screen) and fastfetch's brand.py.
Item {
    id: logo

    property real size: 32
    property bool badge: false
    property color sun: Theme.accent
    property color sun2: Theme.accent2
    readonly property bool detail: size >= 64          // mist bands only where they read
    readonly property color ink: badge ? Qt.rgba(0.06, 0.06, 0.1, 0.96) : "#20264f"
    readonly property color ink2: badge ? Qt.rgba(0.17, 0.18, 0.28, 0.96) : "#4a5bb0"

    implicitWidth: size
    implicitHeight: size

    // Badge tile: diagonal gradient with a soft light from the top
    Rectangle {
        visible: logo.badge
        anchors.fill: parent
        radius: logo.size * 0.28
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: logo.sun }
            GradientStop { position: 1; color: logo.sun2 }
        }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.24) }
                GradientStop { position: 0.5; color: "transparent" }
            }
        }
    }

    // Drawn in a 100 × 100 box and scaled
    Item {
        width: 100
        height: 100
        scale: logo.size / 100
        transformOrigin: Item.TopLeft

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            // Sun, upper right
            ShapePath {
                strokeWidth: -1
                fillColor: logo.badge ? Qt.rgba(1, 1, 1, 0.92) : "white"
                fillGradient: logo.badge ? null : sunGrad
                PathAngleArc { centerX: 74; centerY: 24; radiusX: 12; radiusY: 12; startAngle: 0; sweepAngle: 360 }
            }

            // Mountain: concave slopes from edge to edge, a wide flat crater; the bottom follows the
            // tile's rounded corners (r = 28), so on the badge it runs right into the tile's edge
            ShapePath {
                strokeWidth: -1
                fillGradient: LinearGradient {
                    x1: 50; y1: 34; x2: 50; y2: 100
                    GradientStop { position: 0; color: logo.ink2 }
                    GradientStop { position: 1; color: logo.ink }
                }
                startX: 0; startY: 72
                PathCubic { x: 38; y: 37; control1X: 16; control1Y: 62; control2X: 30; control2Y: 46 }
                PathQuad { x: 42; y: 34; controlX: 39.5; controlY: 34.5 }
                PathLine { x: 58; y: 34 }
                PathQuad { x: 62; y: 37; controlX: 60.5; controlY: 34.5 }
                PathCubic { x: 100; y: 72; control1X: 70; control1Y: 46; control2X: 84; control2Y: 62 }
                PathArc { x: 72; y: 100; radiusX: 28; radiusY: 28 }
                PathLine { x: 28; y: 100 }
                PathArc { x: 0; y: 72; radiusX: 28; radiusY: 28 }
            }

            // Shaded right flank (light from the left)
            ShapePath {
                strokeWidth: -1
                fillColor: Qt.rgba(0, 0, 0, 0.26)
                startX: 51; startY: 34
                PathLine { x: 58; y: 34 }
                PathQuad { x: 62; y: 37; controlX: 60.5; controlY: 34.5 }
                PathCubic { x: 100; y: 72; control1X: 70; control1Y: 46; control2X: 84; control2Y: 62 }
                PathArc { x: 72; y: 100; radiusX: 28; radiusY: 28 }
                PathLine { x: 60; y: 100 }
                PathCubic { x: 51; y: 34; control1X: 56; control1Y: 78; control2X: 52; control2Y: 54 }
            }

            // Snow cap: follows the slopes down to a jagged edge
            ShapePath {
                strokeWidth: -1
                fillColor: "white"
                startX: 25.12; startY: 51
                PathCubic { x: 38; y: 37; control1X: 30.27; control1Y: 45.74; control2X: 34.66; control2Y: 40.76 }
                PathQuad { x: 42; y: 34; controlX: 39.5; controlY: 34.5 }
                PathLine { x: 58; y: 34 }
                PathQuad { x: 62; y: 37; controlX: 60.5; controlY: 34.5 }
                PathCubic { x: 74.88; y: 51; control1X: 65.34; control1Y: 40.76; control2X: 69.73; control2Y: 45.74 }
                PathLine { x: 69; y: 48.5 }
                PathLine { x: 64; y: 54 }
                PathLine { x: 58.5; y: 47.5 }
                PathLine { x: 53; y: 55 }
                PathLine { x: 47; y: 47.5 }
                PathLine { x: 41.5; y: 54 }
                PathLine { x: 36; y: 48 }
                PathLine { x: 30.5; y: 53 }
                PathLine { x: 25.12; y: 51 }
            }

            // Snow in the shade: a cool tint on the right half of the cap
            ShapePath {
                strokeWidth: -1
                fillColor: "#cfd8ee"
                startX: 51; startY: 34
                PathLine { x: 58; y: 34 }
                PathQuad { x: 62; y: 37; controlX: 60.5; controlY: 34.5 }
                PathCubic { x: 74.88; y: 51; control1X: 65.34; control1Y: 40.76; control2X: 69.73; control2Y: 45.74 }
                PathLine { x: 69; y: 48.5 }
                PathLine { x: 64; y: 54 }
                PathLine { x: 58.5; y: 47.5 }
                PathLine { x: 53; y: 55 }
                PathQuad { x: 51; y: 34; controlX: 51.5; controlY: 44 }
            }

            // Mist bands across the foot (large sizes only)
            ShapePath {
                strokeWidth: 3
                strokeColor: logo.detail ? Qt.rgba(1, 1, 1, 0.34) : "transparent"
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                startX: 12; startY: 74
                PathLine { x: 42; y: 74 }
                PathMove { x: 50; y: 74 }
                PathLine { x: 58; y: 74 }
                PathMove { x: 34; y: 84 }
                PathLine { x: 70; y: 84 }
                PathMove { x: 77; y: 84 }
                PathLine { x: 86; y: 84 }
            }
        }
    }

    LinearGradient {
        id: sunGrad
        x1: 74; y1: 12; x2: 74; y2: 36
        GradientStop { position: 0; color: logo.sun2 }
        GradientStop { position: 1; color: logo.sun }
    }
}
