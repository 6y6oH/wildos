import QtQuick
import QtQuick.Shapes
import WildOS.UI as UI

// The round picture of a conversation: the first letters of a name on a
// colour of its own.
Item {
    id: face

    property string name
    property bool group: false
    // Someone not in the contacts yet, in New message.
    property bool adding: false
    property real size: 42
    readonly property string letters: group || adding ? "" : Phone.initials(name)
    readonly property var colours: Look.faces[group || adding ? 7 : Phone.colourOf(name)]

    implicitWidth: size
    implicitHeight: size

    Shape {
        width: face.size
        height: face.size
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                // 160 degrees, as the design draws it.
                x1: face.size * 0.33
                y1: 0
                x2: face.size * 0.67
                y2: face.size
                GradientStop { position: 0; color: face.colours[0] }
                GradientStop { position: 1; color: face.colours[1] }
            }
            PathAngleArc {
                centerX: face.size / 2
                centerY: face.size / 2
                radiusX: face.size / 2
                radiusY: face.size / 2
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: face.letters.length > 0
        text: face.letters
        color: "#ffffff"
        font.family: UI.Style.fontFamily
        font.weight: UI.Style.weightSemiBold
        font.pixelSize: Math.round(face.size * 0.34)
    }

    Loader {
        anchors.centerIn: parent
        active: face.letters.length === 0
        sourceComponent: face.adding ? plus : people
    }
    Component {
        id: people
        UI.Icon {
            name: face.group ? "people" : "account"
            size: Math.round(face.size * 0.47)
            strokeWidth: 1.7
            color: "#ffffff"
        }
    }
    Component {
        id: plus
        UI.Glyph {
            path: Look.person
            width: Math.round(face.size * 0.47)
            height: width
            strokeWidth: 1.7
            color: "#ffffff"
        }
    }
}
