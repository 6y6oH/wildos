#pragma once

#include <QString>

// Who keeps a conversation: wildos-link the texts of a phone, and
// wildos-messages-accounts those of a messenger, whose ids begin with the
// service ("telegram:4711"). Both are spoken to in the same way.
struct Source {
    QString service;
    QString path;
    QString interface;
};

inline const Source TextSource{QStringLiteral("org.wildos.Link"), QStringLiteral("/org/wildos/Link/Messages"), QStringLiteral("org.wildos.Link.Messages")};
inline const Source MessengerSource{QStringLiteral("org.wildos.Messages.Accounts"), QStringLiteral("/org/wildos/Messages/Accounts"),
                                    QStringLiteral("org.wildos.Messages.Accounts")};

inline const Source &sourceOf(const QString &conversation)
{
    return conversation.contains(QLatin1Char(':')) ? MessengerSource : TextSource;
}
