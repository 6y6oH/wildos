import QtQuick
import QtWebEngine
import WildOS.MailWeb

// A message as a page, drawn by the browser engine. As tall as the message,
// up to a few screens of it: past that it is a window onto the message that
// moves along as the pane is scrolled.
Item {
    id: view

    // The MailPage it shows.
    property QtObject page: null
    // Everything around it that it shows itself by, see MessageBody.
    property color backgroundColor: "transparent"
    property color darkSurface: "transparent"
    property color selectionColor
    property color findColor
    property color findCurrentColor
    property color findCurrentInk
    property real textScale: 1
    property real contentY: 0
    property real visibleHeight: height

    property real contentHeight: 0
    property bool ready: false
    property string hoveredLink
    property string hoveredLinkText
    property string selectedText
    property var findRects: []
    property string findText
    property int findCurrent: -1
    property real dragScroll: 0
    property bool broken: false
    // The page before this one can still be talking while this one loads.
    property bool opening: false

    signal linkActivated(string url, string text)
    signal contextRequested(string link, string text, real x, real y)
    signal jumpRequested(real y)
    signal changed()

    // A name for what the page script says, which nothing in the message
    // could know.
    readonly property string word: "wildos" + Math.random().toString(36).slice(2) + Math.random().toString(36).slice(2) + ":"
    // Mail wider than the pane is shown smaller instead of cut off.
    property real fit: 1
    readonly property real zoom: textScale * fit
    // How much of the message the engine draws at once.
    readonly property real drawnHeight: Math.min(Math.ceil(contentHeight), Math.max(2400, Math.ceil(visibleHeight * 3)))
    property real drawnTop: 0
    property bool moving: false

    function colours() {
        return { selection: css(selectionColor), found: css(findColor), here: css(findCurrentColor), hereInk: css(findCurrentInk) };
    }
    function css(c) {
        return `rgba(${Math.round(c.r * 255)}, ${Math.round(c.g * 255)}, ${Math.round(c.b * 255)}, ${c.a})`;
    }
    function run(code, answer) {
        web.runJavaScript("globalThis.wildos?." + code, WebEngineScript.ApplicationWorld, answer ?? (() => {}));
    }
    function copy() {
        if (selectedText.length > 0) {
            page.copyWords(selectedText);
        }
    }
    function selectAll() {
        run("selectAll()");
    }
    function clearSelection() {
        run("clear()");
    }
    function findAgain() {
        if (!ready) {
            return;
        }
        run(`find(${JSON.stringify(findText)})`, rects => {
            view.findRects = rects ?? [];
            view.showFound();
        });
    }
    function showFound() {
        run(`here(${findCurrent})`);
    }
    onFindTextChanged: findAgain()
    onFindCurrentChanged: showFound()

    function open() {
        ready = false;
        opening = true;
        moving = false;
        cover.visible = false;
        drawnTop = 0;
        fit = 1;
        selectedText = "";
        hoveredLink = "";
        dragScroll = 0;
        const address = page?.address.toString() ?? "";
        MailWeb.attach(page, address.split("/")[2] ?? "");
        if (address.length > 0) {
            web.url = page.address;
        } else {
            contentHeight = 0;
            findRects = [];
        }
    }
    onPageChanged: open()
    Connections {
        target: view.page
        function onAddressChanged() {
            view.open();
        }
        function onPlateWanted(address) {
            if (view.darkSurface.a > 0) {
                plates.push(address);
                view.run(`plate(${JSON.stringify(address)})`);
            }
        }
        function onPdfWanted(size, landscape) {
            paper.active = true;
            paper.item.make(size, landscape);
        }
    }
    property var plates: []

    function heard(kind, values) {
        if (opening && kind !== "here") {
            return;
        }
        switch (kind) {
        case "here":
            opening = false;
            run(`start({ colours: ${JSON.stringify(colours())}, surface: ${JSON.stringify(darkSurface.a > 0 ? css(darkSurface) : "")} })`);
            break;
        case "ready":
            ready = true;
            for (const address of plates) {
                run(`plate(${JSON.stringify(address)})`);
            }
            plates = [];
            findAgain();
            changed();
            break;
        case "size": {
            const [tall, wide, room] = values;
            contentHeight = Math.ceil(tall * zoom);
            // Wider than it was given: smaller, so all of it shows.
            if (wide > room + 1) {
                const smaller = Math.max(0.4, fit * room / wide);
                if (smaller < fit - 0.005) {
                    fit = smaller;
                }
            }
            if (ready && findText.length > 0) {
                run("places()", rects => view.findRects = rects ?? []);
            }
            look();
            break;
        }
        case "moved":
            arrived.restart();
            break;
        case "hover":
            hoveredLink = values[0];
            hoveredLinkText = values[1];
            break;
        case "link":
            linkActivated(values[0], values[1]);
            break;
        case "menu":
            hoveredLink = values[0];
            hoveredLinkText = values[1];
            contextRequested(values[0], values[1], values[2] * zoom, values[3] * zoom + drawnTop - contentY);
            break;
        case "jump":
            jumpRequested(values[0] * zoom);
            break;
        case "chosen":
            selectedText = values[0];
            break;
        case "drag": {
            // Faster the further past the edge, as Windows scrolls a selection.
            const y = values[0] * zoom + drawnTop - contentY;
            const margin = 8;
            const past = y < margin ? y - margin : y > visibleHeight - margin ? y - (visibleHeight - margin) : 0;
            dragScroll = past === 0 ? 0 : Math.sign(past) * Math.min(60, Math.max(2, Math.abs(past) / 3));
            break;
        }
        case "drop":
            dragScroll = 0;
            break;
        }
    }
    property real lastY: 0
    onContentYChanged: {
        if (dragScroll !== 0) {
            run(`extend(${(contentY - lastY) / zoom})`);
        }
        lastY = contentY;
        look();
    }
    onWidthChanged: fit = 1
    onVisibleHeightChanged: look()

    // Whether the part drawn still reaches past what is on show.
    function look() {
        if (moving || !ready || contentHeight <= drawnHeight) {
            if (contentHeight <= drawnHeight && drawnTop !== 0 && !moving) {
                move(0);
            }
            return;
        }
        const spare = visibleHeight / 2;
        const last = contentHeight - drawnHeight;
        if ((contentY < drawnTop + spare && drawnTop > 0) || (contentY + visibleHeight > drawnTop + drawnHeight - spare && drawnTop < last)) {
            move(Math.max(0, Math.min(last, Math.round(contentY + visibleHeight / 2 - drawnHeight / 2))));
        }
    }
    // What is drawn now stays where it is, as a picture, until the page has
    // drawn the part that comes next.
    property real nextTop: 0
    function move(top) {
        if (Math.abs(top - drawnTop) < 1) {
            return;
        }
        moving = true;
        nextTop = top;
        cover.y = Qt.binding(() => cover.at - view.contentY);
        cover.at = drawnTop;
        cover.height = web.height;
        cover.visible = true;
        cover.scheduleUpdate();
    }
    Timer {
        id: arrived
        interval: 34
        onTriggered: {
            view.moving = false;
            cover.visible = false;
            view.look();
        }
    }

    WebEngineView {
        id: web
        y: view.drawnTop - view.contentY
        width: view.width
        height: Math.max(1, view.drawnHeight)
        opacity: view.moving && view.drawnTop === view.nextTop ? 0 : 1
        profile: MailWeb.profile
        backgroundColor: view.backgroundColor
        zoomFactor: Math.max(0.25, Math.min(5, view.zoom))
        settings.javascriptEnabled: false
        settings.localStorageEnabled: false
        settings.localContentCanAccessRemoteUrls: false
        settings.localContentCanAccessFileUrls: false
        settings.pluginsEnabled: false
        settings.errorPageEnabled: false
        settings.webGLEnabled: false
        settings.showScrollBars: false
        settings.dnsPrefetchEnabled: false
        settings.hyperlinkAuditingEnabled: false
        settings.focusOnNavigationEnabled: false
        settings.linksIncludedInFocusChain: false
        settings.touchIconsEnabled: false
        settings.fullScreenSupportEnabled: false
        settings.printElementBackgrounds: true

        Component.onCompleted: userScripts.collection = [{
            name: "wildos",
            sourceCode: MailWeb.script(view.word),
            injectionPoint: WebEngineScript.DocumentReady,
            worldId: WebEngineScript.ApplicationWorld
        }]

        onJavaScriptConsoleMessage: (level, message, line, source) => {
            if (message.startsWith(view.word)) {
                const [kind, ...values] = JSON.parse(message.slice(view.word.length));
                view.heard(kind, values);
            }
        }
        // It only ever goes where Mail sends it.
        onNavigationRequested: request => {
            if (request.url.toString() !== view.page.address.toString()) {
                request.reject();
            }
        }
        onNewWindowRequested: () => {}
        onContextMenuRequested: request => request.accepted = true
        onPermissionRequested: permission => permission.deny()
        onRenderProcessTerminated: (status) => {
            if (status !== WebEngineView.NormalTerminationStatus) {
                view.broken = true;
            }
        }
    }

    ShaderEffectSource {
        id: cover
        property real at: 0
        width: view.width
        visible: false
        live: false
        sourceItem: web
        onScheduledUpdateCompleted: {
            if (view.moving && view.drawnTop !== view.nextTop) {
                view.drawnTop = view.nextTop;
                view.run(`moveTo(${view.nextTop / view.zoom})`);
            }
        }
    }

    PageInput {
        page: web
        onCopyPressed: view.copy()
        onSelectAllPressed: view.selectAll()
    }

    // The message laid out for paper, made only while printing.
    Loader {
        id: paper
        active: false
        sourceComponent: WebEngineView {
            id: sheet
            property int size: 0
            property bool landscape: false
            visible: false
            width: 794
            height: 1123
            profile: MailWeb.profile
            settings.javascriptEnabled: false
            settings.errorPageEnabled: false
            settings.printElementBackgrounds: true
            function make(paperSize, sideways) {
                size = paperSize;
                landscape = sideways;
                if (url.toString() === view.page.paperAddress.toString() && !loading) {
                    send();
                } else {
                    url = view.page.paperAddress;
                }
            }
            function send() {
                printToPdf(pdf => view.page.takePdf(pdf), size, landscape ? WebEngineView.Landscape : WebEngineView.Portrait);
            }
            onNavigationRequested: request => {
                if (request.url.toString() !== view.page.paperAddress.toString()) {
                    request.reject();
                }
            }
            onLoadingChanged: info => {
                if (info.status === WebEngineView.LoadSucceededStatus) {
                    send();
                } else if (info.status === WebEngineView.LoadFailedStatus) {
                    view.page.takePdf("");
                }
            }
        }
    }
}
