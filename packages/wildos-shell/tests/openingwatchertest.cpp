#include "openingwatcher.h"

#include <QTest>

class OpeningWatcherTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void readsWhatKWinAnswers()
    {
        const QVariantList all = OpeningWatcher::parse(QStringLiteral(
            R"([{"id":"rdp-1-1","app":"wildos-winmode-Obsidian","title":"Obsidian","line":"Starting Windows","parked":true},)"
            R"({"id":"rdp-1-2","app":"","title":"No app","line":"","parked":false}])"));
        // One that names no app has no button to wait on.
        QCOMPARE(all.size(), 1);
        const QVariantMap one = all.first().toMap();
        QCOMPARE(one[QStringLiteral("launch")].toString(), QStringLiteral("rdp-1-1"));
        QCOMPARE(one[QStringLiteral("desktopId")].toString(), QStringLiteral("wildos-winmode-obsidian"));
        QCOMPARE(one[QStringLiteral("name")].toString(), QStringLiteral("Obsidian"));
        QCOMPARE(one[QStringLiteral("line")].toString(), QStringLiteral("Starting Windows"));
        QVERIFY(one[QStringLiteral("parked")].toBool());
    }

    void nothingFromAnythingElse()
    {
        QVERIFY(OpeningWatcher::parse(QString()).isEmpty());
        QVERIFY(OpeningWatcher::parse(QStringLiteral("{}")).isEmpty());
        QVERIFY(OpeningWatcher::parse(QStringLiteral("[1, null]")).isEmpty());
    }
};

QTEST_GUILESS_MAIN(OpeningWatcherTest)
#include "openingwatchertest.moc"
