import QtQuick
import QtTest
import WildOS.Mail

// Formatted mail, which the browser engine draws: laid out as its sender
// made it, with nothing of the message's own running and nothing fetched,
// and chosen, searched, scrolled and followed like the rest of Mail.
TestCase {
    id: test
    name: "page"
    when: windowShown
    width: 760
    height: 600
    visible: true

    readonly property string rows: Array.from({ length: 220 }, (x, i) => `<tr><td bgcolor="#ffffff" style="height:40px;padding:0 20px">Row number ${i + 1}</td></tr>`).join("")
    readonly property string letter: `<html><head><title>No</title><style>.hide{display:none}@media (prefers-color-scheme: dark){td{background:#000;color:#fff}}</style></head>
        <body bgcolor="#eeeeee" onload="document.body.innerHTML='ran'"><script>document.title='ran'</scr` + `ipt>
        <table width="600" align="center" id="t"><tr><td bgcolor="#ffffff"><h1 style="margin:0">Caf\u00e9 news</h1>
        <p>Read the <a href="https://example.test/offer?a=1&amp;b=2">whole <b>story</b></a> or go to the <a href="#end">end</a>.</p>
        <p class="hide">Secret caf\u00e9</p><p>The <b>ca</b>fe is open.</p></td></tr>${rows}
        <tr><td><a name="end"></a>The last line</td></tr></table></body></html>`

    Rectangle {
        id: page
        anchors.fill: parent
        color: "#ffffff"
        Flickable {
            id: flick
            anchors.fill: parent
            contentWidth: width
            contentHeight: view.contentHeight + 100
            MessageBody {
                id: view
                readonly property real bodyTop: 60
                readonly property real shownTop: Math.min(Math.max(bodyTop, flick.contentY), bodyTop + contentHeight)
                y: shownTop
                width: flick.width
                height: Math.max(0, Math.min(bodyTop + contentHeight, flick.contentY + flick.height) - shownTop)
                contentY: Math.max(0, flick.contentY - bodyTop)
                paper: true
                findColor: "#ffe08a"
                findCurrentColor: "#ff8800"
                findCurrentInk: "#000000"
                selectionColor: "#8fb4ff"
                onJumpRequested: y => test.jumped = y
            }
            Timer {
                interval: 16
                repeat: true
                running: view.dragScroll !== 0
                onTriggered: flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + view.dragScroll))
            }
        }
    }
    property real jumped: -1
    SignalSpy {
        id: links
        target: view
        signalName: "linkActivated"
    }
    SignalSpy {
        id: menus
        target: view
        signalName: "contextRequested"
    }

    function show(html) {
        view.html = html;
        tryVerify(() => view.page?.ready ?? false, 20000);
        wait(150);
    }
    function picture(name) {
        let done = false;
        verify(page.grabToImage(r => { r.saveToFile("/out/page-" + name + ".png"); done = true; }));
        tryVerify(() => done);
    }
    function pixel(x, y) {
        const shot = grabImage(page);
        return shot.pixel(x, y);
    }
    // The page's own view of itself.
    function ask(code) {
        let answer;
        view.page.run(code, r => answer = r ?? null);
        tryVerify(() => answer !== undefined);
        return answer;
    }

    function init() {
        flick.contentY = 0;
        view.findText = "";
        view.darken = false;
        view.paper = true;
        show(letter);
    }

    function test_1layout() {
        verify(view.contentHeight > 220 * 40);
        compare(view.page.fit, 1);
        picture("top");
        // The sender's dark design isn't used on a light sheet.
        compare(pixel(120, 300).toString(), "#ffffff");
        compare(pixel(20, 300).toString(), "#eeeeee");
        // Nothing of the message's own ran.
        compare(ask("find('whole story')").length, 1);
        compare(ask("find('ran')").length, 0);
    }
    function test_2wide() {
        show("<html><body><table width=\"1500\"><tr><td bgcolor=\"#00ff00\" width=\"750\">Left</td><td bgcolor=\"#ff0000\">Right</td></tr></table></body></html>");
        tryVerify(() => view.page.fit < 0.55);
        wait(150);
        picture("wide");
        verify(pixel(700, 66).r > 0.9);
        show(letter);
        compare(view.page.fit, 1);
    }
    function test_3dark() {
        view.paper = false;
        view.darken = true;
        view.surfaceColor = "#21232a";
        wait(50);
        tryVerify(() => view.page.ready);
        wait(150);
        picture("dark");
        verify(pixel(120, 300).hslLightness < 0.2);
    }
    function test_4find() {
        view.findText = "CAFE";
        tryCompare(view, "findCount", 2);
        view.findCurrent = 1;
        verify(view.findRect(1).y > view.findRect(0).y);
        verify(view.findRect(0).width > 20);
        wait(100);
        picture("find");
        view.findText = "row number 220";
        tryCompare(view, "findCount", 1);
        verify(view.findRect(0).y > 8000);
        view.findText = "";
        tryCompare(view, "findCount", 0);
    }
    function test_5scroll() {
        // A long message: the page draws part of it and moves along.
        verify(view.contentHeight > view.page.drawnHeight);
        for (const y of [500, 2000, 3500, 5200, view.contentHeight - 560, 4000, 0]) {
            flick.contentY = y;
            tryVerify(() => !view.page.moving, 3000);
            wait(120);
            verify(view.page.drawnTop <= view.contentY + 1, `${y}: ${view.page.drawnTop} ${view.contentY}`);
            verify(view.page.drawnTop + view.page.drawnHeight >= view.contentY + view.height - 1);
            // What is drawn is the part of the message that belongs there.
            let row = ask(`at(300, ${view.contentY + 300 - view.page.drawnTop})`);
            if (row.length > 20) {
                // Between two rows.
                row = ask(`at(300, ${view.contentY + 306 - view.page.drawnTop})`);
            }
            view.findText = row;
            tryVerify(() => view.findCount > 0, 2000, row);
            const place = view.findRect(0);
            verify(Math.abs(place.y - view.contentY - 300) < 45, `${y}: ${row} at ${place.y - view.contentY}`);
            picture("scroll-" + Math.round(y));
            view.findText = "";
            wait(50);
        }
    }
    function test_6wheel() {
        mouseWheel(page, 300, 300, 0, -240);
        tryVerify(() => flick.contentY > 20);
    }
    function test_7links() {
        view.findText = "whole story";
        tryCompare(view, "findCount", 1);
        const r = view.findRect(0);
        view.findText = "";
        const x = r.x + r.width / 2;
        const y = 60 + r.y + r.height / 2;
        mouseMove(page, x, y);
        mouseMove(page, x + 1, y);
        tryCompare(view, "hoveredLink", "https://example.test/offer?a=1&b=2");
        compare(view.hoveredLinkText, "whole story");
        links.clear();
        mouseClick(page, x, y);
        tryCompare(links, "count", 1);
        compare(links.signalArguments[0][0], "https://example.test/offer?a=1&b=2");
        menus.clear();
        mouseClick(page, x, y, Qt.RightButton);
        tryCompare(menus, "count", 1);
        verify(Math.abs(menus.signalArguments[0][1] - x) < 2);
        verify(Math.abs(menus.signalArguments[0][2] + 60 - y) < 2);
        // Still the same page.
        compare(view.page.ready, true);
        view.findText = " end.";
        wait(50);
        view.findText = "to the end";
        tryCompare(view, "findCount", 1);
        const e = view.findRect(0);
        mouseClick(page, e.x + e.width - 8, 60 + e.y + e.height / 2);
        tryVerify(() => test.jumped > 8000);
    }
    function test_8choose() {
        mousePress(page, 110, 75);
        mouseMove(page, 200, 120);
        mouseMove(page, 420, 130);
        mouseRelease(page, 420, 130);
        tryVerify(() => view.hasSelection);
        verify(view.selectedText().indexOf("news") >= 0, view.selectedText());
        compare(flick.contentY, 0);
        keySequence(StandardKey.Copy);
        wait(50);
        view.clearSelection();
        tryVerify(() => !view.hasSelection);
        keySequence(StandardKey.SelectAll);
        tryVerify(() => view.selectedText().indexOf("The last line") > 0);
        verify(view.selectedText().indexOf("Secret") < 0);
        view.clearSelection();
        tryVerify(() => !view.hasSelection);
        // Past the bottom the message follows.
        mousePress(page, 120, 300);
        mouseMove(page, 130, 400);
        mouseMove(page, 130, 598);
        tryVerify(() => flick.contentY > 300, 5000);
        mouseRelease(page, 130, 598);
        tryCompare(view, "dragScroll", 0);
        verify(view.selectedText().split("Row number").length > 12, view.selectedText().length);
    }
    function test_9plain() {
        view.html = "<div class=\"plain\">Only words<br></div>";
        compare(view.page, null);
        tryVerify(() => view.contentHeight > 10 && view.contentHeight < 60);
        compare(view.formatted, false);
    }
}
