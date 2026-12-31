pragma Singleton

import QtQuick

QtObject {
    property bool any: false
    property int revision: 0
    property var services: []
    property bool ready: true

    function canAdd() {
        return ready;
    }
    function serviceName(kind) {
        return { onedrive: "OneDrive", drive: "Google Drive", dropbox: "Dropbox", nextcloud: "Nextcloud" }[kind] ?? "";
    }
    function logo(kind) {
        return "";
    }
}
