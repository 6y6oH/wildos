pragma Singleton

import QtQuick
import WildOS.UI as UI

// What the "Messages for Wild OS" design adds to the kit: the bubbles, the
// round pictures, a few icons, and how a time is written.
QtObject {
    id: look

    function mixed(under: color, over: color, share: real): color {
        return Qt.rgba(under.r + (over.r - under.r) * share, under.g + (over.g - under.g) * share, under.b + (over.b - under.b) * share, 1);
    }

    // Behind the chat in a window: a step deeper than the list.
    readonly property color deep: UI.Style.contrast ? "#000000" : UI.Style.dark ? UI.Style.tinted(21, 23, 30, 1) : "#fbfbfc"
    readonly property color bubble: UI.Style.contrast ? "#000000" : UI.Style.dark ? UI.Style.tinted(41, 44, 54, 1) : "#e9eaed"
    readonly property color bubbleMine: UI.Style.contrast ? UI.Style.accent : UI.Style.glacier ? (UI.Style.dark ? "#35486f" : "#d3dff8")
        : UI.Style.dark ? mixed(deep, UI.Style.accent, 0.32) : mixed("#ffffff", UI.Style.accent, 0.21)
    readonly property color inkMine: UI.Style.contrast ? UI.Style.textOnAccent : UI.Style.dark ? "#ffffff" : Qt.rgba(0, 0, 0, 0.9)
    readonly property color sub: UI.Style.inkAlpha(0.6, 0.6)
    readonly property color field: UI.Style.contrast ? "#000000" : UI.Style.dark ? Qt.rgba(1, 1, 1, 0.06) : "#ffffff"
    readonly property color fieldEdge: UI.Style.contrast ? UI.Style.contrastEdge : UI.Style.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.16)
    readonly property color panel: UI.Style.contrast ? "#000000" : UI.Style.dark ? UI.Style.tinted(35, 37, 41, 1) : "#f0f0f0"
    readonly property string found: UI.Style.dark ? "#5b7099" : "#c4d5fb"

    readonly property var faces: [["#ff9a8b", "#d9577a"], ["#6cc3ff", "#2f74d6"], ["#7fd8a4", "#2f9464"], ["#ffc56b", "#e0862f"],
        ["#c3a1ff", "#7b52d6"], ["#ff9cc7", "#d44c87"], ["#7fd6cf", "#2a8f93"], ["#9aa6c4", "#59658a"]]

    readonly property string compose: "M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7M18.4 2.6a1 1 0 0 1 3 3l-9 9a2 2 0 0 1-.9.5l-2.9.8a.5.5 0 0 1-.6-.6l.8-2.9a2 2 0 0 1 .5-.8z"
    readonly property string side: "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM15 3v18"
    readonly property string enlarge: "M15 3h6v6M21 3l-7 7M3 21l7-7M9 21H3v-6"
    readonly property string clip: "M16 6l-8.414 8.586a2 2 0 0 0 2.829 2.829l8.414-8.586a4 4 0 1 0-5.657-5.657l-8.379 8.551a6 6 0 1 0 8.485 8.485l8.379-8.551"
    readonly property string calendarPlus: "M16 18h6M16 2v3M19 15v6M21 11.5V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h8.3M3 9h18M8 2v3"
    readonly property string person: "M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2M5 7a4 4 0 1 0 8 0a4 4 0 1 0-8 0zM19 8v6M22 11h-6"
    readonly property string smile: "M2 12a10 10 0 1 0 20 0a10 10 0 1 0-20 0zM15 10V9M16.5 15a6 6 0 0 1-9 0M9 10V9"

    function dayStart(when: date): double {
        return new Date(when.getFullYear(), when.getMonth(), when.getDate()).getTime();
    }
    function daysAgo(ms: double): int {
        return Math.round((dayStart(new Date()) - dayStart(new Date(ms))) / 86400000);
    }
    function clock(ms: double): string {
        return Qt.locale(UI.RegionFormat.time).toString(new Date(ms), UI.TimeFormat.shortFormat);
    }
    function longDay(when: date): string {
        return Qt.locale().toString(when, UI.RegionFormat.weekdayAndDay);
    }
    // In the list: the time today, then Yesterday, the weekday, the date.
    function shortTime(ms: double): string {
        const ago = daysAgo(ms);
        if (!ms) {
            return "";
        }
        return ago <= 0 ? clock(ms) : ago === 1 ? qsTr("Yesterday") : ago < 7 ? Qt.locale().toString(new Date(ms), "ddd")
             : new Date(ms).toLocaleDateString(Qt.locale(UI.RegionFormat.time), Locale.ShortFormat);
    }
    // Over the first message of a day.
    function day(ms: double): string {
        const ago = daysAgo(ms);
        return ago <= 0 ? qsTr("Today") : ago === 1 ? qsTr("Yesterday") : ago < 7 ? Qt.locale().toString(new Date(ms), "dddd") : longDay(new Date(ms));
    }

    function escaped(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/\n/g, " ");
    }

    function plain(message: var): string {
        if (!message) {
            return "";
        }
        return message.code && Phone.hideCodes ? qsTr("Verification code") : message.text ? message.text.replace(/\s+/g, " ")
             : message.picture ? qsTr("Picture") : message.file ? qsTr("File") : "";
    }
    // The line under a name.
    function preview(message: var): string {
        const text = plain(message);
        return !message || text.length === 0 ? "" : message.out ? qsTr("You: %1").arg(text) : message.by ? qsTr("%1: %2").arg(message.by).arg(text) : text;
    }
}
