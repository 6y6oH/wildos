/* Your setup (notesqml@setup): plain questions about how the PC will be
 * used, then one screen for each yes that needs details. Calamares cannot
 * add steps while it runs, so the screens live in this one step and
 * Installer.setupPage says which is showing; the sidebar lists each screen
 * as a step and the footer's Continue and Back move between them first.
 *
 * The answers live in Installer.setup, shared with the sidebar, footer and
 * Ready to install. They go to global storage as wildosSetup for the
 * wildossetup job, which removes unwanted apps, turns on 32-bit support and
 * leaves the rest for the first sign-in (docs/installer-setup-contract.md).
 *
 * The PC's own facts (memory, virtualisation, licence, how it was started)
 * come from check-computer through Installer.machine.
 */
import io.calamares.core 1.0
import io.calamares.ui 1.0
import WildOS.Installer
import WildOS.UI as UI

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

WPage {
    id: page

    readonly property var s: Installer.setup
    readonly property var m: Installer.machine
    readonly property int memory: m.memoryGB || 0
    // Windows mode needs 8 GB; below that the question cannot be answered yes.
    readonly property bool lowMemory: memory > 0 && memory < 8
    readonly property var apps: [
        { id: "write", name: qsTr("Write") },
        { id: "tables", name: qsTr("Tables") },
        { id: "slides", name: qsTr("Slides") },
        { id: "mail", name: qsTr("Mail and Calendar") },
        { id: "notes", name: qsTr("Notes") }
    ]
    readonly property string termsUrl: "https://www.microsoft.com/en-us/useterms/retail/windows/11/useterms_retail_windows_11_english.htm"
    // Continue on the Windows programs screen waits for the terms when
    // Windows is to be set up with nobody at the PC (calamares-navigation.qml).
    readonly property bool windowsReady: !s.wm || s.wmWhen !== "now" || !!s.wmTerms
    onWindowsReadyChanged: Installer.setupBlocked = !windowsReady
    readonly property var packageOf: ({ write: "wildos-write", tables: "wildos-tables", slides: "wildos-slides",
                                        mail: "wildos-mail", notes: "wildos-notes" })

    title: ({ ask: qsTr("Your setup"), win: qsTr("Windows programs"), game: qsTr("Games"), apps: qsTr("Apps") })[Installer.setupPage] || ""
    subtitle: ({ ask: qsTr("A few questions. Any answer can be changed later in Settings."),
                 win: qsTr("A real copy of Windows runs out of sight. Its programs appear in Start like any other app."),
                 game: qsTr("Pick where your games come from. Wild OS installs those and turns on what they need."),
                 apps: qsTr("Untick anything you don't want. It all stays in the Store.") })[Installer.setupPage] || ""
    gap: 14

    function set(key, value) {
        var next = Object.assign({}, Installer.setup);
        next[key] = value;
        Installer.setup = next;
        store();
    }
    function setPick(id, on) {
        var pick = Object.assign({}, s.pick || {});
        pick[id] = on;
        set("pick", pick);
    }

    // First visit: the answers a person who presses Continue straight away
    // gets. A PC under 8 GB starts on Light on memory, as on the page.
    function defaults() {
        if (s.ready)
            return;
        var pick = {};
        for (var i = 0; i < apps.length; ++i)
            pick[apps[i].id] = true;
        // How Wild OS runs is left for the person to pick: it trades speed for
        // memory, so nothing is chosen for them and Continue waits.
        Installer.setup = { ready: true, wm: false, gm: false, apps: "all", br: "Brave",
                            feel: "", steam: true, heroic: false, ac: false,
                            wmMem: 4, wmWhen: "now", pick: pick };
    }

    function removedApps() {
        var out = [];
        for (var i = 0; i < apps.length; ++i) {
            var id = apps[i].id;
            if (s.apps === "none" || (s.apps === "pick" && !(s.pick || {})[id]))
                out.push(packageOf[id]);
        }
        return out;
    }

    function store() {
        var wm = !!s.wm && !lowMemory;
        var gm = !!s.gm;
        var answers = {
            windows: wm,
            games: gm,
            needGB: wm ? 85 : 40,
            removeApps: removedApps(),
            firstSetup: {
                version: 1,
                browser: (s.br || "Brave").toLowerCase(),
                memory: s.feel === "light" ? "save" : "speed",
                steam: gm && !!s.steam,
                heroic: gm && !!s.heroic,
                anticheat: gm && !!s.ac,
                windows: wm ? s.wmWhen : "no",
                windowsMemoryGB: s.wmMem || 4,
                windowsTerms: wm && s.wmWhen === "now" && !!s.wmTerms
            }
        };
        Global.insert("wildosSetup", answers);
        // Calamares hands a nested script object to its Python jobs as
        // nothing at all, so the wildossetup job reads this copy instead.
        Global.insert("wildosSetupJson", JSON.stringify(answers));
    }

    function onActivate() {
        if (!Installer.checking && Object.keys(Installer.machine).length === 0)
            Installer.runChecks();
        defaults();
        store();
        flick.contentY = 0;
    }
    function onLeave() { store(); }

    Connections {
        target: Installer
        function onSetupPageChanged() { flick.contentY = 0; }
        // The checks finish after the page is first shown on a slow PC.
        function onChecksChanged() {
            if (page.lowMemory && page.s.wm)
                page.set("wm", false);
            else
                page.store();
        }
    }

    HelpWindow { id: help }

    Flickable {
        id: flick
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        // Your setup's five questions are taller than the window, so the
        // bar stays in sight to say there is more below.
        ScrollBar.vertical: UI.ScrollBar {
            policy: flick.contentHeight > flick.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }

        ColumnLayout {
            id: body
            width: flick.width - 14
            spacing: 10

            // Your setup: the questions.
            ColumnLayout {
                visible: Installer.setupPage === "ask"
                Layout.fillWidth: true
                spacing: 10

                Question {
                    heading: qsTr("Do you want to run Windows programs?")
                    detail: qsTr("Microsoft Office and other Windows programs open beside your other apps, using a real copy of Windows kept in the background.")
                    cost: page.lowMemory ? qsTr("This PC has %1 GB of memory and this needs 8 GB, so it can't be turned on here.").arg(page.memory)
                                         : qsTr("Takes about 45 GB of disk, 8 GB of memory and a Windows 11 Pro licence.")
                    YesNo { value: !!page.s.wm && !page.lowMemory; yesEnabled: !page.lowMemory; onPicked: v => page.set("wm", v) }
                }

                Question {
                    heading: qsTr("Do you want to play games?")
                    detail: qsTr("Sets this PC up for Steam. Most Windows games run here without Windows.")
                    cost: qsTr("Takes a few minutes after install, plus disk space for the games.")
                    YesNo { value: !!page.s.gm; onPicked: v => page.set("gm", v) }
                }

                Question {
                    heading: qsTr("Do you want the Wild OS apps?")
                    detail: qsTr("Wild OS comes with its own office apps: Write for documents, Tables for spreadsheets and Slides for presentations, plus Mail, Calendar and Notes. Music, Videos, PDF and Capture come either way.")
                    below: Pills {
                        model: [{ v: "all", t: qsTr("Yes, all of them") }, { v: "pick", t: qsTr("Let me choose") }, { v: "none", t: qsTr("No, keep it bare") }]
                        current: page.s.apps
                        onPicked: v => page.set("apps", v)
                    }
                }

                Question {
                    heading: qsTr("Which browser do you want?")
                    detail: qsTr("Brave is built in and blocks adverts and trackers. Any other is installed when you first sign in and becomes your default.")
                    below: Pills {
                        model: [{ v: "Brave", t: "Brave" }, { v: "Firefox", t: "Firefox" }, { v: "Vivaldi", t: "Vivaldi" },
                                { v: "Opera", t: "Opera" }, { v: "Chrome", t: "Chrome" }]
                        current: page.s.br
                        onPicked: v => page.set("br", v)
                    }
                }

                Question {
                    heading: qsTr("How should Wild OS run?")
                    below: RowLayout {
                        spacing: 10
                        Repeater {
                            model: [{ v: "full", t: qsTr("Full experience"), d: qsTr("Glass, animations and widgets, tuned for speed. Best with 8 GB of memory or more.") },
                                    { v: "light", t: qsTr("Light on memory"), d: qsTr("Less running in the background, and memory compressed when idle. Best on older PCs.") }]
                            UI.ChoiceCard {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.fillHeight: true
                                title: modelData.t
                                description: modelData.d
                                checked: page.s.feel === modelData.v
                                onClicked: page.set("feel", modelData.v)
                            }
                        }
                    }
                }
            }

            // Windows programs.
            ColumnLayout {
                visible: Installer.setupPage === "win"
                Layout.fillWidth: true
                spacing: 12

                Section { text: qsTr("Can this PC do it?") }
                Box {
                    Check {
                        ok: page.memory >= 8
                        heading: qsTr("Memory")
                        detail: qsTr("%1 GB in this PC. It needs 8 GB.").arg(page.memory)
                    }
                    Check {
                        ok: !!page.m.virtualisation
                        heading: qsTr("Virtualisation")
                        detail: ok ? qsTr("Switched on.")
                                   : qsTr("Switched off in this PC's firmware. It has to be on first, and takes a minute.")
                        link: ok ? "" : qsTr("Show me how")
                        onLinkClicked: help.openOn("virtualisation")
                    }
                    Check {
                        ok: page.m.licence === "pro" || page.m.licence === "firmware"
                        heading: qsTr("Windows licence")
                        detail: page.m.licence === "pro" ? qsTr("This PC came with Windows 11 Pro, so its own licence is used. Nothing to buy.")
                              : page.m.licence === "home" ? qsTr("This PC came with Windows Home. You will be asked for a Windows 11 Pro key during setup.")
                              : page.m.licence === "firmware" ? qsTr("This PC came with a Windows licence, so it is used. If it is for Windows Home, you will be asked for a Windows 11 Pro key during setup.")
                              : qsTr("No Windows licence was found on this PC. You will be asked for a Windows 11 Pro key during setup.")
                    }
                    Check {
                        ok: true
                        heading: qsTr("Disk space")
                        detail: qsTr("About 45 GB, so give Wild OS at least 85 GB when you choose where to install.")
                    }
                }

                Section { text: qsTr("Your choices") }
                Box {
                    Choice {
                        heading: qsTr("Memory Windows may use")
                        detail: qsTr("Only while a Windows program is open")
                        model: [4, 6, 8].filter(g => g <= Math.max(4, page.memory / 2)).map(g => ({ v: g, t: qsTr("%1 GB").arg(g) }))
                        current: page.s.wmMem
                        onPicked: v => page.set("wmMem", v)
                    }
                    Choice {
                        heading: qsTr("When to set it up")
                        detail: qsTr("About 35 minutes in the background. You can use the PC meanwhile")
                        model: [{ v: "now", t: qsTr("Straight after install") }, { v: "later", t: qsTr("I'll start it later") }]
                        current: page.s.wmWhen
                        onPicked: v => page.set("wmWhen", v)
                    }
                }

                // Setting Windows up straight after install happens with
                // nobody at the PC, so Microsoft's terms are accepted here,
                // with the same words as Windows mode's own setup.
                RowLayout {
                    visible: page.s.wmWhen === "now"
                    Layout.fillWidth: true
                    spacing: 10
                    UI.CheckBox {
                        size: 14
                        Accessible.name: qsTr("I accept Microsoft's licence terms for Windows 11")
                        checked: !!page.s.wmTerms
                        onToggled: page.set("wmTerms", checked)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("I accept Microsoft's licence terms for %1").arg("<a href=\"" + page.termsUrl + "\">Windows 11</a>")
                        textFormat: Text.StyledText
                        linkColor: UI.Style.accentText
                        color: UI.Style.ink
                        font.family: UI.Style.fontFamily
                        font.pixelSize: 14
                        wrapMode: Text.WordWrap
                        onLinkActivated: link => Installer.openLink(link)
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
                        }
                    }
                }
            }

            // Games.
            ColumnLayout {
                visible: Installer.setupPage === "game"
                Layout.fillWidth: true
                spacing: 12

                Section { text: qsTr("Where do you get your games?") }
                Box {
                    padded: true
                    Tick {
                        heading: qsTr("Steam")
                        detail: qsTr("The biggest store. Most Windows games on it run here as they are.")
                        checked: !!page.s.steam
                        onToggled: on => page.set("steam", on)
                    }
                    Tick {
                        heading: qsTr("Epic Games and GOG")
                        detail: qsTr("Both in one place, through the Heroic app.")
                        checked: !!page.s.heroic
                        onToggled: on => page.set("heroic", on)
                    }
                }

                Question {
                    heading: qsTr("Do you play online games with anti-cheat?")
                    detail: qsTr("Some multiplayer games only start on a PC that can prove it hasn't been tampered with. Saying yes gets this PC ready for them.")
                    YesNo { value: !!page.s.ac; onPicked: v => page.set("ac", v) }
                }

                Section { visible: !!page.s.ac; text: qsTr("Can this PC do it?") }
                Box {
                    visible: !!page.s.ac
                    Check {
                        ok: !!page.m.uefi
                        heading: ok ? qsTr("Started the modern way") : qsTr("Started the old way")
                        detail: ok ? qsTr("This installer was started in UEFI mode.")
                                   : qsTr("This installer was started in legacy mode, where anti-cheat can never work. Restart it in UEFI mode first.")
                        link: ok ? "" : qsTr("Show me how")
                        onLinkClicked: help.openOn("uefi")
                    }
                    Check {
                        ok: !!page.m.secureBoot
                        heading: qsTr("Secure Boot")
                        detail: ok ? qsTr("Switched on.") : qsTr("Switched off. Wild OS walks you through turning it on after the install.")
                    }
                    Check {
                        ok: !!page.m.tpm2
                        heading: qsTr("Security chip")
                        detail: ok ? qsTr("This PC has a TPM 2.0 chip.") : qsTr("These games need a TPM 2.0 chip and this PC doesn't have one.")
                    }
                }

                Note {
                    good: true
                    text: qsTr("Turned on for you: 32-bit support, which Steam and many games need.")
                }
            }

            // Apps, for "Let me choose".
            ColumnLayout {
                visible: Installer.setupPage === "apps"
                Layout.fillWidth: true
                spacing: 12

                Box {
                    padded: true
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 18
                        rowSpacing: 4
                        Repeater {
                            model: page.apps
                            UI.CheckBox {
                                required property var modelData
                                size: 14
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                text: modelData.name
                                checked: (page.s.pick || {})[modelData.id] !== false
                                onToggled: page.setPick(modelData.id, checked)
                            }
                        }
                    }
                }
            }
        }
    }

    // A question on a card: the question, what it does, what it takes, and
    // the answer beside it (a control as a child) or under it (`below`).
    component Question: Rectangle {
        id: q
        property string heading
        property string detail
        property string cost
        property Item below: null
        default property alias side: sideSlot.data

        Layout.fillWidth: true
        implicitHeight: col.implicitHeight + 24
        radius: UI.Style.radiusMd
        color: UI.Style.surfaceRaised
        border.width: 1
        border.color: UI.Style.borderSubtle

        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 9

            RowLayout {
                Layout.fillWidth: true
                spacing: 18
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: q.heading
                        color: UI.Style.ink
                        font.family: UI.Style.fontFamily
                        font.pixelSize: 16
                        font.weight: UI.Style.weightMedium
                        wrapMode: Text.WordWrap
                    }
                    Body { visible: text !== ""; text: q.detail }
                    Body { visible: text !== ""; text: q.cost; subtle: true }
                }
                Item {
                    id: sideSlot
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: childrenRect.width
                    implicitHeight: childrenRect.height
                }
            }
            Item {
                visible: q.below !== null
                Layout.fillWidth: true
                implicitHeight: q.below ? q.below.implicitHeight : 0
                Component.onCompleted: if (q.below) { q.below.parent = this; q.below.width = Qt.binding(() => width); }
            }
        }
    }

    component Body: Text {
        property bool subtle: false
        Layout.fillWidth: true
        color: subtle ? UI.Style.inkSubtle : UI.Style.inkMuted
        font.family: UI.Style.fontFamily
        font.letterSpacing: UI.Style.tracking(13)
        font.pixelSize: 13
        lineHeight: 1.3
        wrapMode: Text.WordWrap
    }

    component Section: Text {
        Layout.fillWidth: true
        Layout.topMargin: 4
        color: UI.Style.ink
        font.family: UI.Style.fontFamily
        font.pixelSize: 15
        font.weight: UI.Style.weightMedium
    }

    // No and Yes side by side, as one control.
    component YesNo: Row {
        id: yn
        property bool value
        property bool yesEnabled: true
        signal picked(bool v)
        spacing: 4
        Repeater {
            model: [{ v: false, t: qsTr("No") }, { v: true, t: qsTr("Yes") }]
            Pill {
                required property var modelData
                text: modelData.t
                selected: yn.value === modelData.v
                enabled: modelData.v ? yn.yesEnabled : true
                onClicked: yn.picked(modelData.v)
            }
        }
    }

    component Pills: Flow {
        id: pills
        property var model: []
        property var current
        signal picked(var v)
        spacing: 8
        Repeater {
            model: pills.model
            Pill {
                required property var modelData
                text: modelData.t
                selected: pills.current === modelData.v
                onClicked: pills.picked(modelData.v)
            }
        }
    }

    // Not `checked`: the button's own property means something else.
    component Pill: UI.Button {
        property bool selected: false
        kind: selected ? "primary" : "secondary"
        Accessible.role: Accessible.RadioButton
        Accessible.checked: selected
    }

    // A rounded group of rows (checks or choices) or ticks.
    component Box: Rectangle {
        property bool padded: false
        default property alias rows: boxCol.data
        Layout.fillWidth: true
        implicitHeight: boxCol.implicitHeight + (padded ? 24 : 8)
        radius: UI.Style.radiusMd
        color: UI.Style.surfaceRaised
        border.width: 1
        border.color: UI.Style.borderSubtle
        ColumnLayout {
            id: boxCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: parent.padded ? 12 : 4
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: parent.padded ? 10 : 0
        }
    }

    // One requirement: a green tick, or an amber mark with what to do.
    component Check: Item {
        id: ck
        property bool ok
        property string heading
        property string detail
        property string link
        signal linkClicked()
        Layout.fillWidth: true
        implicitHeight: ckRow.implicitHeight + 18
        RowLayout {
            id: ckRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 11
            WIcon {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 2
                Layout.preferredWidth: 17
                Layout.preferredHeight: 17
                strokeWidth: 2
                stroke: ck.ok ? "#7fe0b0" : "#f5c27a"
                path: ck.ok ? "M5 12.5l4.5 4.5L19 7.5" : "M21 12a9 9 0 1 1-18 0a9 9 0 1 1 18 0 M12 11v5.5 M12 7.8v0.4"
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: ck.heading
                    color: UI.Style.ink
                    font.family: UI.Style.fontFamily
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                }
                Body { text: ck.detail }
                UI.LinkButton {
                    visible: ck.link !== ""
                    text: ck.link
                    onClicked: ck.linkClicked()
                }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: UI.Style.divider
            visible: ck.parent && ck.parent.children[ck.parent.children.length - 1] !== ck
        }
    }

    // A setting with its few choices beside it.
    component Choice: Item {
        id: ch
        property string heading
        property string detail
        property var model: []
        property var current
        signal picked(var v)
        Layout.fillWidth: true
        implicitHeight: chRow.implicitHeight + 18
        RowLayout {
            id: chRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: ch.heading
                    color: UI.Style.ink
                    font.family: UI.Style.fontFamily
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                }
                Body { text: ch.detail }
            }
            Row {
                spacing: 4
                Repeater {
                    model: ch.model
                    Pill {
                        required property var modelData
                        text: modelData.t
                        selected: ch.current === modelData.v
                        onClicked: ch.picked(modelData.v)
                    }
                }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: UI.Style.divider
            visible: ch.parent && ch.parent.children[ch.parent.children.length - 1] !== ch
        }
    }

    // A tick box with a line about it underneath.
    component Tick: ColumnLayout {
        id: tk
        property string heading
        property string detail
        property bool checked
        signal toggled(bool on)
        Layout.fillWidth: true
        spacing: 0
        UI.CheckBox {
            size: 14
            text: tk.heading
            checked: tk.checked
            onToggled: tk.toggled(checked)
        }
        Body {
            Layout.leftMargin: 30
            text: tk.detail
        }
    }

    component Note: Rectangle {
        id: note
        property bool good: true
        property string text
        Layout.fillWidth: true
        implicitHeight: noteRow.implicitHeight + 22
        radius: UI.Style.radiusMd
        color: UI.Style.surfaceRaised
        border.width: 1
        border.color: good ? UI.Style.borderSubtle : "#e0a04a"
        RowLayout {
            id: noteRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10
            WIcon {
                Layout.preferredWidth: 17
                Layout.preferredHeight: 17
                strokeWidth: 2
                stroke: note.good ? "#7fe0b0" : "#f5c27a"
                path: note.good ? "M5 12.5l4.5 4.5L19 7.5" : "M21 12a9 9 0 1 1-18 0a9 9 0 1 1 18 0 M12 11v5.5 M12 7.8v0.4"
            }
            Body { text: note.text; color: UI.Style.ink }
        }
    }
}
