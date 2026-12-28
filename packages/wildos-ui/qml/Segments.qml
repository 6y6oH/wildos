import QtQuick
import QtQuick.Templates as T

// A few choices side by side in one outline, the chosen one filled with the
// accent: Yes and No, taskbar docked or floating (the installer and the
// first start). Give it `model` as [{ value, text, enabled }] and bind
// `current`; picking one emits picked(value) and leaves `current` to its
// binding. In a ListRow it is named by the row's title.
//
// It is one stop for Tab, as a set of radio buttons is, and the arrow keys
// move the choice. Where the words need more room than there is, the
// choices go onto a second line.
T.Control {
    id: control

    property var model: []
    property var current
    property string accessibleName
    signal picked(var value)

    readonly property int chosen: {
        for (let i = 0; i < model.length; ++i) {
            if (model[i].value === current)
                return i;
        }
        return -1;
    }
    readonly property real natural: {
        let total = 0;
        for (let i = 0; i < repeater.count; ++i) {
            const item = repeater.itemAt(i);
            total += item ? item.implicitWidth : 0;
        }
        return Math.ceil(total);
    }

    padding: 3
    implicitWidth: natural + leftPadding + rightPadding
    implicitHeight: flow.implicitHeight + topPadding + bottomPadding
    Accessible.role: Accessible.Grouping
    Accessible.name: accessibleName

    // The next choice that can be picked in that direction, going round.
    function step(from: int, by: int): void {
        const count = model.length;
        for (let i = 1; i <= count; ++i) {
            const at = (from + by * i + count * i) % count;
            if (model[at].enabled !== false) {
                picked(model[at].value);
                repeater.itemAt(at).forceActiveFocus(Qt.TabFocusReason);
                return;
            }
        }
    }

    background: Rectangle {
        radius: 10
        color: "transparent"
        border.width: 1
        border.color: Style.borderControl
    }

    contentItem: Flow {
        id: flow

        Repeater {
            id: repeater
            model: control.model.length

            T.AbstractButton {
                id: segment

                required property int index
                readonly property var entry: control.model[index] || ({})
                readonly property bool selected: index === control.chosen
                readonly property bool lit: hovered && enabled && !selected

                text: entry.text || ""
                enabled: entry.enabled !== false
                opacity: enabled ? 1 : 0.38
                implicitWidth: Math.ceil(label.implicitWidth) + 26
                implicitHeight: Math.max(30, Math.ceil(label.implicitHeight) + 12)
                width: Math.min(implicitWidth, control.availableWidth)
                padding: 0
                hoverEnabled: true
                focusPolicy: selected || control.chosen < 0 ? Qt.StrongFocus : Qt.ClickFocus
                Accessible.role: Accessible.RadioButton
                Accessible.name: text
                // "No" alone would not say what to.
                Accessible.description: control.accessibleName
                Accessible.checkable: true
                Accessible.checked: selected
                onClicked: control.picked(entry.value)
                Keys.onPressed: event => {
                    const mirrored = Qt.application.layoutDirection === Qt.RightToLeft;
                    if (event.key === Qt.Key_Up || event.key === (mirrored ? Qt.Key_Right : Qt.Key_Left)) {
                        control.step(index, -1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down || event.key === (mirrored ? Qt.Key_Left : Qt.Key_Right)) {
                        control.step(index, 1);
                        event.accepted = true;
                    }
                }

                background: Rectangle {
                    radius: 7
                    Behavior on color {
                        ColorAnimation { duration: Style.hoverDuration }
                    }
                    color: segment.selected ? Style.accent
                        : segment.down ? Style.surfaceControlPressed : segment.lit ? Style.surfaceHover : Style.surfaceHoverClear

                    FocusRing {
                        visible: segment.visualFocus
                        targetRadius: parent.radius
                    }
                }

                contentItem: Label {
                    id: label
                    text: segment.text
                    size: 14
                    horizontalAlignment: Text.AlignHCenter
                    font.weight: segment.selected ? Style.weightMedium : Style.weightRegular
                    color: segment.selected ? Style.textOnAccent : segment.lit ? Style.ink : Style.inkStatus
                }
            }
        }
    }
}
