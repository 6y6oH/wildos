#include "dnskeeper.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QHostAddress>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkInterface>
#include <QProcess>
#include <QTcpSocket>

#include <sys/socket.h>

// One of systemd-resolved's servers, as SetLinkDNSEx takes it.
struct ResolvedServer {
    int family = 0;
    QByteArray address;
    ushort port = 0;
    QString name;
};
Q_DECLARE_METATYPE(ResolvedServer)

QDBusArgument &operator<<(QDBusArgument &argument, const ResolvedServer &server)
{
    argument.beginStructure();
    argument << server.family << server.address << server.port << server.name;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator>>(const QDBusArgument &argument, ResolvedServer &server)
{
    argument.beginStructure();
    argument >> server.family >> server.address >> server.port >> server.name;
    argument.endStructure();
    return argument;
}

namespace
{
const QString service = QStringLiteral("org.freedesktop.resolve1");
const QString managerPath = QStringLiteral("/org/freedesktop/resolve1");
const QString managerInterface = QStringLiteral("org.freedesktop.resolve1.Manager");
const QString linkInterface = QStringLiteral("org.freedesktop.resolve1.Link");

constexpr int every = 15000;
// A network that lets the connection through but not the encryption would
// be started over each time, so it is left alone for longer and longer.
constexpr int firstWait = 30000;
constexpr int longestWait = 30 * 60 * 1000;
constexpr int settled = 60 * 60 * 1000;

QVariantMap linkProperties(int index)
{
    QDBusMessage find = QDBusMessage::createMethodCall(service, managerPath, managerInterface, QStringLiteral("GetLink"));
    find << index;
    const QDBusReply<QDBusObjectPath> path = QDBusConnection::systemBus().call(find, QDBus::Block, 2000);
    if (!path.isValid()) {
        return {};
    }
    QDBusMessage read = QDBusMessage::createMethodCall(service, path.value().path(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    read << linkInterface;
    const QDBusReply<QVariantMap> reply = QDBusConnection::systemBus().call(read, QDBus::Block, 2000);
    return reply.isValid() ? reply.value() : QVariantMap();
}

QList<ResolvedServer> serversOf(const QVariantMap &link)
{
    return qdbus_cast<QList<ResolvedServer>>(link.value(QStringLiteral("DNSEx")));
}

QString addressOf(const ResolvedServer &server)
{
    if (server.family == AF_INET && server.address.size() == 4) {
        const auto *b = reinterpret_cast<const uchar *>(server.address.constData());
        return QHostAddress(quint32(b[0]) << 24 | quint32(b[1]) << 16 | quint32(b[2]) << 8 | b[3]).toString();
    }
    if (server.family == AF_INET6 && server.address.size() == 16) {
        return QHostAddress(reinterpret_cast<const quint8 *>(server.address.constData())).toString();
    }
    return {};
}

// The networks (by index) with an encrypted server that systemd-resolved
// has stopped using encryption with.
QSet<int> downgraded()
{
    QProcess process;
    process.start(QStringLiteral("resolvectl"), {QStringLiteral("--json=short"), QStringLiteral("show-server-state")});
    if (!process.waitForFinished(3000)) {
        process.kill();
        process.waitForFinished(1000);
        return {};
    }
    QSet<int> links;
    const QJsonArray servers = QJsonDocument::fromJson(process.readAllStandardOutput()).array();
    for (const QJsonValue &value : servers) {
        const QJsonObject server = value.toObject();
        if (server.value(QStringLiteral("Server")).toString().contains(QLatin1Char('#')) && server.contains(QStringLiteral("InterfaceIndex"))
            && !server.value(QStringLiteral("PossibleFeatureLevel")).toString().startsWith(QLatin1String("TLS"))) {
            links.insert(server.value(QStringLiteral("InterfaceIndex")).toInt());
        }
    }
    return links;
}
}

DnsKeeper::DnsKeeper(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<ResolvedServer>();
    qDBusRegisterMetaType<QList<ResolvedServer>>();
    m_timer.setInterval(every);
    connect(&m_timer, &QTimer::timeout, this, &DnsKeeper::look);
    m_timer.start();
}

void DnsKeeper::look()
{
    QList<Link> links;
    const auto interfaces = QNetworkInterface::allInterfaces();
    for (const QNetworkInterface &interface : interfaces) {
        if (!(interface.flags() & QNetworkInterface::IsRunning) || interface.flags() & QNetworkInterface::IsLoopBack) {
            continue;
        }
        const QVariantMap properties = linkProperties(interface.index());
        if (properties.value(QStringLiteral("DNSOverTLS")).toString() != QLatin1String("opportunistic")) {
            continue;
        }
        const auto servers = serversOf(properties);
        const auto encrypted = std::find_if(servers.cbegin(), servers.cend(), [](const ResolvedServer &s) {
            return !s.name.isEmpty();
        });
        if (encrypted == servers.cend()) {
            continue;
        }
        const auto current = qdbus_cast<ResolvedServer>(properties.value(QStringLiteral("CurrentDNSServerEx")));
        links.append(Link{interface.index(), !current.address.isEmpty() && current.name.isEmpty(), addressOf(*encrypted)});
    }
    if (links.isEmpty()) {
        return;
    }
    const QSet<int> plain = downgraded();
    for (const Link &link : std::as_const(links)) {
        if (link.elsewhere || plain.contains(link.index)) {
            probe(link);
        }
    }
}

void DnsKeeper::probe(const Link &link)
{
    const auto tried = m_tried.constFind(link.index);
    if (tried != m_tried.constEnd() && tried->since.elapsed() < tried->wait) {
        return;
    }
    auto socket = new QTcpSocket(this);
    connect(socket, &QTcpSocket::connected, this, [this, socket, link] {
        socket->abort();
        socket->deleteLater();
        restore(link);
    });
    connect(socket, &QTcpSocket::errorOccurred, socket, &QObject::deleteLater);
    QTimer::singleShot(5000, socket, &QObject::deleteLater);
    socket->connectToHost(link.server, 853);
}

void DnsKeeper::restore(const Link &link)
{
    Tried &tried = m_tried[link.index];
    const bool again = tried.since.isValid() && tried.since.elapsed() < settled;
    tried.wait = again ? qMin(tried.wait * 2, longestWait) : firstWait;
    tried.since.start();

    QDBusConnection bus = QDBusConnection::systemBus();
    if (link.elsewhere) {
        // systemd-resolved keeps the server it is on for as long as that
        // one is in the list, so the others leave it for a moment.
        const auto servers = serversOf(linkProperties(link.index));
        QList<ResolvedServer> encrypted;
        for (const ResolvedServer &server : servers) {
            if (!server.name.isEmpty()) {
                encrypted.append(server);
            }
        }
        if (encrypted.isEmpty()) {
            return;
        }
        for (const auto &list : {encrypted, servers}) {
            QDBusMessage set = QDBusMessage::createMethodCall(service, managerPath, managerInterface, QStringLiteral("SetLinkDNSEx"));
            set << link.index << QVariant::fromValue(list);
            const QDBusMessage reply = bus.call(set, QDBus::Block, 3000);
            if (reply.type() == QDBusMessage::ErrorMessage) {
                qWarning("Encrypted DNS: %s", qPrintable(reply.errorMessage()));
            }
        }
    }
    bus.call(QDBusMessage::createMethodCall(service, managerPath, managerInterface, QStringLiteral("ResetServerFeatures")), QDBus::Block, 3000);
    qInfo("Encrypted DNS is back on network interface %d", link.index);
}
