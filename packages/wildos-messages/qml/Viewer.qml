import QtQuick
import WildOS.UI as UI

// A picture over the whole of Messages.
Rectangle {
    id: viewer

    property var message
    property var part
    readonly property bool open: part !== undefined && part !== null

    function show(from: var, which: var): void {
        message = from;
        part = which;
        forceActiveFocus();
    }
    function close(): void {
        part = null;
    }

    color: Qt.rgba(10 / 255, 11 / 255, 15 / 255, 0.95)
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity {
        NumberAnimation { duration: UI.Style.motionFast }
    }

    component Action: UI.Button {
        size: "small"
        textColor: "#ffffff"
        background: Rectangle {
            radius: 8
            color: parent.down ? "#282b33" : parent.hovered ? "#3a3e49" : "#30333c"
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onClicked: viewer.close()
    }

    Column {
        anchors.centerIn: parent
        width: parent.width
        spacing: 16
        Image {
            id: picture
            readonly property real fit: implicitWidth > 0 ? Math.min(1, viewer.width * 0.88 / implicitWidth, viewer.height * 0.74 / implicitHeight) : 1
            anchors.horizontalCenter: parent.horizontalCenter
            width: implicitWidth * fit
            height: implicitHeight * fit
            asynchronous: true
            mipmap: true
            source: viewer.open ? "image://phone/" + [Phone.open, viewer.message.id, viewer.part.id].map(encodeURIComponent).join("/") : ""
            layer.enabled: status === Image.Ready
            layer.smooth: true
            layer.effect: Rounded { radius: 8 }
        }
        UI.Label {
            visible: picture.status === Image.Error || picture.status === Image.Loading
            anchors.horizontalCenter: parent.horizontalCenter
            color: "#ffffff"
            text: picture.status === Image.Error ? qsTr("This picture is still on your phone, and the phone is out of reach.") : qsTr("Getting it from your phone")
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Action {
                text: qsTr("Save to Pictures")
                onClicked: Phone.attachment(viewer.message.id, viewer.part, "save")
            }
            Action {
                text: qsTr("Copy")
                onClicked: Phone.attachment(viewer.message.id, viewer.part, "copy")
            }
            Action {
                text: qsTr("Close")
                onClicked: viewer.close()
            }
        }
    }
}
