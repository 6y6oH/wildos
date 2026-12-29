// wildos-camera: Camera, for a photo or a short video from the webcam.
// Photos go to Pictures and videos to Videos; nothing goes online.
//
// One instance: a second start brings the window of the running one forward.

#include "cameraapp.h"

#include <KDBusService>

#include <QApplication>
#include <QColor>
#include <QCommandLineParser>
#include <QDebug>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlError>
#include <QQmlIncubationController>
#include <QQmlIncubator>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

namespace
{
// Builds the window a little at a time between turns of the event loop,
// so the splash can come up and animate while it is made.
class Incubation : public QQmlIncubationController
{
public:
    Incubation()
    {
        m_timer.setInterval(16);
        QObject::connect(&m_timer, &QTimer::timeout, &m_timer, [this]() {
            incubateFor(12);
        });
    }

protected:
    // Runs only while something is being built, so an open app that is
    // doing nothing leaves the processor asleep.
    void incubatingObjectCountChanged(int count) override
    {
        if (count == 0) {
            m_timer.stop();
        } else if (!m_timer.isActive()) {
            m_timer.start();
        }
    }

private:
    QTimer m_timer;
};

// The launch splash (SplashDaily.dc), in the icon's violet.
QObject *makeSplash(QQmlEngine *engine)
{
    QQmlComponent component(engine, QStringLiteral("WildOS.UI"), QStringLiteral("LoadingSplash"));
    const QVariantMap properties{
        {QStringLiteral("appName"), QStringLiteral("Camera")},
        {QStringLiteral("iconSource"), QUrl(QStringLiteral("file:///usr/share/icons/hicolor/scalable/apps/wildos-camera.svg"))},
        {QStringLiteral("accent"), QColor(QStringLiteral("#b48bff"))},
        {QStringLiteral("accentDeep"), QColor(QStringLiteral("#5b2fc4"))},
        {QStringLiteral("status"), QCoreApplication::translate("main", "Getting ready")},
        {QStringLiteral("noteStart"), QCoreApplication::translate("main", "Photos and videos from your webcam")},
        {QStringLiteral("noteEnd"), QCoreApplication::translate("main", "Kept in Pictures and Videos")},
        {QStringLiteral("showDelay"), 400},
        {QStringLiteral("minimumTime"), 0},
    };
    QObject *splash = component.createWithInitialProperties(properties);
    if (!qobject_cast<QQuickWindow *>(splash)) {
        delete splash;
        return nullptr;
    }
    return splash;
}
}

int main(int argc, char *argv[])
{
    // Webcam pictures are small enough for the processor. Unless told so, Qt
    // tries every kind of video decoder and encoder the graphics card has
    // before the window can open. A lone comma is an empty list.
    qputenv("QT_FFMPEG_DECODING_HW_DEVICE_TYPES", ",");
    qputenv("QT_FFMPEG_ENCODING_HW_DEVICE_TYPES", ",");
    // A QApplication, not a QGuiApplication: only then does the KDE
    // platform theme hand dialogs to the Wild OS ones.
    QApplication app(argc, argv);
    // KDBusService takes the D-Bus name org.wildos.camera from this domain
    // and name, the name in the desktop file.
    app.setOrganizationDomain(QStringLiteral("wildos.org"));
    app.setOrganizationName(QStringLiteral("wildos"));
    app.setApplicationName(QStringLiteral("camera"));
    app.setApplicationDisplayName(QStringLiteral("Camera"));
    app.setApplicationVersion(QStringLiteral(WILDOS_CAMERA_VERSION));
    app.setDesktopFileName(QStringLiteral("org.wildos.camera"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("wildos-camera")));

    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("Wild OS Camera"));
    parser.addHelpOption();
    parser.addVersionOption();
    parser.process(app);

    KDBusService service(KDBusService::Unique);

    QQuickStyle::setStyle(QStringLiteral("Basic"));
    QQuickWindow::setDefaultAlphaBuffer(true);

    CameraApp *camera = CameraApp::instance();

    // Declared before the engine, which only borrows it.
    Incubation incubation;
    QQmlApplicationEngine engine;
    engine.setIncubationController(&incubation);
    // Qt.quit(), once a window closed mid-recording has finished its work.
    QObject::connect(&engine, &QQmlEngine::quit, &app, &QCoreApplication::quit, Qt::QueuedConnection);
    QObject::connect(&service, &KDBusService::activateRequested, camera, &CameraApp::showMain);

    QObject *splash = makeSplash(&engine);
    QQmlComponent home(&engine);
    QQmlIncubator incubator(QQmlIncubator::Asynchronous);
    if (splash) {
        // Built hidden behind the splash and shown as it fades.
        incubator.setInitialProperties({{QStringLiteral("visible"), false}});
    }

    QTimer poll;
    poll.setInterval(16);
    QObject::connect(&poll, &QTimer::timeout, &app, [&]() {
        if (incubator.isLoading()) {
            return;
        }
        poll.stop();
        if (incubator.isError()) {
            for (const QQmlError &e : incubator.errors()) {
                qWarning().noquote() << e.toString();
            }
            QCoreApplication::exit(1);
            return;
        }
        QObject *object = incubator.object();
        QQmlEngine::setObjectOwnership(object, QQmlEngine::CppOwnership);
        object->setParent(&engine);
        auto *window = qobject_cast<QQuickWindow *>(object);
        camera->setMainWindow(window);
        if (splash) {
            if (window) {
                // Shown as the splash starts to fade, so the two overlap. An older
                // WildOS.UI has no leaving() and says finished() after the fade.
                const char *cue = splash->metaObject()->indexOfSignal("leaving()") >= 0 ? SIGNAL(leaving()) : SIGNAL(finished());
                QObject::connect(splash, cue, window, SLOT(show()));
                QObject::connect(splash, cue, window, SLOT(requestActivate()));
            }
            QMetaObject::invokeMethod(splash, "finish");
        }
    });
    bool started = false;
    auto create = [&]() {
        if (started) {
            return;
        }
        started = true;
        if (home.isError()) {
            qWarning().noquote() << home.errorString();
            QCoreApplication::exit(1);
            return;
        }
        home.create(incubator);
        poll.start();
    };
    QObject::connect(&home, &QQmlComponent::statusChanged, &app, [&](QQmlComponent::Status status) {
        if (status == QQmlComponent::Ready || status == QQmlComponent::Error) {
            create();
        }
    });
    home.loadFromModule("WildOS.Camera", "Main", QQmlComponent::Asynchronous);
    if (home.status() == QQmlComponent::Ready || home.status() == QQmlComponent::Error) {
        create();
    }
    const int code = app.exec();
    // The window goes while the engine is still whole: as the engine's child
    // it went after the QML state, and a dialog left open crashed the app on
    // its way out.
    delete incubator.object();
    return code;
}
