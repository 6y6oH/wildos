pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import WildOS.Files
import WildOS.UI as UI

// Add a cloud drive: OneDrive, Google Drive, Dropbox or a Nextcloud server,
// signed in to in the browser, then a folder in Home that every app can open, listed in the
// sidebar and This computer as File Explorer lists OneDrive. Files stay
// online until they are opened.
UI.Dialog {
    id: dialog

    property string kind: "onedrive"
    // "choose", "signin" (waiting for the browser) or "connecting". Nextcloud
    // asks for its server first: "address", "checking", and "insecure" when
    // that server has no https.
    property string step: "choose"
    property url signInUrl
    property string problem

    signal added(url folder)

    readonly property bool waiting: step === "signin" || step === "connecting" || step === "checking"
    // The logo stands to the left of the heading while waiting.
    readonly property int logoRoom: 62
    readonly property string service: CloudDrives.serviceName(kind)

    title: step === "choose" ? qsTr("Add a cloud drive")
        : step === "insecure" ? qsTr("This connection isn't secure")
        : step === "connecting" ? qsTr("Opening %1").arg(service)
        : qsTr("Sign in to %1").arg(service)
    text: step === "choose" ? qsTr("Your files show in a folder in Home and stay online until you open them.")
        : step === "insecure" ? problem
        : step === "address" || step === "checking" ? qsTr("Type the address you use to open Nextcloud in your browser.")
        : step === "signin" ? qsTr("Sign in and allow access in your browser, then come back here.")
        : qsTr("Your files stay online until you open them.")
    width: Math.min(Math.max(452, Math.ceil(contentNeed) + leftPadding + rightPadding), 600, parent ? parent.width - 48 : 600)
    leftPadding: step !== "choose" ? 24 + logoRoom : 24

    CloudLogo {
        parent: dialog.contentItem.parent
        visible: dialog.step !== "choose"
        x: 24
        y: 24
        width: 46
        height: 42
        service: dialog.kind
    }

    function show() {
        kind = "onedrive";
        step = "choose";
        signInUrl = "";
        problem = "";
        addressBox.text = "";
        open();
        choices.itemAt(0).forceActiveFocus();
    }

    // Opens on the waiting step, for a service already chosen.
    function connectTo(service) {
        show();
        start(service);
    }

    function start(service) {
        if (step !== "choose" || !CloudDrives.canAdd()) {
            return;
        }
        kind = service;
        problem = "";
        signInUrl = "";
        if (kind === "nextcloud") {
            askAddress("");
            return;
        }
        step = "signin";
        CloudDrives.add(kind);
    }

    function askAddress(message) {
        problem = message;
        step = "address";
        addressBox.forceActiveFocus();
        addressBox.selectAll();
    }

    function look(insecure) {
        if (addressBox.text.trim().length === 0) {
            addressBox.forceActiveFocus();
            return;
        }
        problem = "";
        signInUrl = "";
        step = "checking";
        CloudDrives.add(kind, addressBox.text, insecure);
    }

    function moveChoice(service, by) {
        const next = choices.itemAt(choices.model.indexOf(service) + by);
        if (next) {
            next.forceActiveFocus(by > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason);
        }
    }

    onClosed: {
        if (step !== "choose") {
            CloudDrives.cancelAdd();
            step = "choose";
        }
    }

    Connections {
        target: CloudDrives
        enabled: dialog.visible
        function onAddProgress(step, url, message, folder) {
            if (step === "browser") {
                dialog.signInUrl = url;
                dialog.step = "signin";
            } else if (step === "insecure") {
                dialog.problem = message;
                dialog.step = "insecure";
                backButton.forceActiveFocus();
            } else if (step === "connecting") {
                dialog.step = "connecting";
            } else if (step === "done") {
                dialog.step = "choose";
                dialog.close();
                dialog.added(folder);
            } else if (step === "failed" && dialog.kind === "nextcloud" && dialog.step !== "connecting") {
                dialog.askAddress(message);
            } else if (step === "failed") {
                dialog.step = "choose";
                dialog.problem = message;
                choices.itemAt(Math.max(0, choices.model.indexOf(dialog.kind))).forceActiveFocus();
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: dialog.step === "choose"
        spacing: 8

        Repeater {
            id: choices
            model: ["onedrive", "drive", "dropbox", "nextcloud"]

            delegate: T.AbstractButton {
                id: choice

                required property string modelData

                Layout.fillWidth: true
                implicitHeight: Math.max(64, words.implicitHeight + 24)
                enabled: CloudDrives.canAdd()
                opacity: enabled ? 1 : 0.55
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.Button
                Accessible.name: CloudDrives.serviceName(modelData)
                Accessible.description: about.text
                onClicked: dialog.start(modelData)
                Keys.onReturnPressed: click()
                Keys.onEnterPressed: click()
                Keys.onUpPressed: dialog.moveChoice(modelData, -1)
                Keys.onDownPressed: dialog.moveChoice(modelData, 1)

                background: Rectangle {
                    radius: UI.Style.radiusMd
                    // Fades in on hover and clears at once, so moving along
                    // the list never lights two of them.
                    Behavior on color {
                        enabled: choice.hovered
                        ColorAnimation { duration: UI.Style.hoverDuration }
                    }
                    color: choice.down ? UI.Style.surfacePressed : choice.hovered ? UI.Style.surfaceHover : UI.Style.surfaceRaised
                    border.width: 1
                    border.color: UI.Style.borderSubtle

                    UI.FocusRing {
                        visible: choice.visualFocus
                        targetRadius: UI.Style.radiusMd
                    }
                }

                contentItem: Item {
                    CloudLogo {
                        id: logo
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 28
                        service: choice.modelData
                    }

                    Column {
                        id: words
                        anchors.left: logo.right
                        anchors.leftMargin: 14
                        anchors.right: arrow.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        UI.Label {
                            width: parent.width
                            text: choice.Accessible.name
                            size: 14
                            font.weight: UI.Style.weightSemiBold
                        }

                        UI.Label {
                            id: about
                            width: parent.width
                            text: choice.modelData === "onedrive" ? qsTr("A Microsoft account, personal or from work or school")
                                : choice.modelData === "drive" ? qsTr("A Google account")
                                : choice.modelData === "dropbox" ? qsTr("A Dropbox account")
                                : qsTr("Your own server, or one someone runs for you")
                            size: 12
                            color: UI.Style.inkMuted
                            wrapMode: Text.Wrap
                            elide: Text.ElideNone
                        }
                    }

                    UI.Icon {
                        id: arrow
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevron-right"
                        size: 12
                        opacity: 0.6
                    }
                }
            }
        }
    }

    UI.Label {
        Layout.fillWidth: true
        visible: dialog.step === "insecure"
        text: qsTr("Connect only if you trust everyone on this network.")
        font.weight: UI.Style.weightMedium
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }

    UI.Label {
        Layout.fillWidth: true
        Layout.leftMargin: -dialog.logoRoom
        visible: addressBox.visible
        text: qsTr("Server address")
        font.weight: UI.Style.weightMedium
    }

    UI.TextField {
        id: addressBox
        Layout.fillWidth: true
        Layout.leftMargin: -dialog.logoRoom
        // Stays where it is while the server is looked for.
        visible: dialog.step === "address" || dialog.step === "checking"
        enabled: dialog.step === "address"
        inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        Accessible.name: qsTr("Server address")
        placeholderText: "cloud.example.com"
        error: dialog.step === "address" && dialog.problem.length > 0
        onTextEdited: dialog.problem = ""
        Keys.onReturnPressed: dialog.look(false)
        Keys.onEnterPressed: dialog.look(false)
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: -dialog.logoRoom
        visible: dialog.waiting
        spacing: 10

        UI.Spinner {
            Layout.alignment: Qt.AlignTop
        }

        UI.Label {
            Layout.fillWidth: true
            text: dialog.step === "signin" ? qsTr("Waiting for you to sign in…")
                : dialog.step === "checking" ? qsTr("Looking for your server…") : qsTr("Connecting your drive…")
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }
    }

    UI.Label {
        Layout.fillWidth: true
        Layout.leftMargin: -dialog.logoRoom
        visible: dialog.step === "signin" && dialog.signInUrl.toString().length > 0
        text: qsTr("If your browser didn't open, open this page in it: %1").arg(dialog.signInUrl.toString())
        font.pixelSize: UI.Style.px(12)
        color: UI.Style.inkMuted
        textFormat: Text.PlainText
        wrapMode: Text.WrapAnywhere
        elide: Text.ElideNone
    }

    // Google's own page says this without coming back to Files, so nothing
    // here can know that it did.
    UI.Label {
        Layout.fillWidth: true
        Layout.leftMargin: -dialog.logoRoom
        visible: dialog.step === "signin" && dialog.kind === "drive"
        text: qsTr("If Google says access is blocked or a limit was reached, it is limiting sign-ins for now. Nothing is wrong with your account. Try again later.")
        font.pixelSize: UI.Style.px(12)
        color: UI.Style.inkMuted
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }

    UI.Label {
        Layout.fillWidth: true
        Layout.leftMargin: dialog.step === "address" ? -dialog.logoRoom : 0
        visible: dialog.step === "address" ? dialog.problem.length > 0 : dialog.step === "choose" && (dialog.problem.length > 0 || !CloudDrives.canAdd())
        text: dialog.problem.length > 0 ? dialog.problem : qsTr("Cloud drives need rclone, which is not installed on this PC.")
        font.pixelSize: UI.Style.px(12)
        color: UI.Style.danger
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }

    buttons: [
        UI.Button {
            text: qsTr("Open sign-in page")
            visible: dialog.step === "signin" && dialog.signInUrl.toString().length > 0
            onClicked: Qt.openUrlExternally(dialog.signInUrl)
        },
        UI.Button {
            text: qsTr("Connect anyway")
            visible: dialog.step === "insecure"
            onClicked: dialog.look(true)
        },
        UI.Button {
            id: backButton
            kind: "primary"
            text: qsTr("Back")
            visible: dialog.step === "insecure"
            onClicked: dialog.askAddress("")
        },
        UI.Button {
            text: qsTr("Cancel")
            visible: dialog.step !== "insecure"
            onClicked: dialog.close()
        },
        UI.Button {
            kind: "primary"
            text: qsTr("Connect")
            visible: dialog.step === "address" || dialog.step === "checking"
            enabled: dialog.step === "address" && addressBox.text.trim().length > 0
            onClicked: dialog.look(false)
        }
    ]
}
