import QtQuick
import QtQuick.Effects
import WildOS.UI as UI

// One message in a chat, with the day over the first of a day, who wrote it
// in a group, and what can be done with it below.
Item {
    id: bubble

    required property var entry
    property bool flashing: false
    readonly property bool mine: entry.out === true
    readonly property string stage: entry.state ?? ""
    readonly property bool failed: stage === "failed"
    readonly property bool hasCode: (entry.code ?? "").length > 0
    readonly property bool hasDate: !hasCode && entry.when !== undefined && !isNaN(entry.when)
    // The one it was made for, as the open one changes before the messages do.
    property string conversation
    Component.onCompleted: conversation = Phone.open
    readonly property bool hidden: (hasCode || entry.sensitive === true) && entry.text.length === 0
    readonly property real widest: Math.min(width * 0.78, 500)

    signal pictureWanted(var part)
    signal menuWanted(real x, real y)

    implicitHeight: column.height

    // A new one rises into place, from the corner it is on.
    function rise(): void {
        if (!UI.Style.reducedMotion) {
            entrance.restart();
        }
    }
    function flash(): void {
        hit.restart();
    }
    ParallelAnimation {
        id: entrance
        readonly property int length: Math.round(280 * UI.Style.motionPace)
        readonly property var ease: ({ type: Easing.BezierSpline, bezierCurve: [0.2, 0.9, 0.3, 1, 1, 1] })
        NumberAnimation { target: body; property: "opacity"; from: 0; to: 1; duration: entrance.length; easing: entrance.ease }
        NumberAnimation { target: lift; property: "y"; from: 14; to: 0; duration: entrance.length; easing: entrance.ease }
        NumberAnimation { target: body; property: "scale"; from: 0.96; to: 1; duration: entrance.length; easing: entrance.ease }
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: point => bubble.menuWanted(point.position.x, point.position.y)
    }

    component Under: UI.Button {
        id: under
        property string glyph
        size: "small"
        height: 30
        leftPadding: 11
        rightPadding: 11
        contentItem: Row {
            spacing: 7
            UI.Icon {
                visible: under.iconName.length > 0
                anchors.verticalCenter: parent.verticalCenter
                name: under.iconName
                size: 15
                strokeWidth: 1.7
            }
            UI.Glyph {
                visible: under.glyph.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 15
                height: 15
                path: under.glyph
                strokeWidth: 1.7
            }
            UI.Label {
                anchors.verticalCenter: parent.verticalCenter
                text: under.text
                size: 13
                font.weight: UI.Style.weightMedium
            }
        }
    }

    Column {
        id: column
        width: parent.width

        UI.Label {
            visible: bubble.entry.newDay === true
            width: parent.width
            topPadding: 14
            bottomPadding: 8
            horizontalAlignment: Text.AlignHCenter
            text: visible ? Look.day(bubble.entry.time) : ""
            size: 12
            color: Look.sub
        }

        Item {
            width: 1
            height: bubble.entry.newDay ? 0 : bubble.entry.first ? 12 : 3
        }

        Column {
            id: body
            anchors.right: bubble.mine ? parent.right : undefined
            transformOrigin: bubble.mine ? Item.BottomRight : Item.BottomLeft
            transform: Translate { id: lift }
            spacing: 3

            UI.Label {
                visible: text.length > 0
                x: 12
                text: bubble.entry.first ? bubble.entry.by ?? "" : ""
                size: 12
                color: Look.sub
            }

            Repeater {
                model: bubble.entry.parts ?? []
                delegate: Loader {
                    id: part
                    required property var modelData
                    anchors.right: bubble.mine ? parent?.right : undefined
                    sourceComponent: (modelData.mime ?? "").startsWith("image/") ? picture : file

                    Component {
                        id: picture
                        Item {
                            implicitWidth: Math.min(260, bubble.widest)
                            implicitHeight: 174
                            Accessible.role: Accessible.Button
                            Accessible.name: qsTr("Open picture")
                            Accessible.onPressAction: bubble.pictureWanted(part.modelData)

                            Item {
                                id: art
                                anchors.fill: parent
                                visible: false
                                layer.enabled: true
                                Rectangle {
                                    anchors.fill: parent
                                    color: bubble.mine ? Look.bubbleMine : Look.bubble
                                }
                                Image {
                                    anchors.fill: parent
                                    visible: full.status !== Image.Ready
                                    fillMode: Image.PreserveAspectCrop
                                    source: part.modelData.thumbnail ? "data:image/jpeg;base64," + part.modelData.thumbnail : ""
                                }
                                Image {
                                    id: full
                                    anchors.fill: parent
                                    asynchronous: true
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(260 * Screen.devicePixelRatio, 174 * Screen.devicePixelRatio)
                                    source: bubble.conversation.length === 0 ? "" : "image://phone/" + [bubble.conversation, bubble.entry.id, part.modelData.id].map(encodeURIComponent).join("/")
                                }
                            }
                            Rectangle {
                                id: shape
                                anchors.fill: parent
                                radius: 13
                                visible: false
                                layer.enabled: true
                            }
                            MultiEffect {
                                anchors.fill: parent
                                source: art
                                maskEnabled: true
                                maskSource: shape
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1
                            }
                            TapHandler {
                                onTapped: bubble.pictureWanted(part.modelData)
                            }
                        }
                    }
                    Component {
                        id: file
                        Rectangle {
                            implicitWidth: Math.min(bubble.widest, label.implicitWidth + 56)
                            implicitHeight: Math.max(44, label.implicitHeight + 20)
                            radius: 13
                            color: bubble.mine ? Look.bubbleMine : Look.bubble
                            Accessible.role: Accessible.Button
                            Accessible.name: label.text
                            UI.Icon {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                name: "document"
                                size: 18
                                color: label.color
                            }
                            UI.Label {
                                id: label
                                x: 42
                                width: parent.width - 56
                                anchors.verticalCenter: parent.verticalCenter
                                text: part.modelData.name || qsTr("File")
                                color: bubble.mine ? Look.inkMine : UI.Style.ink
                            }
                            TapHandler {
                                onTapped: Phone.attachment(bubble.entry.id, part.modelData, "open")
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: words.text.length > 0
                anchors.right: bubble.mine ? parent.right : undefined
                width: Math.min(bubble.widest, Math.ceil(words.implicitWidth) + 26)
                height: words.height + 16
                radius: 13
                color: bubble.mine ? Look.bubbleMine : Look.bubble
                border.width: UI.Style.contrast ? 1 : 0
                border.color: UI.Style.contrastEdge

                TextEdit {
                    id: words
                    x: 13
                    y: 8
                    width: parent.width - 26
                    readonly property string plain: bubble.hidden ? qsTr("Verification code") : bubble.entry.text ?? ""
                    readonly property var web: /\b((?:https?:\/\/|www\.)[^\s<>"]*[^\s<>".,;:!?)\]'])/gi
                    readonly property bool linked: plain.search(web) >= 0
                    textFormat: linked ? TextEdit.RichText : TextEdit.PlainText
                    text: linked ? Look.escaped(plain.replace(/\n/g, "\u0001")).replace(web, found => "<a style=\"color:" + (bubble.mine && UI.Style.contrast ? UI.Style.textOnAccent : UI.Style.accentText)
                        + "\" href=\"" + (/^www/i.test(found) ? "https://" : "") + found + "\">" + found + "</a>").replace(/\u0001/g, "<br>") : plain
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    color: bubble.mine ? Look.inkMine : UI.Style.ink
                    selectionColor: UI.Style.textSelection
                    selectedTextColor: UI.Style.ink
                    font.family: UI.Style.fontFamily
                    font.pixelSize: UI.Style.px(14)
                    font.letterSpacing: UI.Style.tracking(UI.Style.px(14))
                    onLinkActivated: link => Qt.openUrlExternally(link)
                    onActiveFocusChanged: if (!activeFocus) deselect()
                    HoverHandler {
                        enabled: words.linked
                        cursorShape: words.hoveredLink.length > 0 ? Qt.PointingHandCursor : Qt.IBeamCursor
                    }
                }

                Rectangle {
                    id: ring
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: 15
                    color: "transparent"
                    border.width: 2
                    border.color: UI.Style.accent
                    opacity: 0
                    SequentialAnimation {
                        id: hit
                        PropertyAction { target: ring; property: "opacity"; value: 1 }
                        PauseAnimation { duration: 960 }
                        NumberAnimation { target: ring; property: "opacity"; to: 0; duration: 640 }
                    }
                }
            }

            Item {
                visible: bubble.hasCode || bubble.hasDate
                width: bubble.hasCode ? codeButton.width : calendarButton.width
                height: 33
                Under {
                    id: codeButton
                    y: 3
                    visible: bubble.hasCode
                    iconName: "copy"
                    text: qsTr("Copy %1").arg(bubble.entry.code ?? "")
                    onClicked: Phone.copyCode(bubble.entry.id)
                }
                Under {
                    id: calendarButton
                    y: 3
                    readonly property bool done: bubble.entry.inCalendar === true
                    visible: bubble.hasDate
                    iconName: done ? "check" : ""
                    glyph: done ? "" : Look.calendarPlus
                    text: done ? qsTr("In your calendar") : qsTr("Add to Calendar")
                    onClicked: if (!done) Phone.addToCalendar(bubble.entry)
                }
            }

            Row {
                visible: bubble.entry.last === true || bubble.stage === "waiting" || bubble.failed
                anchors.right: bubble.mine ? parent.right : undefined
                leftPadding: 12
                rightPadding: 12
                spacing: 8
                UI.Label {
                    anchors.verticalCenter: parent.verticalCenter
                    size: 11.5
                    width: Math.min(implicitWidth, bubble.width - 40)
                    wrapMode: Text.Wrap
                    color: bubble.failed ? UI.Style.danger : Look.sub
                    text: {
                        const at = Look.clock(bubble.entry.time);
                        const how = !bubble.mine ? "" : bubble.stage === "waiting" ? qsTr("waiting for phone") : bubble.stage === "sending" ? qsTr("sending")
                            : bubble.failed ? bubble.why : bubble.stage.length > 0 ? qsTr("sent") : "";
                        return how.length > 0 ? qsTr("%1, %2", "a time, then what became of the message: 13:10, sent").arg(at).arg(how) : at;
                    }
                }
            }

            Under {
                visible: bubble.failed
                anchors.right: bubble.mine ? parent.right : undefined
                iconName: "refresh"
                text: qsTr("Try again")
                onClicked: Phone.retry(bubble.entry.id)
            }
        }
    }

    readonly property string why: {
        switch (entry.error) {
        case "old-app": return qsTr("not sent, pictures need a newer Wild OS Link on the phone");
        case "file": return qsTr("not sent, the file could not be read");
        case "too-big": return qsTr("not sent, the file is too big for a text");
        case "no-signal": return qsTr("not sent, the phone has no signal");
        case "no-answer": return qsTr("not sent, the phone did not answer");
        }
        return qsTr("not sent");
    }
}
