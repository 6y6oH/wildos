import QtQuick
import QtQuick.Layouts
import WildOS.Store
import WildOS.UI as UI

// One app under "Everyday" on the Wild OS page: its icon, name and line,
// then its button and what it takes up.
Rectangle {
    id: card

    property string appKey

    implicitHeight: column.implicitHeight + 36
    radius: Metrics.radiusCard
    color: Metrics.card

    OwnAppState {
        id: own
        appKey: card.appKey
    }

    AppMenuArea {
        appKey: card.appKey
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14

        AppIcon {
            size: 52
            source: own.app ? own.app.iconSource : ""
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            UI.Label {
                Layout.fillWidth: true
                text: own.app ? own.app.name : ""
                size: 16
                font.weight: UI.Style.weightSemiBold
            }

            UI.Label {
                Layout.fillWidth: true
                text: own.app ? own.app.tagline : ""
                size: 13.5
                lineHeightMode: Text.FixedHeight
                lineHeight: UI.Style.px(19)
                color: Metrics.inkSecondary
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
        }

        Item {
            Layout.fillHeight: true
            Layout.topMargin: -14
        }

        // The button, with the size at the right, or under it when a long
        // word leaves no room beside it.
        Item {
            id: foot
            Layout.fillWidth: true
            Layout.topMargin: -14
            readonly property bool stacked: button.implicitWidth + 10 + size.implicitWidth > width
            implicitHeight: stacked ? button.implicitHeight + 6 + size.implicitHeight : button.implicitHeight

            StoreButton {
                id: button
                look: "small"
                app: own.app
                getLabel: own.getLabel
            }

            UI.Label {
                id: size
                width: Math.min(implicitWidth, foot.width)
                x: foot.stacked ? 0 : foot.width - width
                y: foot.stacked ? button.height + 6 : (button.height - height) / 2
                text: own.line
                size: 12
                color: UI.Style.inkAlpha(0.45, 0.55)
            }
        }
    }
}
