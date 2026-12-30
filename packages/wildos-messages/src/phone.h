#pragma once

#include "items.h"

#include <QDBusInterface>
#include <QJSValue>
#include <QObject>
#include <QQmlEngine>
#include <QSet>
#include <QTimer>
#include <QVariantMap>

class Calendar;

// What the windows show and do: the linked phone's conversations, kept by
// wildos-link (org.wildos.Link.Messages), and this app's own settings.
class Phone : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // The first answer has come, so an empty list means there is nothing.
    Q_PROPERTY(bool ready READ ready NOTIFY phonesChanged)
    Q_PROPERTY(QVariantList phones READ phones NOTIFY phonesChanged)
    // The phone of the open conversation, else the one that is here.
    Q_PROPERTY(QVariantMap phone READ phone NOTIFY phonesChanged)
    Q_PROPERTY(Items *conversations READ conversations CONSTANT)
    Q_PROPERTY(int unread READ unread NOTIFY conversationsChanged)
    Q_PROPERTY(QString open READ open WRITE setOpen NOTIFY openChanged)
    Q_PROPERTY(QVariantMap conversation READ conversation NOTIFY conversationChanged)
    // Newest first, as the chat is drawn from the bottom up.
    Q_PROPERTY(Items *messages READ messages CONSTANT)
    Q_PROPERTY(bool more READ more NOTIFY conversationChanged)
    Q_PROPERTY(QVariantList contacts READ contacts NOTIFY contactsChanged)
    Q_PROPERTY(QString show READ show NOTIFY settingsChanged)
    Q_PROPERTY(bool hideCodes READ hideCodes NOTIFY settingsChanged)
    Q_PROPERTY(bool keep READ keep NOTIFY settingsChanged)
    // "slide", "window" or "last".
    Q_PROPERTY(QString opens READ opens WRITE setOpens NOTIFY opensChanged)
    // The conversation is on a screen the person is looking at.
    Q_PROPERTY(bool looking READ looking WRITE setLooking NOTIFY lookingChanged)

public:
    static Phone *create(QQmlEngine *, QJSEngine *);
    static Phone *instance();

    bool ready() const { return m_ready; }
    QVariantList phones() const { return m_phones; }
    QVariantMap phone() const;
    Items *conversations() { return &m_conversations; }
    int unread() const;
    QString open() const { return m_open; }
    void setOpen(const QString &conversation);
    QVariantMap conversation() const { return m_conversation; }
    Items *messages() { return &m_messages; }
    bool more() const { return m_conversation.value(QStringLiteral("more")).toBool(); }
    QVariantList contacts() const { return m_contacts; }
    QString show() const { return m_settings.value(QStringLiteral("show"), QStringLiteral("all")).toString(); }
    bool hideCodes() const { return m_settings.value(QStringLiteral("hide"), true).toBool(); }
    bool keep() const { return m_settings.value(QStringLiteral("keep"), true).toBool(); }
    QString opens() const { return m_opens; }
    void setOpens(const QString &opens);
    bool looking() const { return m_looking; }
    void setLooking(bool looking);

    Q_INVOKABLE void loadMore();
    // Loads back to a message, for a search result. found(row) follows.
    Q_INVOKABLE void reach(const QString &message);
    Q_INVOKABLE void send(const QString &text, const QStringList &files);
    Q_INVOKABLE void retry(const QString &message);
    Q_INVOKABLE void markRead(const QString &conversation, bool read);
    Q_INVOKABLE void setPinned(const QString &conversation, bool on);
    Q_INVOKABLE void setMuted(const QString &conversation, bool on);
    Q_INVOKABLE void setDraft(const QString &conversation, const QString &text);
    Q_INVOKABLE void removeConversation(const QString &conversation);
    Q_INVOKABLE void removeMessage(const QString &message);
    Q_INVOKABLE void copyCode(const QString &message);
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE void setSetting(const QString &name, const QString &value);
    // answer(list) is called with what was found.
    Q_INVOKABLE void search(const QString &words, const QJSValue &answer);
    Q_INVOKABLE void refreshContacts();
    // Opens the conversation with a number.
    Q_INVOKABLE void writeTo(const QString &number, const QString &name);
    // "save" to Pictures (Downloads for other files), "copy" or "open".
    Q_INVOKABLE void attachment(const QString &message, const QVariantMap &part, const QString &what);
    // A picture on the clipboard as a file to send, or nothing.
    Q_INVOKABLE QString pastedPicture() const;
    Q_INVOKABLE void addToCalendar(const QVariantMap &message);
    Q_INVOKABLE void openPhoneSettings() const;
    // The letters in a round picture: M, or MR for Maya Rossi.
    Q_INVOKABLE static QString initials(const QString &name);
    // One of eight colours, the same for a name every time.
    Q_INVOKABLE static int colourOf(const QString &name);
    Q_INVOKABLE static bool looksLikeNumber(const QString &text);

Q_SIGNALS:
    void phonesChanged();
    void conversationsChanged();
    void openChanged();
    void conversationChanged();
    void contactsChanged();
    void settingsChanged();
    void opensChanged();
    void lookingChanged();
    void found(int row);
    void arrived(const QString &message);
    // For the note at the bottom of the window. what is a word QML has the
    // sentence for.
    void said(const QString &what, const QVariant &about = {});

private Q_SLOTS:
    void loadPhones();
    void loadAll();
    void linkMissing(const QDBusError &error);
    void loadConversations();
    void onThreadChanged(const QString &conversation);
    void onReceived(const QString &conversation, const QString &message);
    void loadSettings();

private:
    // Not public, or QML makes one of its own instead of asking create().
    explicit Phone(QObject *parent);
    void loadThread();
    void tellLooking();
    QDBusPendingCall ask(const QString &method, const QVariantList &arguments = {}) const;
    void listen();

    bool m_ready = false;
    QVariantList m_phones;
    Items m_conversations;
    QString m_open;
    QVariantMap m_conversation;
    Items m_messages;
    int m_count = 50;
    int m_asked = 0;
    QString m_reach;
    QVariantList m_contacts;
    QVariantMap m_settings;
    QString m_opens;
    bool m_looking = false;
    Calendar *m_calendar;
    QSet<QString> m_inCalendar;
    QTimer m_soon;
    QTimer m_again;
    bool m_restarted = false;
    QTimer m_threadSoon;
};
