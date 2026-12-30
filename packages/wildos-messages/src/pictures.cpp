#include "pictures.h"

#include <QBuffer>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QImageReader>
#include <QUrl>

using namespace Qt::StringLiterals;

namespace
{
class Response : public QQuickImageResponse
{
public:
    Response(const QStringList &ids, const QSize &wanted)
        : m_wanted(wanted)
    {
        QDBusMessage call = QDBusMessage::createMethodCall(u"org.wildos.Link"_s, u"/org/wildos/Link/Messages"_s, u"org.wildos.Link.Messages"_s, u"Attachment"_s);
        call.setArguments({ids.value(0), ids.value(1), ids.value(2)});
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call, 70000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *done) {
            const QDBusPendingReply<QByteArray> reply = *done;
            if (reply.isValid()) {
                read(reply.value());
            }
            Q_EMIT finished();
        });
    }

    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? u"No picture"_s : QString(); }

private:
    void read(QByteArray data)
    {
        QBuffer buffer(&data);
        QImageReader reader(&buffer);
        reader.setAutoTransform(true);
        // Large enough to fill what was asked for, no larger.
        const QSize size = reader.size();
        if (size.isValid() && m_wanted.isValid() && !m_wanted.isEmpty()) {
            QSize box = m_wanted;
            if (reader.transformation() & QImageIOHandler::TransformationRotate90) {
                box.transpose();
            }
            const QSize fitted = size.scaled(box, Qt::KeepAspectRatioByExpanding);
            if (fitted.width() < size.width()) {
                reader.setScaledSize(fitted);
            }
        }
        m_image = reader.read();
    }

    QSize m_wanted;
    QImage m_image;
};
}

QQuickImageResponse *Pictures::requestImageResponse(const QString &id, const QSize &wanted)
{
    QStringList ids;
    for (const QString &part : id.split(u'/')) {
        ids.append(QUrl::fromPercentEncoding(part.toUtf8()));
    }
    return new Response(ids, wanted);
}
