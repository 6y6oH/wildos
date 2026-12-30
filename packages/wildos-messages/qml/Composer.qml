import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Templates as T
import WildOS.UI as UI

// Where a text is written: pictures to go with it on top, then the field
// with its buttons in one outline.
Item {
    id: composer

    property alias text: field.text
    property var files: []
    readonly property bool dialogOpen: picker.visible
    readonly property int most: 3

    signal sent()

    implicitHeight: box.height + (tray.visible ? tray.height + 8 : 0) + 20

    function focusField(): void {
        field.forceActiveFocus();
    }
    function add(urls: var): void {
        const all = files.slice();
        for (const url of urls) {
            if (all.length < most && all.indexOf(String(url)) < 0) {
                all.push(String(url));
            }
        }
        files = all;
        focusField();
    }
    function load(draft: string): void {
        field.text = draft;
        field.cursorPosition = draft.length;
        files = [];
        emoji.visible = false;
    }
    function send(): void {
        const words = field.text.trim();
        if (words.length === 0 && files.length === 0) {
            return;
        }
        Phone.send(words, files);
        field.clear();
        files = [];
        emoji.visible = false;
        focusField();
        sent();
    }

    FileDialog {
        id: picker
        title: qsTr("Add a picture or file")
        fileMode: FileDialog.OpenFiles
        nameFilters: [qsTr("Pictures") + " (*.jpg *.jpeg *.png *.gif *.webp *.heic *.bmp)", qsTr("All files") + " (*)"]
        onAccepted: composer.add(selectedFiles)
    }

    Row {
        id: tray
        x: 12
        y: 8
        height: 64
        spacing: 8
        visible: composer.files.length > 0
        Repeater {
            model: composer.files
            delegate: Rectangle {
                id: thumb
                required property string modelData
                required property int index
                width: 92
                height: 64
                radius: 8
                color: UI.Style.surfaceControl
                clip: true
                Image {
                    id: shot
                    anchors.fill: parent
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 184
                    source: /\.(jpe?g|png|gif|webp|heic|bmp)$/i.test(thumb.modelData) ? thumb.modelData : ""
                }
                UI.Label {
                    visible: shot.status !== Image.Ready
                    anchors.fill: parent
                    anchors.margins: 8
                    anchors.rightMargin: 26
                    wrapMode: Text.WrapAnywhere
                    size: 11
                    text: decodeURIComponent(thumb.modelData.split("/").pop())
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 4
                    width: 20
                    height: 20
                    radius: 6
                    color: Qt.rgba(16 / 255, 18 / 255, 24 / 255, remove.containsMouse ? 1 : 0.8)
                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Remove")
                    UI.Icon {
                        anchors.centerIn: parent
                        name: "close"
                        size: 12
                        color: "#ffffff"
                    }
                    MouseArea {
                        id: remove
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: composer.files = composer.files.filter((f, i) => i !== thumb.index)
                    }
                }
            }
        }
    }

    Rectangle {
        id: box
        x: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        width: parent.width - 24
        height: scroll.height + 8
        radius: 11
        color: Look.field
        border.width: 1
        border.color: field.activeFocus ? UI.Style.accent : Look.fieldEdge

        UI.IconButton {
            id: attach
            x: 4
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            compact: true
            glyph: Look.clip
            iconSize: 18
            stroke: 1.7
            iconColor: UI.Style.inkMuted
            tip: qsTr("Add a picture or file")
            onClicked: picker.open()
        }

        Flickable {
            id: scroll
            anchors.left: attach.right
            anchors.leftMargin: 2
            anchors.right: smile.left
            anchors.rightMargin: 2
            y: 4
            height: Math.max(34, Math.min(114, field.contentHeight + field.topPadding + field.bottomPadding))
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            ScrollBar.vertical: UI.ScrollBar {}
            T.TextArea.flickable: UI.TextArea {
                id: field
                background: null
                leftPadding: 4
                rightPadding: 4
                topPadding: Math.max(4, (34 - metrics.height) / 2)
                bottomPadding: topPadding
                font.pixelSize: UI.Style.px(14)
                font.letterSpacing: UI.Style.tracking(UI.Style.px(14))
                textFormat: TextEdit.PlainText
                placeholderText: qsTr("Text message")
                accessibleName: qsTr("Message")
                FontMetrics {
                    id: metrics
                    font: field.font
                }
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier) && preeditText.length === 0) {
                        composer.send();
                        event.accepted = true;
                    } else if (event.matches(StandardKey.Paste)) {
                        const picture = Phone.pastedPicture();
                        if (picture.length > 0) {
                            composer.add([picture]);
                            event.accepted = true;
                        }
                    }
                }
            }
        }

        UI.IconButton {
            id: smile
            anchors.right: go.left
            anchors.rightMargin: 2
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            compact: true
            glyph: Look.smile
            iconSize: 18
            stroke: 1.7
            iconColor: UI.Style.inkMuted
            tip: qsTr("Emoji")
            onClicked: emoji.visible = !emoji.visible
        }

        T.AbstractButton {
            id: go
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            width: 34
            height: 34
            enabled: field.text.trim().length > 0 || composer.files.length > 0
            Accessible.name: qsTr("Send")
            onClicked: composer.send()
            scale: press.value
            UI.Spring {
                id: press
                motion: go.down ? UI.Style.springPress : UI.Style.springRelease
                to: go.down ? 0.9 : 1
            }
            background: Rectangle {
                radius: 8
                color: go.enabled ? (go.hovered ? UI.Style.accentHover : UI.Style.accent) : Qt.alpha(UI.Style.accent, 0)
                Behavior on color { ColorAnimation { duration: UI.Style.motionFast } }
                UI.FocusRing { visible: go.visualFocus }
            }
            contentItem: Item {
                UI.Icon {
                    anchors.centerIn: parent
                    name: "up"
                    size: 18
                    strokeWidth: 1.8
                    color: go.enabled ? UI.Style.textOnAccent : Look.sub
                }
            }
        }
    }

    Rectangle {
        id: emoji
        visible: false
        anchors.right: parent.right
        anchors.rightMargin: 52
        anchors.bottom: box.top
        anchors.bottomMargin: 6
        width: 232
        height: grid.height + 16
        radius: 12
        color: Look.panel
        border.width: 1
        border.color: UI.Style.borderMenu
        UI.BoxShadow {
            z: -1
            anchors.fill: parent
            radius: emoji.radius
            surfaceColor: emoji.color
            cutOut: true
            color: UI.Style.shadowPopup
            verticalOffset: UI.Style.shadowPopupOffset
            blurMax: UI.Style.shadowPopupBlur
            ambientColor: UI.Style.shadowAmbient
        }
        Grid {
            id: grid
            x: 8
            y: 8
            columns: 6
            Repeater {
                model: ["😀", "😂", "😍", "😎", "🙈", "👍", "👏", "🙏", "🎉", "❤️", "🔥", "☕", "🥐", "🌧️", "☀️", "🚲", "📷", "✅"]
                delegate: Rectangle {
                    id: face
                    required property string modelData
                    width: 36
                    height: 36
                    radius: 8
                    color: area.containsMouse ? UI.Style.surfaceSubtleHover : UI.Style.surfaceSubtleHoverClear
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData
                    Text {
                        anchors.centerIn: parent
                        text: face.modelData
                        font.family: "Noto Color Emoji"
                        font.pixelSize: 20
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            field.insert(field.cursorPosition, face.modelData);
                            field.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }
    readonly property bool emojiOpen: emoji.visible
    function closeEmoji(): void {
        emoji.visible = false;
    }
}
