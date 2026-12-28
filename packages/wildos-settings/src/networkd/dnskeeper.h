#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QTimer>

// Brings a network back to encrypted DNS after an interruption. Wild OS's
// default encrypts wherever the network allows it (NetShared::dnsModifyArgs),
// and systemd-resolved decides that by trying: when the internet goes away
// for half a minute it takes the silence for a server without encryption,
// or moves on to the network's own server, and then stays there, in plain
// text, long after the internet is back. So while a network has fallen back,
// the encrypted servers are tried now and then, and once one answers
// systemd-resolved starts over with them. Where the network really blocks
// them, nothing changes.
class DnsKeeper : public QObject
{
    Q_OBJECT

public:
    explicit DnsKeeper(QObject *parent = nullptr);

private:
    struct Link {
        int index = 0;
        bool elsewhere = false;
        QString server;
    };
    struct Tried {
        QElapsedTimer since;
        int wait = 0;
    };

    void look();
    void probe(const Link &link);
    void restore(const Link &link);

    QTimer m_timer;
    QHash<int, Tried> m_tried;
};
