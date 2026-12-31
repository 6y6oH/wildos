// wildos-disks: Disks, the Wild OS drives app. Shows what is on each drive
// and changes it: volumes grow, shrink, get a new name, are checked, erased,
// removed and made. Changes wait in a list until they are agreed to, and are
// then made by a helper that runs as administrator (service/).
//
// One instance: a second start brings the window forward.

#include <KDBusService>
#include <KWindowSystem>

#include <QApplication>
#include <QCommandLineParser>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>

int main(int argc, char *argv[])
{
    // A QApplication, not a QGuiApplication: only then does the KDE
    // platform theme hand dialogs to the Wild OS ones.
    QApplication app(argc, argv);
    // KDBusService takes the D-Bus name org.wildos.disks from this domain
    // and name, the name in the desktop file.
    app.setOrganizationDomain(QStringLiteral("wildos.org"));
    app.setOrganizationName(QStringLiteral("wildos"));
    app.setApplicationName(QStringLiteral("disks"));
    app.setApplicationDisplayName(QStringLiteral("Disks"));
    app.setApplicationVersion(QStringLiteral(WILDOS_DISKS_VERSION));
    app.setDesktopFileName(QStringLiteral("org.wildos.disks"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("wildos-disks")));

    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("Wild OS Disks"));
    parser.addHelpOption();
    parser.addVersionOption();
    parser.process(app);

    KDBusService service(KDBusService::Unique);

    QQuickStyle::setStyle(QStringLiteral("Basic"));
    QQuickWindow::setDefaultAlphaBuffer(true);

    QQmlApplicationEngine engine;
    engine.loadFromModule("WildOS.Disks", "Main");
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    window->show();
    QObject::connect(&service, &KDBusService::activateRequested, window, [window] {
        KWindowSystem::updateStartupId(window);
        if (window->windowStates() & Qt::WindowMinimized) {
            window->showNormal();
        }
        window->raise();
        KWindowSystem::activateWindow(window);
    });
    return app.exec();
}
