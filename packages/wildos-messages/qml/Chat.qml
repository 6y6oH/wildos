import QtQuick
import QtQuick.Controls.Basic
import WildOS.UI as UI

// An open conversation.
Item {
    id: chat

    property bool slim: false
    property bool detailsOpen: false
    property int waiting: 0
    readonly property bool holding: composer.dialogOpen || menu.visible
    readonly property alias emojiOpen: composer.emojiOpen
    readonly property var conversation: Phone.conversation
    // Nothing that is there as it opens rises in.
    property bool settled: false

    signal back()
    signal detailsWanted()
    signal pictureWanted(var message, var part)

    function focusField(): void {
        composer.focusField();
    }
    function closeEmoji(): void {
        composer.closeEmoji();
    }
    property string writing
    function keepDraft(): void {
        draftSoon.stop();
        if (writing.length > 0 && drafted !== composer.text.trim()) {
            drafted = composer.text.trim();
            Phone.setDraft(writing, drafted);
        }
    }
    property string drafted
    function begin(): void {
        keepDraft();
        settled = false;
        writing = Phone.open;
        drafted = Phone.conversation.draft ?? "";
        composer.load(drafted);
        settle.restart();
    }
    Component.onCompleted: begin()
    Connections {
        target: Phone
        function onOpenChanged() {
            chat.begin();
        }
        function onFound(row) {
            list.positionViewAtIndex(row, ListView.Center);
            Qt.callLater(() => list.itemAtIndex(row)?.flash());
        }
    }
    Timer {
        id: settle
        interval: 400
        onTriggered: chat.settled = true
    }
    Timer {
        id: draftSoon
        interval: 1000
        onTriggered: chat.keepDraft()
    }

    PaneHead {
        id: head
        width: parent.width
        slim: chat.slim
        waiting: chat.waiting
        title: chat.conversation.name ?? ""
        detail: {
            const numbers = (chat.conversation.numbers ?? []).join(", ");
            return numbers === title ? "" : numbers;
        }
        onBack: chat.back()
        lead: Face {
            size: 34
            name: chat.conversation.name ?? ""
            group: chat.conversation.group === true
        }
        UI.IconButton {
            compact: true
            iconName: "info"
            iconSize: 18
            stroke: 1.7
            iconColor: chat.detailsOpen ? UI.Style.accent : UI.Style.inkMuted
            tip: qsTr("Details")
            onClicked: chat.detailsWanted()
        }
    }

    ListView {
        id: list
        anchors.top: head.bottom
        anchors.bottom: composer.top
        x: 18
        width: parent.width - 36
        clip: true
        model: Phone.messages
        verticalLayoutDirection: ListView.BottomToTop
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 600
        header: Item { height: 8 }
        footer: Item { height: 14 }
        ScrollBar.vertical: UI.ScrollBar {
            parent: chat
            anchors.right: parent?.right
            anchors.top: list.top
            anchors.bottom: list.bottom
        }

        // At the newest message, a new one is shown as it comes. Further
        // up, reading, nothing moves.
        property bool atNewest: true
        onMovementEnded: atNewest = atYEnd
        onContentYChanged: {
            if (moving || flicking) {
                atNewest = atYEnd;
            }
            if (Phone.more && contentY - originY < 400 && count > 0) {
                Phone.loadMore();
            }
        }
        onCountChanged: if (atNewest) Qt.callLater(list.positionViewAtBeginning)
        onHeightChanged: if (atNewest) positionViewAtBeginning()

        delegate: Bubble {
            id: bubble
            width: list.width
            onPictureWanted: part => chat.pictureWanted(entry, part)
            onMenuWanted: (x, y) => menu.show(bubble, entry, x, y)
            required property int index
            ListView.onAdd: if (chat.settled && index < 4 && list.atNewest) rise()
        }
    }

    UI.Menu {
        id: menu
        minimumWidth: 190
        function show(bubble: Item, message: var, x: real, y: real): void {
            const all = [];
            if (message.code) {
                all.push({ text: qsTr("Copy %1").arg(message.code), icon: "copy", run: () => Phone.copyCode(message.id) });
            } else if (message.text) {
                all.push({ text: qsTr("Copy"), icon: "copy", run: () => Phone.copyText(message.text) });
            }
            all.push({ text: qsTr("Delete"), icon: "trash", danger: true, run: () => Phone.removeMessage(message.id) });
            entries = all;
            popup(bubble, x, y);
        }
    }

    Composer {
        id: composer
        anchors.bottom: parent.bottom
        width: parent.width
        onTextChanged: draftSoon.restart()
        onSent: {
            chat.drafted = "";
            draftSoon.stop();
            list.atNewest = true;
            list.positionViewAtBeginning();
        }
    }

    DropArea {
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: drop => composer.add(drop.urls)
        Rectangle {
            anchors.fill: parent
            anchors.margins: 8
            visible: parent.containsDrag
            radius: 12
            color: Qt.alpha(UI.Style.accent, 0.12)
            border.width: 2
            border.color: UI.Style.accent
        }
    }
}
