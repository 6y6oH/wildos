#include "mailweb.h"

#include <QBuffer>
#include <QFile>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QWebEngineUrlRequestInfo>
#include <QWebEngineUrlRequestJob>
#include <QWebEngineUrlScheme>

#include "../src/pagesource.h"

using namespace Qt::StringLiterals;

namespace
{
// As the plug-in is loaded: once QtWebEngine itself has been, the engine
// takes no more schemes.
const bool registered = [] {
    QWebEngineUrlScheme scheme(WILDOS_MAIL_SCHEME);
    scheme.setSyntax(QWebEngineUrlScheme::Syntax::Host);
    scheme.setFlags(QWebEngineUrlScheme::SecureScheme);
    QWebEngineUrlScheme::registerScheme(scheme);
    return true;
}();

class Gate : public QWebEngineUrlRequestInterceptor
{
public:
    explicit Gate(MailWeb *web)
        : QWebEngineUrlRequestInterceptor(web)
        , m_web(web)
    {
    }
    void interceptRequest(QWebEngineUrlRequestInfo &info) override
    {
        const QUrl wanted = info.requestUrl();
        if (wanted.scheme() == QLatin1String(WILDOS_MAIL_SCHEME) || wanted.scheme() == "data"_L1 || wanted == QUrl(u"about:blank"_s)) {
            return;
        }
        // A picture from the web is fetched by Mail, when it may be.
        if (info.resourceType() == QWebEngineUrlRequestInfo::ResourceTypeImage && info.requestMethod() == "GET") {
            const QString host = info.firstPartyUrl().host();
            if (const PageSource *source = m_web->sourceFor(host); source && source->allows(wanted)) {
                info.redirect(QUrl(QStringLiteral(WILDOS_MAIL_SCHEME "://%1/web/%2")
                                       .arg(host, QString::fromLatin1(wanted.toEncoded().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)))));
                return;
            }
        }
        info.block(true);
    }

private:
    MailWeb *m_web;
};

class Answers : public QWebEngineUrlSchemeHandler
{
public:
    explicit Answers(MailWeb *web)
        : QWebEngineUrlSchemeHandler(web)
        , m_web(web)
    {
    }
    void requestStarted(QWebEngineUrlRequestJob *job) override
    {
        PageSource *source = m_web->sourceFor(job->requestUrl().host());
        if (!source || job->requestMethod() != "GET") {
            job->fail(QWebEngineUrlRequestJob::RequestDenied);
            return;
        }
        source->give(job->requestUrl(), [job = QPointer(job)](const QByteArray &type, const QByteArray &data) {
            if (!job) {
                return;
            }
            if (data.isEmpty()) {
                job->fail(QWebEngineUrlRequestJob::UrlNotFound);
                return;
            }
            auto *body = new QBuffer(job);
            body->setData(data);
            job->reply(type, body);
        });
    }

private:
    MailWeb *m_web;
};
}

MailWeb::MailWeb(QObject *parent)
    : QObject(parent)
{
    m_profile = new QQuickWebEngineProfile(this);
    m_profile->setOffTheRecord(true);
    m_profile->setPersistentCookiesPolicy(QQuickWebEngineProfile::NoPersistentCookies);
    m_profile->setHttpCacheType(QQuickWebEngineProfile::NoCache);
    m_profile->setSpellCheckEnabled(false);
    m_profile->setUrlRequestInterceptor(new Gate(this));
    m_profile->installUrlSchemeHandler(WILDOS_MAIL_SCHEME, new Answers(this));
    connect(m_profile, &QQuickWebEngineProfile::downloadRequested, this, [](QQuickWebEngineDownloadRequest *) {
        // Left unanswered, a download is refused.
    });
}

void MailWeb::attach(QObject *page, const QString &host)
{
    m_pages.removeIf([](const auto &entry) {
        return !entry.value();
    });
    if (!host.isEmpty()) {
        m_pages.insert(host, page);
    }
}

PageSource *MailWeb::sourceFor(const QString &host) const
{
    return qobject_cast<PageSource *>(m_pages.value(host).data());
}

QString MailWeb::script(const QString &word) const
{
    QFile file(u":/qt/qml/WildOS/MailWeb/page.js"_s);
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }
    return QString::fromUtf8(file.readAll()).replace("@WORD@"_L1, word);
}

void PageInput::setPage(QQuickItem *page)
{
    if (page == m_page) {
        return;
    }
    m_page = page;
    if (page) {
        watch(page);
    }
    Q_EMIT pageChanged();
}

// The engine adds the item that takes its input later, and a new one when
// the page's process changes.
void PageInput::watch(QQuickItem *item)
{
    item->installEventFilter(this);
    connect(item, &QQuickItem::childrenChanged, this, [this, item] {
        const auto children = item->childItems();
        for (QQuickItem *child : children) {
            child->disconnect(this);
            watch(child);
        }
    });
    const auto children = item->childItems();
    for (QQuickItem *child : children) {
        watch(child);
    }
}

bool PageInput::eventFilter(QObject *watched, QEvent *event)
{
    switch (event->type()) {
    case QEvent::Wheel:
    case QEvent::NativeGesture:
    case QEvent::TouchBegin:
    case QEvent::TouchUpdate:
    case QEvent::TouchEnd:
    case QEvent::KeyRelease:
    case QEvent::InputMethod:
        event->ignore();
        return true;
    case QEvent::MouseButtonPress: {
        // A mouse chooses text; a finger drags the pane.
        const auto *mouse = static_cast<QMouseEvent *>(event);
        const bool finger = mouse->device() && mouse->device()->type() == QInputDevice::DeviceType::TouchScreen;
        if (auto *item = qobject_cast<QQuickItem *>(watched)) {
            item->setKeepMouseGrab(!finger && mouse->button() == Qt::LeftButton);
        }
        return false;
    }
    case QEvent::ShortcutOverride:
    case QEvent::KeyPress: {
        auto *key = static_cast<QKeyEvent *>(event);
        const bool copy = key->matches(QKeySequence::Copy);
        if (!copy && !key->matches(QKeySequence::SelectAll)) {
            event->ignore();
            return true;
        }
        event->accept();
        if (event->type() == QEvent::KeyPress) {
            copy ? Q_EMIT copyPressed() : Q_EMIT selectAllPressed();
        }
        return true;
    }
    default:
        return QObject::eventFilter(watched, event);
    }
}
