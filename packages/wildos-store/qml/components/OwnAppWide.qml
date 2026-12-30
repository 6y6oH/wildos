import QtQuick
import WildOS.Store
import WildOS.UI as UI

// A wide card under "For downtime" on the Wild OS page, on a colour of its
// own that stays dark in either scheme.
Rectangle {
    id: card

    property string appKey
    property string body

    implicitHeight: Math.max(72, words.implicitHeight, button.implicitHeight) + 44
    radius: Metrics.radiusCard

    OwnAppState {
        id: own
        appKey: card.appKey
    }

    AppMenuArea {
        appKey: card.appKey
    }

    AppIcon {
        id: icon
        x: 22
        anchors.verticalCenter: parent.verticalCenter
        size: 72
        source: own.app ? own.app.iconSource : ""
    }

    Column {
        id: words
        anchors.left: icon.right
        anchors.leftMargin: 18
        anchors.right: button.left
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        UI.Label {
            width: parent.width
            text: own.app ? own.app.name : ""
            size: 18
            font.weight: UI.Style.weightSemiBold
            color: Metrics.onPhoto
        }

        UI.Label {
            width: parent.width
            text: card.body
            size: 14
            lineHeightMode: Text.FixedHeight
            lineHeight: UI.Style.px(20)
            color: Metrics.onPhotoAlpha(0.72)
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }
    }

    StoreButton {
        id: button
        anchors.right: parent.right
        anchors.rightMargin: 22
        anchors.verticalCenter: parent.verticalCenter
        look: "small"
        onDark: true
        app: own.app
        getLabel: own.getLabel
    }
}
