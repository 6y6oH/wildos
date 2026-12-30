#include "phone.h"

#include "calendar.h"
#include "datefinder.h"

#include <QClipboard>
#include <QDBusConnection>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDesktopServices>
#include <QDir>
#include <QGuiApplication>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QUrl>

using namespace Qt::StringLiterals;

namespace
{
const QString Service = u"org.wildos.Link"_s;
const QString Path = u"/org/wildos/Link/Messages"_s;
const QString Interface = u"org.wildos.Link.Messages"_s;

// Two messages by the same person closer than this share one time.
constexpr qint64 Together = 5 * 60 * 1000;

template<typename Then>
void when(const QDBusPendingCall &call, QObject *context, Then then)
{
    auto *watcher = new QDBusPendingCallWatcher(call, context);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, context, [then](QDBusPendingCallWatcher *done) {
        then(done);
        done->deleteLater();
    });
}

QVariantMap mapOf(const QString &json)
{
    return QJsonDocument::fromJson(json.toUtf8()).object().toVariantMap();
}

QVariantList listOf(const QString &json)
{
    return QJsonDocument::fromJson(json.toUtf8()).array().toVariantList();
}

QDate dayOf(const QVariantMap &message)
{
    return QDateTime::fromMSecsSinceEpoch(message.value(u"time"_s).toLongLong()).date();
}

// Its name, then with a number where one is there already.
QString freePath(const QString &folder, QString name)
{
    name = QFileInfo(name).fileName();
    const QFileInfo info(name);
    QString path = folder + u'/' + name;
    for (int i = 2; QFileInfo::exists(path); ++i) {
        path = folder + u'/' + info.completeBaseName() + u" ("_s + QString::number(i) + u')' + (info.suffix().isEmpty() ? QString() : u'.' + info.suffix());
    }
    return path;
}
}

Phone::Phone(QObject *parent)
    : QObject(parent)
    , m_calendar(new Calendar(this))
{
    const QSettings settings;
    m_opens = settings.value("opens"_L1, u"last"_s).toString();
    const QStringList kept = settings.value("inCalendar"_L1).toStringList();
    m_inCalendar = QSet<QString>(kept.cbegin(), kept.cend());
    m_soon.setSingleShot(true);
    m_soon.setInterval(30);
    connect(&m_soon, &QTimer::timeout, this, &Phone::loadConversations);
    m_threadSoon.setSingleShot(true);
    m_threadSoon.setInterval(15);
    connect(&m_threadSoon, &QTimer::timeout, this, &Phone::loadThread);
    connect(m_calendar, &Calendar::added, this, [this](const QString &message, const QDateTime &start, bool ok) {
        if (ok) {
            Q_EMIT said(u"calendar"_s, start);
            m_inCalendar.insert(message);
            QSettings().setValue("inCalendar"_L1, QStringList(m_inCalendar.cbegin(), m_inCalendar.cend()));
            loadThread();
        } else {
            Q_EMIT said(u"calendar-failed"_s);
        }
    });
    listen();
}

Phone *Phone::instance()
{
    static auto *phone = new Phone(qApp);
    return phone;
}

Phone *Phone::create(QQmlEngine *, QJSEngine *)
{
    QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
    return instance();
}

void Phone::listen()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(Service, Path, Interface, u"PhonesChanged"_s, this, SLOT(loadPhones()));
    bus.connect(Service, Path, Interface, u"ConversationsChanged"_s, &m_soon, SLOT(start()));
    bus.connect(Service, Path, Interface, u"ThreadChanged"_s, this, SLOT(onThreadChanged(QString)));
    bus.connect(Service, Path, Interface, u"Received"_s, this, SLOT(onReceived(QString, QString)));
    bus.connect(Service, Path, Interface, u"SettingsChanged"_s, this, SLOT(loadSettings()));
    // The link restarts with an update; everything is asked again.
    auto *watcher = new QDBusServiceWatcher(Service, bus, QDBusServiceWatcher::WatchForRegistration, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &Phone::loadAll);
    m_again.setSingleShot(true);
    m_again.setInterval(2000);
    connect(&m_again, &QTimer::timeout, this, &Phone::loadAll);
    loadAll();
}

void Phone::loadAll()
{
    loadPhones();
    loadConversations();
    loadSettings();
    loadThread();
    tellLooking();
}

QDBusPendingCall Phone::ask(const QString &method, const QVariantList &arguments) const
{
    QDBusMessage call = QDBusMessage::createMethodCall(Service, Path, Interface, method);
    call.setArguments(arguments);
    return QDBusConnection::sessionBus().asyncCall(call, 70000);
}

void Phone::loadPhones()
{
    when(ask(u"Phones"_s), this, [this](QDBusPendingCall *call) {
        const QDBusPendingReply<QString> reply = *call;
        if (!reply.isValid()) {
            // Not an answer that there is no phone.
            linkMissing(reply.error());
            return;
        }
        m_phones = listOf(reply.value());
        m_ready = true;
        Q_EMIT phonesChanged();
    });
}

void Phone::linkMissing(const QDBusError &error)
{
    // Since the update that brought Messages the link has not been started
    // again, and the one that runs does not know of it. Once is enough.
    if (!m_restarted && (error.type() == QDBusError::UnknownObject || error.type() == QDBusError::UnknownInterface || error.type() == QDBusError::UnknownMethod)) {
        m_restarted = true;
        QDBusMessage restart = QDBusMessage::createMethodCall(u"org.freedesktop.systemd1"_s, u"/org/freedesktop/systemd1"_s,
                                                              u"org.freedesktop.systemd1.Manager"_s, u"TryRestartUnit"_s);
        restart.setArguments({u"wildos-link.service"_s, u"replace"_s});
        QDBusConnection::sessionBus().asyncCall(restart);
    }
    m_again.start();
}

QVariantMap Phone::phone() const
{
    const QString wanted = m_conversation.value(u"device"_s).toString();
    QVariantMap best;
    for (const QVariant &value : m_phones) {
        const QVariantMap phone = value.toMap();
        if (phone.value(u"id"_s) == wanted) {
            return phone;
        }
        if (best.isEmpty() || (phone.value(u"connected"_s).toBool() && !best.value(u"connected"_s).toBool())) {
            best = phone;
        }
    }
    return best;
}

void Phone::loadConversations()
{
    when(ask(u"Conversations"_s), this, [this](QDBusPendingCall *call) {
        const QDBusPendingReply<QString> reply = *call;
        if (!reply.isValid()) {
            return;
        }
        QList<QVariantMap> items;
        const QVariantList all = listOf(reply.value());
        for (const QVariant &value : all) {
            items.append(value.toMap());
        }
        m_conversations.set(items);
        Q_EMIT conversationsChanged();
    });
}

int Phone::unread() const
{
    int total = 0;
    for (int i = 0; i < m_conversations.count(); ++i) {
        const QVariantMap conversation = m_conversations.at(i);
        total += conversation.value(u"muted"_s).toBool() ? 0 : conversation.value(u"unread"_s).toInt();
    }
    return total;
}

void Phone::setOpen(const QString &conversation)
{
    if (m_open == conversation) {
        return;
    }
    m_open = conversation;
    m_count = 50;
    m_reach.clear();
    // What the list knows of it, so its name is there at once.
    m_conversation = m_conversations.at(m_conversations.rowOf(conversation));
    m_messages.set({});
    Q_EMIT openChanged();
    Q_EMIT conversationChanged();
    Q_EMIT phonesChanged();
    loadThread();
    tellLooking();
}

void Phone::setLooking(bool looking)
{
    if (m_looking != looking) {
        m_looking = looking;
        Q_EMIT lookingChanged();
        tellLooking();
    }
}

void Phone::tellLooking()
{
    ask(u"SetOpen"_s, {m_looking ? m_open : QString()});
    if (m_looking && !m_open.isEmpty()) {
        markRead(m_open, true);
    }
}

void Phone::loadThread()
{
    if (m_open.isEmpty()) {
        return;
    }
    const int asked = ++m_asked;
    when(ask(u"Thread"_s, {m_open, qlonglong(0), m_count}), this, [this, asked](QDBusPendingCall *call) {
        const QDBusPendingReply<QString> reply = *call;
        if (asked != m_asked || !reply.isValid()) {
            return;
        }
        QVariantMap thread = mapOf(reply.value());
        const QVariantList messages = thread.take(u"messages"_s).toList();
        QList<QVariantMap> items;
        for (qsizetype i = 0; i < messages.size(); ++i) {
            QVariantMap message = messages.at(i).toMap();
            const QVariantMap before = i > 0 ? messages.at(i - 1).toMap() : QVariantMap();
            const QVariantMap after = i + 1 < messages.size() ? messages.at(i + 1).toMap() : QVariantMap();
            const auto apart = [](const QVariantMap &one, const QVariantMap &two) {
                return one.isEmpty() || two.isEmpty() || one.value(u"out"_s) != two.value(u"out"_s) || one.value(u"by"_s) != two.value(u"by"_s)
                    || two.value(u"time"_s).toLongLong() - one.value(u"time"_s).toLongLong() > Together || dayOf(one) != dayOf(two);
            };
            message.insert(u"newDay"_s, before.isEmpty() || dayOf(before) != dayOf(message));
            message.insert(u"first"_s, apart(before, message));
            // Each message still under way, or that failed, says so itself.
            const QString state = message.value(u"state"_s).toString();
            message.insert(u"last"_s, apart(message, after) || (!state.isEmpty() && state != after.value(u"state"_s).toString()));
            if (!message.value(u"out"_s).toBool() && !message.value(u"sensitive"_s).toBool()) {
                const QDateTime when = DateFinder::find(message.value(u"text"_s).toString(),
                                                        QDateTime::fromMSecsSinceEpoch(message.value(u"time"_s).toLongLong()), QLocale());
                message.insert(u"when"_s, when);
                message.insert(u"inCalendar"_s, m_inCalendar.contains(message.value(u"id"_s).toString()));
            }
            items.prepend(message);
        }
        m_messages.set(items);
        m_conversation = thread;
        Q_EMIT conversationChanged();
        if (!m_reach.isEmpty()) {
            const int row = m_messages.rowOf(m_reach);
            if (row >= 0 || !more() || m_count >= 1000) {
                m_reach.clear();
                if (row >= 0) {
                    Q_EMIT found(row);
                }
            } else {
                m_count = 1000;
                loadThread();
            }
        }
    });
}

void Phone::onThreadChanged(const QString &conversation)
{
    if (conversation == m_open) {
        m_threadSoon.start();
    }
}

void Phone::onReceived(const QString &conversation, const QString &message)
{
    if (conversation == m_open) {
        Q_EMIT arrived(message);
        if (m_looking) {
            markRead(conversation, true);
        }
    }
}

void Phone::loadMore()
{
    if (more() && m_messages.count() >= std::min(m_count, 1000) && m_count < 1000) {
        m_count = std::min(1000, m_count + 100);
        loadThread();
    } else if (more()) {
        // Short of what was asked for: the phone has been asked for the
        // rest, which comes as a change.
        loadThread();
    }
}

void Phone::reach(const QString &message)
{
    m_reach = message;
    loadThread();
}

void Phone::send(const QString &text, const QStringList &files)
{
    if (m_open.isEmpty()) {
        return;
    }
    QStringList paths;
    for (const QString &file : files) {
        paths.append(file.startsWith("file:"_L1) ? QUrl(file).toLocalFile() : file);
    }
    ask(u"Send"_s, {m_open, text, paths});
}

void Phone::retry(const QString &message)
{
    ask(u"Retry"_s, {m_open, message});
}

void Phone::markRead(const QString &conversation, bool read)
{
    ask(u"MarkRead"_s, {conversation, read});
}

void Phone::setPinned(const QString &conversation, bool on)
{
    ask(u"SetPinned"_s, {conversation, on});
}

void Phone::setMuted(const QString &conversation, bool on)
{
    ask(u"SetMuted"_s, {conversation, on});
}

void Phone::setDraft(const QString &conversation, const QString &text)
{
    ask(u"SetDraft"_s, {conversation, text});
}

void Phone::removeConversation(const QString &conversation)
{
    if (conversation == m_open) {
        setOpen({});
    }
    ask(u"DeleteConversation"_s, {conversation});
    Q_EMIT said(u"deleted"_s);
}

void Phone::removeMessage(const QString &message)
{
    ask(u"DeleteMessage"_s, {m_open, message});
    Q_EMIT said(u"deleted"_s);
}

void Phone::copyCode(const QString &message)
{
    ask(u"CopyCode"_s, {m_open, message});
    Q_EMIT said(u"code"_s);
}

void Phone::copyText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
    Q_EMIT said(u"copied"_s);
}

void Phone::loadSettings()
{
    when(ask(u"Settings"_s), this, [this](QDBusPendingCall *call) {
        const QDBusPendingReply<QVariantMap> reply = *call;
        if (reply.isValid()) {
            m_settings = reply.value();
            Q_EMIT settingsChanged();
        }
    });
}

void Phone::setSetting(const QString &name, const QString &value)
{
    ask(u"SetSetting"_s, {name, value});
}

void Phone::setOpens(const QString &opens)
{
    if (m_opens != opens) {
        m_opens = opens;
        QSettings().setValue("opens"_L1, opens);
        Q_EMIT opensChanged();
    }
}

void Phone::search(const QString &words, const QJSValue &answer)
{
    when(ask(u"Search"_s, {words}), this, [this, answer](QDBusPendingCall *call) {
        const QDBusPendingReply<QString> reply = *call;
        if (QJSEngine *engine = qjsEngine(this); engine && answer.isCallable()) {
            answer.call({engine->toScriptValue(listOf(reply.isValid() ? reply.value() : QString()))});
        }
    });
}

void Phone::refreshContacts()
{
    when(ask(u"Contacts"_s), this, [this](QDBusPendingCall *call) {
        const QDBusPendingReply<QString> reply = *call;
        m_contacts = listOf(reply.isValid() ? reply.value() : QString());
        std::sort(m_contacts.begin(), m_contacts.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
        });
        Q_EMIT contactsChanged();
    });
}

void Phone::writeTo(const QString &number, const QString &name)
{
    when(ask(u"StartConversation"_s, {phone().value(u"id"_s).toString(), number, name}), this, [this, number, name](QDBusPendingCall *call) {
        const QDBusPendingReply<QString> reply = *call;
        if (reply.isValid() && !reply.value().isEmpty()) {
            setOpen(reply.value());
        }
    });
}

void Phone::attachment(const QString &message, const QVariantMap &part, const QString &what)
{
    when(ask(u"Attachment"_s, {m_open, message, part.value(u"id"_s).toString()}), this, [this, part, what](QDBusPendingCall *call) {
        const QDBusPendingReply<QByteArray> reply = *call;
        if (!reply.isValid() || reply.value().isEmpty()) {
            Q_EMIT said(u"unreachable"_s);
            return;
        }
        const QByteArray data = reply.value();
        const QString mime = part.value(u"mime"_s).toString();
        const bool picture = mime.startsWith("image/"_L1);
        if (what == "copy"_L1) {
            QGuiApplication::clipboard()->setImage(QImage::fromData(data));
            Q_EMIT said(u"copied"_s);
            return;
        }
        QString name = part.value(u"name"_s).toString();
        if (name.isEmpty()) {
            name = (picture ? tr("Picture") : tr("File")) + u'.' + (mime == "image/jpeg"_L1 ? u"jpg"_s : mime.section(u'/', 1).section(u'+', 0, 0));
        }
        QString folder = QStandardPaths::writableLocation(picture ? QStandardPaths::PicturesLocation : QStandardPaths::DownloadLocation);
        QDir().mkpath(folder);
        const QString path = freePath(folder, name);
        QSaveFile file(path);
        if (!file.open(QIODevice::WriteOnly) || file.write(data) != data.size() || !file.commit()) {
            Q_EMIT said(u"not-saved"_s);
        } else if (what == "open"_L1) {
            QDesktopServices::openUrl(QUrl::fromLocalFile(path));
        } else {
            Q_EMIT said(picture ? u"saved-picture"_s : u"saved"_s);
        }
    });
}

QString Phone::pastedPicture() const
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (!data || !data->hasImage() || data->hasText()) {
        return {};
    }
    // Goes with the app.
    static QTemporaryDir folder;
    static int made = 0;
    const QString path = folder.filePath(tr("Picture") + u' ' + QString::number(++made) + u".png"_s);
    return qvariant_cast<QImage>(data->imageData()).save(path) ? QUrl::fromLocalFile(path).toString() : QString();
}

void Phone::addToCalendar(const QVariantMap &message)
{
    const QString name = message.value(u"by"_s).toString();
    m_calendar->add(message.value(u"id"_s).toString(), name.isEmpty() ? m_conversation.value(u"name"_s).toString() : name, message.value(u"text"_s).toString(),
                    message.value(u"when"_s).toDateTime());
}

void Phone::openPhoneSettings() const
{
    QProcess::startDetached(u"wildos-settings"_s, {u"--page"_s, u"phone"_s});
}

QString Phone::initials(const QString &name)
{
    QString out;
    for (const QString &word : name.split(u' ', Qt::SkipEmptyParts)) {
        if (word.at(0).isLetter() && out.size() < 2) {
            out += word.at(0).toUpper();
        }
    }
    return out;
}

int Phone::colourOf(const QString &name)
{
    uint sum = 0;
    for (const QChar c : name) {
        sum = sum * 31 + c.unicode();
    }
    return initials(name).isEmpty() ? 7 : int(sum % 7);
}

bool Phone::looksLikeNumber(const QString &text)
{
    static const QRegularExpression number(u"^\\+?[\\d\\s().-]{3,24}$"_s);
    return number.match(text.trimmed()).hasMatch();
}
