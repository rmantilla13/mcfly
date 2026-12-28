#include <QtTest>

#include <QNetworkProxy>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQmlProperty>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTemporaryDir>
#include <QWheelEvent>

#include <functional>

#include "PanelFont.h"
#include "backend/SupabaseClient.h"
#include "graphics/ScaledShader.h"
#include "models/Assistant.h"
#include "models/FeedStore.h"
#include "models/HomeGlance.h"
#include "models/MessageStore.h"
#include "voice/VoiceClient.h"

// Stands in for DisplayController, with Settings → Animated tiles to turn off.
class FakeDevice : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString mood READ mood CONSTANT)
    Q_PROPERTY(bool darkMode READ darkMode NOTIFY darkModeChanged)
    Q_PROPERTY(bool idle READ idle NOTIFY idleChanged)
    Q_PROPERTY(bool screenOff READ screenOff NOTIFY screenOffChanged)
    Q_PROPERTY(bool animatedTiles READ animatedTiles WRITE setAnimatedTiles NOTIFY animatedTilesChanged)
    // What the screen savers read: the arc sky, no weather, two minutes to idle.
    Q_PROPERTY(QString backdrop READ backdrop CONSTANT)
    Q_PROPERTY(QString screensaver READ screensaver CONSTANT)
    Q_PROPERTY(bool nightMode READ no CONSTANT)
    Q_PROPERTY(QString weather READ weather CONSTANT)
    Q_PROPERTY(QString weatherKind READ weather CONSTANT)
    Q_PROPERTY(int idleTimeoutSec READ idleTimeoutSec CONSTANT)
public:
    QString mood() const { return QStringLiteral("day"); }
    QString backdrop() const { return QStringLiteral("arc"); }
    QString screensaver() const { return QStringLiteral("ambient"); }
    QString weather() const { return QStringLiteral("off"); }
    bool no() const { return false; }
    Q_INVOKABLE int weatherCount(const QString &, qreal, qreal) const { return 0; }
    int idleTimeoutSec() const { return 120; }
    bool darkMode() const { return m_darkMode; }
    void setDarkMode(bool on)
    {
        if (on == m_darkMode)
            return;
        m_darkMode = on;
        emit darkModeChanged();
    }
    bool idle() const { return m_idle; }
    bool screenOff() const { return m_screenOff; }
    bool animatedTiles() const { return m_animatedTiles; }
    // The rail's moon: counted, so a tap on it can be told from one on Settings.
    Q_INVOKABLE void sleepNow() { ++sleeps; }
    int sleeps = 0;
    void setAnimatedTiles(bool on)
    {
        if (on == m_animatedTiles)
            return;
        m_animatedTiles = on;
        emit animatedTilesChanged();
    }
    void setIdle(bool on)
    {
        if (on == m_idle)
            return;
        m_idle = on;
        emit idleChanged();
    }
    void setScreenOff(bool off)
    {
        if (off == m_screenOff)
            return;
        m_screenOff = off;
        emit screenOffChanged();
    }
signals:
    void animatedTilesChanged();
    void darkModeChanged();
    void idleChanged();
    void screenOffChanged();

private:
    bool m_animatedTiles = true;
    bool m_darkMode = false;
    bool m_idle = false;
    bool m_screenOff = false;
};

// Stands in for SystemController, for the setup screen: online over a wire,
// with no Wi-Fi controls, until a test says otherwise (setProperty).
class FakeSystem : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool wifiAvailable MEMBER m_wifiAvailable NOTIFY wifiChanged)
    Q_PROPERTY(bool wifiEnabled MEMBER m_wifiEnabled NOTIFY wifiChanged)
    Q_PROPERTY(QString wifiSsid MEMBER m_wifiSsid NOTIFY wifiChanged)
    Q_PROPERTY(QString ipAddress MEMBER m_ipAddress NOTIFY ipChanged)
    Q_PROPERTY(bool busy MEMBER m_busy NOTIFY busyChanged)
    Q_PROPERTY(QString message MEMBER m_message NOTIFY messageChanged)
    Q_PROPERTY(QVariantList networks MEMBER m_networks NOTIFY networksChanged)
public:
    QStringList calls;   // what the screen asked for
    void reset()
    {
        setProperty("wifiAvailable", false);
        setProperty("wifiEnabled", false);
        setProperty("wifiSsid", QString());
        setProperty("ipAddress", QStringLiteral("192.0.2.10"));
        setProperty("busy", false);
        setProperty("message", QString());
        setProperty("networks", QVariantList());
        calls.clear();
    }
    Q_INVOKABLE void refresh() {}
    Q_INVOKABLE void scanWifi() { calls << QStringLiteral("scan"); }
    Q_INVOKABLE void setWifiEnabled(bool on) { calls << (on ? QStringLiteral("on") : QStringLiteral("off")); }
    Q_INVOKABLE void connectWifi(const QString &ssid, const QString &password, bool saved)
    {
        calls << ssid + QLatin1Char('|') + password + (saved ? QStringLiteral("|saved") : QString());
    }
signals:
    void wifiChanged();
    void ipChanged();
    void busyChanged();
    void messageChanged();
    void networksChanged();
    void passwordNeeded(const QString &ssid);

private:
    bool m_wifiAvailable = false;
    bool m_wifiEnabled = false;
    QString m_wifiSsid;
    QString m_ipAddress = QStringLiteral("192.0.2.10");
    bool m_busy = false;
    QString m_message;
    QVariantList m_networks;
};

// The screens' motion and their new layouts against the real store, its demo
// data at a fixed time of day: the reveal that settles a screen in, Home's
// countdown ring, what waits on you and what is ahead, the question sheet,
// the nav and More between them reaching every page, a board's tiles placed
// from Store.boardLayout (and gliding to a new board), and the picked brief
// still marked after a sync.
// Pictures go to $MCFLY_TEST_SHOTS when it is set.
class TestScreens : public QObject
{
    Q_OBJECT

    SupabaseClient *m_client = nullptr;
    FeedStore *m_store = nullptr;
    VoiceClient *m_voice = nullptr;
    Assistant *m_ai = nullptr;
    HomeGlance *m_glance = nullptr;
    MessageStore *m_messages = nullptr;
    FakeDevice m_device;
    FakeSystem m_system;
    QDateTime m_fake;
    QQmlEngine *m_engine = nullptr;
    QQuickWindow *m_window = nullptr;
    QObject *m_screen = nullptr;

    QObject *theme() { return m_engine->singletonInstance<QObject *>("McFly", "Theme"); }

    // A QML object from source, with the module imported.
    QObject *make(const QByteArray &qml)
    {
        QQmlComponent component(m_engine);
        component.setData("import QtQuick\nimport McFly\n" + qml, QUrl());
        QObject *obj = component.create();
        if (!obj)
            qWarning("%s", qPrintable(component.errorString()));
        return obj;
    }
    // A screen in a window of a panel's size, the tier set as Main.qml sets it.
    bool show(const QByteArray &qml, int w, int h, const QString &tier)
    {
        theme()->setProperty("tier", tier);
        theme()->setProperty("shortSide", qMin(w, h));
        m_window = new QQuickWindow;
        m_window->resize(w, h);
        m_screen = make(qml);
        if (!m_screen)
            return false;
        auto *item = qobject_cast<QQuickItem *>(m_screen);
        item->setParentItem(m_window->contentItem());
        item->setSize(QSizeF(w, h));
        m_window->show();
        return QTest::qWaitForWindowExposed(m_window);
    }
    void shoot(const QString &name)
    {
        const QString dir = qEnvironmentVariable("MCFLY_TEST_SHOTS");
        if (!dir.isEmpty())
            m_window->grabWindow().save(dir + QLatin1Char('/') + name + QStringLiteral(".png"));
    }
    QQuickItem *find(const char *name) { return m_screen->findChild<QQuickItem *>(QLatin1String(name)); }
    // Items by name down the visual tree (a Repeater's aren't the screen's QObject children).
    static void collect(QQuickItem *item, const QString &name, QList<QQuickItem *> &out)
    {
        for (QQuickItem *child : item->childItems()) {
            if (child->objectName() == name)
                out << child;
            collect(child, name, out);
        }
    }
    // The first item by that name that shows.
    QQuickItem *seen(const char *name)
    {
        QList<QQuickItem *> found;
        collect(m_window->contentItem(), QLatin1String(name), found);
        for (QQuickItem *item : std::as_const(found))
            if (item->isVisible())
                return item;
        return nullptr;
    }
    static QRectF box(QQuickItem *item) { return item->mapRectToScene(QRectF(0, 0, item->width(), item->height())); }
    void tapAt(const QPointF &at) { QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, at.toPoint()); }

    // Every Text on show under an item, with something in it, in the order it was made.
    static QList<QQuickItem *> texts(QQuickItem *item)
    {
        QList<QQuickItem *> out;
        for (QQuickItem *child : item->childItems()) {
            if (child->isVisible() && child->inherits("QQuickText") && !child->property("text").toString().isEmpty())
                out << child;
            out += texts(child);
        }
        return out;
    }

    // The four panel sizes, for a test's _data.
    static void panels()
    {
        QTest::addColumn<int>("w");
        QTest::addColumn<int>("h");
        QTest::addColumn<QString>("tier");
        QTest::newRow("compact") << 1280 << 800 << QStringLiteral("compact");
        QTest::newRow("wide") << 1920 << 1080 << QStringLiteral("wide");
        QTest::newRow("mini") << 800 << 480 << QStringLiteral("mini");
        QTest::newRow("tall") << 720 << 1280 << QStringLiteral("tall");
    }
    // A tap in the middle of an item. False if there is no item.
    bool click(QQuickItem *item)
    {
        if (item)
            QTest::mouseClick(m_window, Qt::LeftButton, {}, item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint());
        return item;
    }

private slots:
    void initTestCase()
    {
        QVERIFY2(usePanelFont(), "the Inter font isn't installed");
        QCoreApplication::setOrganizationName("McFly-tests");
        QCoreApplication::setApplicationName("tst_screens");
        QSettings().clear();
        QNetworkProxy::setApplicationProxy(QNetworkProxy::NoProxy);

        // The demo's day at ten past three: Pulse review (3:30) is 20 minutes off.
        m_fake = QDateTime(QDate::currentDate(), QTime(15, 10));
        m_client = new SupabaseClient(QUrl(), QString(), this);
        m_store = new FeedStore(m_client, true, this);
        m_store->setClock([this]() { return m_fake; });
        m_store->start(); // demo mode
        m_voice = new VoiceClient(QUrl(QStringLiteral("ws://127.0.0.1:9")), this); // never started: no voice
        m_ai = new Assistant(m_client, m_store, m_voice, this);
        m_glance = new HomeGlance(m_store, this);
        m_messages = new MessageStore(m_client, m_store, m_voice, this); // the demo's thread
        m_messages->setDemoReplyMs(60 * 60 * 1000);

        qmlRegisterSingletonInstance("McFly.Core", 1, 0, "Store", m_store);
        qmlRegisterSingletonInstance("McFly.Core", 1, 0, "AI", m_ai);
        qmlRegisterSingletonInstance("McFly.Core", 1, 0, "Voice", m_voice);
        qmlRegisterSingletonInstance("McFly.Core", 1, 0, "Device", &m_device);
        qmlRegisterSingletonInstance("McFly.Core", 1, 0, "System", &m_system);
        qmlRegisterSingletonInstance("McFly.Core", 1, 0, "Glance", m_glance);
        qmlRegisterSingletonInstance("McFly.Core", 1, 0, "Messages", m_messages);
        qmlRegisterType<ScaledShader>("McFly.Core", 1, 0, "ScaledShader");
        // One engine for them all: an instance singleton belongs to one.
        m_engine = new QQmlEngine(this);
        m_engine->addImportPath(QStringLiteral(MCFLY_TEST_QML_DIR));
    }

    void init()
    {
        m_device.setAnimatedTiles(true);
        m_device.setIdle(false);
        m_device.setDarkMode(false);
        m_system.reset();
    }

    void cleanup()
    {
        delete m_screen;
        m_screen = nullptr;
        delete m_window;
        m_window = nullptr;
    }

    void cleanupTestCase() { QSettings().clear(); }

    // 0 → 1 over revealDuration once shown, item 0 ahead of item 7, all of it
    // in place by the end; nothing at all with Animated tiles off. (Out of a
    // window, so not the software renderer, which skips arrivals.)
    void revealStaggersAndSettles()
    {
        QScopedPointer<QObject> reveal(make("Reveal { shown: false }"));
        QVERIFY(reveal);
        QCOMPARE(reveal->property("value").toReal(), 1.0);
        QVERIFY(reveal->property("animates").toBool());
        auto at = [&](int i) {
            QVariant out;
            QMetaObject::invokeMethod(reveal.get(), "at", Q_RETURN_ARG(QVariant, out), Q_ARG(QVariant, i));
            return out.toReal();
        };

        reveal->setProperty("shown", true);
        QCOMPARE(reveal->property("value").toReal(), 0.0);
        QCOMPARE(at(0), 0.0);
        QTest::qWait(220);
        QVERIFY2(at(0) > 0.3 && at(0) < 1.0, qPrintable(QString::number(at(0))));
        QCOMPARE(at(7), 0.0);
        QVERIFY(at(1) < at(0));
        // Settled well inside the 1.5 s a still allows.
        QTRY_COMPARE_WITH_TIMEOUT(reveal->property("value").toReal(), 1.0, 900);
        for (int i : {0, 3, 7, 30})
            QCOMPARE(at(i), 1.0);

        // Turned off mid-way: in place at once.
        reveal->setProperty("shown", false);
        reveal->setProperty("shown", true);
        QTest::qWait(100);
        QVERIFY(reveal->property("value").toReal() < 1.0);
        m_device.setAnimatedTiles(false);
        QCOMPARE(reveal->property("value").toReal(), 1.0);
        reveal->setProperty("shown", false);
        reveal->setProperty("shown", true);
        QCOMPARE(reveal->property("value").toReal(), 1.0);
    }

    // A screen arrives when it is picked, not each time the assistant panel
    // closes over it: `shown` (the panel) comes and goes with no replay;
    // `isCurrent` (leaving and coming back) plays it again.
    void revealPlaysOnArrivalNotOnUncover()
    {
        // Out of a window, as above, so the reveal animates.
        m_screen = make("BriefsScreen { width: 1280; height: 800; isCurrent: false; shown: false }");
        QVERIFY(m_screen);
        QObject *reveal = nullptr;
        for (QObject *o : m_screen->findChildren<QObject *>())
            if (QByteArray(o->metaObject()->className()).startsWith("Reveal"))
                reveal = o;
        QVERIFY(reveal);
        m_screen->setProperty("isCurrent", true);
        m_screen->setProperty("shown", true);
        QVERIFY(reveal->property("value").toReal() < 1.0);
        QTRY_COMPARE_WITH_TIMEOUT(reveal->property("value").toReal(), 1.0, 900);

        m_screen->setProperty("shown", false);
        m_screen->setProperty("shown", true);
        QTest::qWait(50);
        QCOMPARE(reveal->property("value").toReal(), 1.0);

        m_screen->setProperty("isCurrent", false);
        m_screen->setProperty("isCurrent", true);
        QVERIFY(reveal->property("value").toReal() < 1.0);
    }

    // Home at 3:10: Pulse review counts down on a ring (20 of 60 minutes
    // left); on at 3:45, the ring goes and the bar shows it half run. Under it
    // what is still to come: whole rows, as many as the page has room for, and
    // a last one that counts the others.
    void homeCountsDownAndListsWhatsAhead()
    {
        QVERIFY(show("HomeScreen { }", 1160, 800, QStringLiteral("compact")));
        // Home's clock is the wall clock: hold it at the store's.
        auto *tick = m_screen->findChild<QObject *>(QStringLiteral("clockTick"));
        QVERIFY(tick);
        tick->setProperty("running", false);
        m_screen->setProperty("now", m_fake);

        QTRY_VERIFY(seen("countdown"));
        QCOMPARE(qRound(seen("countdown")->property("value").toReal() * 60), 20);
        QVERIFY(!seen("elapsed"));

        const int ahead = int(m_store->ahead().value("rest").toList().size());
        QVERIFY(ahead > 0);
        QQuickItem *rows = seen("dayRows");
        QQuickItem *more = seen("moreRows");
        QVERIFY(rows);
        int whole = 0;
        for (QQuickItem *row : rows->childItems())
            if (row->isVisible() && row != more && row->property("title").isValid())
                ++whole;
        QCOMPARE(whole + (more ? more->property("count").toInt() : 0), ahead);
        QVERIFY2(box(rows).bottom() <= box(find("moment")).bottom() + 0.5, "the day runs over what is under it");
        shoot(QStringLiteral("home-1510"));

        // On now: half of Pulse review (3:30 to 4:00) has run.
        m_screen->setProperty("now", QDateTime(m_fake.date(), QTime(15, 45)));
        QTRY_VERIFY(!seen("countdown"));
        QTRY_VERIFY(seen("elapsed"));
        shoot(QStringLiteral("home-1545"));
    }

    // What waits on you, from Home: a tap on the question asks for the sheet
    // (it answers nothing by itself); trouble opens its page, and its × puts it
    // away until undone.
    void homeAnswersWhatWaitsOnYou()
    {
        QVERIFY(show("HomeScreen { }", 1160, 800, QStringLiteral("compact")));
        const QVariantList needs = m_store->needs();
        QCOMPARE(needs.first().toMap().value("kind").toString(), QStringLiteral("ask"));
        QVERIFY(needs.size() > 1);
        QVERIFY(seen("needsList"));
        QSignalSpy sheet(m_screen, SIGNAL(openAsk()));
        QSignalSpy pages(m_screen, SIGNAL(openScreen(int,QVariant)));
        tapAt(box(seen("needsList")).topLeft() + QPointF(60, 30));
        QCOMPARE(sheet.count(), 1);
        QCOMPARE(pages.count(), 0);
        QVERIFY(m_store->pendingAnswer().isEmpty());

        const QVariantMap trouble = needs.at(1).toMap();
        QVERIFY(trouble.value("kind").toString() != QLatin1String("ask"));
        QQuickItem *away = seen("dismissNeed");
        QVERIFY(away);
        QMetaObject::invokeMethod(away, "clicked");
        QCOMPARE(m_store->pendingDismissal().value("id").toString(), trouble.value("id").toString());
        QCOMPARE(m_store->needs().size(), needs.size() - 1);
        m_store->undoDismiss();
        QCOMPARE(m_store->needs().size(), needs.size());
        QCOMPARE(pages.count(), 0);
        // A tap on the row itself opens its page, and says which row it was.
        QTest::qWait(100); // the rows it put back find their places
        tapAt(box(seen("dismissNeed")).center() - QPointF(160, 0));
        QCOMPARE(pages.count(), 1);
        QCOMPARE(pages.first().first().toInt(), trouble.value("screen").toInt());
        QCOMPARE(pages.first().last().toMap().value("id").toString(), trouble.value("id").toString());
    }

    // The assistant-first Home on every panel: however much McFly has to
    // say, its summary shows whole (set smaller to fit) and the talk button
    // stays inside its card, not cut off at the bottom. The words are the
    // ones a morning on the 10.1" panel pushed the button out of the card with.
    void assistantCardKeepsItsButton()
    {
        // The morning on the 10.1" panel, and a busier one: longer than any
        // card fits at its full size, on every panel.
        const QList<QByteArray> mornings = {
            "({ headline: 'Good afternoon. Busy is in 4 minutes, Armra J466 BFCM Base Gut Videos and Lace Health"
            " edits (Asana) are blocked, and RXRX is down 3.2%.',"
            " detail: 'The news leads with Meta GEM claims 18.9% more conversions. X watch\\'s latest: 5 Conversations"
            " Dominating X Today.',"
            " chips: ['What\\'s on after Busy?', 'What\\'s blocking Armra J466 BFCM Base Gut Videos?', 'Why is RXRX down?'] })",
            "({ headline: 'Good afternoon. Quarterly planning with the leadership team is in 4 minutes, Armra J466 BFCM"
            " Base Gut Videos, Lace Health edits (Asana) and the Northwind onboarding refresh are blocked, and RXRX is"
            " down 3.2% while PLTR is up 4.1%.',"
            " detail: 'The news leads with Meta GEM claims 18.9% more conversions across every campaign it ran this"
            " quarter. X watch\\'s latest: 5 Conversations Dominating X Today, and two more briefs since noon.',"
            " chips: ['What\\'s on after Quarterly planning with the leadership team?', 'What\\'s blocking Armra J466"
            " BFCM Base Gut Videos?', 'Why is RXRX down 3.2% today?'] })",
        };
        struct Panel { int w; int h; const char *tier; };
        // The pages' area on each panel: the window less the rail or the bar.
        const QList<Panel> panels = {{1160, 800, "compact"}, {1776, 1080, "wide"}, {800, 404, "mini"}, {720, 1196, "tall"}};
        for (qsizetype m = 0; m < mornings.size(); ++m) {
            for (const Panel &p : panels) {
                const QString where = QStringLiteral("%1, morning %2").arg(QLatin1String(p.tier)).arg(m + 1);
                QVERIFY(show("HomeAssistant { summary: " + mornings.at(m) + " }", p.w, p.h, QString::fromLatin1(p.tier)));
                QTest::qWait(50);
                QList<QQuickItem *> cards;
                collect(m_window->contentItem(), QStringLiteral("speakingCard"), cards);
                QQuickItem *card = nullptr;
                for (QQuickItem *c : std::as_const(cards))
                    if (c->isVisible())
                        card = c;
                QVERIFY2(card, qPrintable(where));
                QList<QQuickItem *> buttons, headlines;
                collect(card, QStringLiteral("talkButton"), buttons);
                collect(card, QStringLiteral("headline"), headlines);
                QCOMPARE(buttons.size(), 1);
                QCOMPARE(headlines.size(), 1);
                shoot(QStringLiteral("assistant-%1-%2").arg(QLatin1String(p.tier)).arg(m + 1));
                const QRectF button = buttons.first()->mapRectToItem(card, QRectF(QPointF(0, 0), buttons.first()->size()));
                QVERIFY2(button.top() >= 0 && button.bottom() <= card->height() - 8,
                         qPrintable(QStringLiteral("%1: the button reaches %2 of %3").arg(where).arg(button.bottom()).arg(card->height())));
                // The summary whole, set smaller where it must be; only the 7"
                // panel may run out of room for the busier morning.
                if (m == 0 || qstrcmp(p.tier, "mini") != 0)
                    QVERIFY2(!headlines.first()->property("truncated").toBool(), qPrintable(where + QStringLiteral(": the summary is cut off")));
                cleanup();
            }
        }
    }

    // Messages on each panel: the box and Send inside the page, "I'm heading
    // out" there to tap, the thread with room to read; and with names listed,
    // a message waits for who's writing, then goes as them.
    void messagesScreenFitsAndWaitsForAWriter()
    {
        struct Panel
        {
            int w, h;
            const char *tier;
            int thread;
        };
        for (const Panel &p : {Panel{1160, 800, "compact", 480}, Panel{1776, 1080, "wide", 700}, Panel{800, 404, "mini", 130},
                               Panel{720, 1196, "tall", 480}}) {
            const QString where = QString::fromLatin1(p.tier);
            QVERIFY(show("MessagesScreen { }", p.w, p.h, where));
            QQuickItem *send = find("messageSend");
            QQuickItem *input = find("messageInput");
            QQuickItem *thread = find("messageThread");
            QQuickItem *writers = find("messageWriters");
            QQuickItem *out = find("awayStart");
            QVERIFY(send && input && thread && writers && out);
            const auto box = [](QQuickItem *b) { return b->mapRectToScene(QRectF(0, 0, b->width(), b->height())); };
            QVERIFY2(box(send).bottom() <= p.h && box(send).right() <= p.w, qPrintable(where));
            QVERIFY2(writers->height() >= 64, qPrintable(where));
            QVERIFY2(out->isVisible() && out->height() >= 64 && box(out).right() <= p.w, qPrintable(where));
            for (QQuickItem *other : {writers, send, out})
                QVERIFY2(!box(thread).intersects(box(other)), qPrintable(QStringLiteral("%1: %2 is over the thread").arg(where, other->objectName())));
            QVERIFY2(!box(out).intersects(box(writers)), qPrintable(where));
            QVERIFY2(thread->height() >= p.thread, qPrintable(QStringLiteral("%1: the thread is %2 tall").arg(where).arg(thread->height())));
            shoot(QStringLiteral("messages-%1").arg(where));
            cleanup();
        }

        QVERIFY(show("MessagesScreen { }", 1180, 800, QStringLiteral("compact")));
        m_messages->setWriter(QString());
        const int before = m_messages->thread().size();
        // Send with nothing written isn't dead: it starts the message.
        QVERIFY(find("messageSend")->isEnabled() && !find("messageInput")->hasActiveFocus());
        QTest::mouseClick(m_window, Qt::LeftButton, {}, find("messageSend")->mapToScene(QPointF(32, 32)).toPoint());
        QTRY_VERIFY(find("messageInput")->hasActiveFocus());
        QCOMPARE(m_messages->thread().size(), before);
        QMetaObject::invokeMethod(m_screen, "send", Q_ARG(QVariant, QStringLiteral("I'm home!")), Q_ARG(QVariant, false));
        QCOMPARE(m_screen->property("waiting").toString(), QStringLiteral("I'm home!"));
        QCOMPARE(m_messages->thread().size(), before);
        m_messages->setWriter(QStringLiteral("Mia"));
        QCOMPARE(m_messages->thread().size(), before + 1);
        QCOMPARE(m_messages->thread().last().toMap().value("name").toString(), QStringLiteral("Mia"));
        QCOMPARE(m_screen->property("waiting").toString(), QString());
        QTRY_VERIFY(!m_messages->thread().last().toMap().value("pending").toBool());
        m_messages->setWriter(QString());
    }

    // Away mode on Messages: a banner says who is out, till when and why.
    void messagesScreenShowsAwayMode()
    {
        const QDateTime now = m_store->now(); // the store's (pinned) clock, not the wall clock
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo"}},
                                   {"away_since", now.addSecs(-600).toUTC().toString(Qt::ISODateWithMs)},
                                   {"away_until", now.addSecs(2 * 3600).toUTC().toString(Qt::ISODateWithMs)},
                                   {"away_note", "At work"}, {"away_name", "Dad"}});
        QVERIFY(show("MessagesScreen { }", 1180, 800, QStringLiteral("compact")));
        QQuickItem *banner = find("awayBanner");
        QVERIFY(banner);
        QTRY_VERIFY(banner->isVisible());
        QVERIFY(banner->height() >= 48);
        QTest::qWait(900); // the screen's reveal
        shoot(QStringLiteral("messages-away"));
        cleanup();
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo"}}});
        QVERIFY(show("MessagesScreen { }", 1180, 800, QStringLiteral("compact")));
        QVERIFY(!find("awayBanner")->isVisible());
    }

    // Away mode is the whole window: the header counts down, and at every
    // size the thread has its own room. Nothing (who's writing, the quick
    // messages, the box) sits over it.
    void messagesAwayLayoutKeepsTheThreadClear()
    {
        struct Panel
        {
            int w, h;
            const char *tier;
            int thread;
        };
        const QDateTime now = m_store->now();
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo"}},
                                   {"away_since", now.addSecs(-600).toUTC().toString(Qt::ISODateWithMs)},
                                   {"away_until", now.addSecs(2 * 3600 + 299).toUTC().toString(Qt::ISODateWithMs)},
                                   {"away_name", "Dad"}});
        QVERIFY(m_messages->away());
        // The rail's gone while away: the page is the window.
        for (const Panel &p : {Panel{1280, 800, "compact", 420}, Panel{1920, 1080, "wide", 600}, Panel{800, 480, "mini", 120},
                               Panel{720, 1280, "tall", 480}}) {
            const QString where = QString::fromLatin1(p.tier);
            QVERIFY(show("MessagesScreen { }", p.w, p.h, where));
            m_messages->setOpen(true);
            const auto box = [](QQuickItem *b) { return b->mapRectToScene(QRectF(0, 0, b->width(), b->height())); };
            QQuickItem *header = find("awayBanner");
            QQuickItem *thread = find("messageThread");
            QQuickItem *quick = find("quickMessages");
            QQuickItem *send = find("messageSend");
            QQuickItem *writers = find("messageWriters");
            QVERIFY2(header && thread && quick && send && writers, qPrintable(where));
            QTRY_VERIFY2(header->isVisible(), qPrintable(where));
            QVERIFY2(!find("awayStart")->isVisible(), qPrintable(where));
            if (where != QLatin1String("mini")) {
                QQuickItem *countdown = find("awayCountdown");
                QVERIFY2(countdown && countdown->isVisible(), qPrintable(where));
                QVERIFY2(countdown->property("text").toString().startsWith(QStringLiteral("2:04:")), qPrintable(countdown->property("text").toString()));
            }
            QVERIFY2(thread->height() >= p.thread, qPrintable(QStringLiteral("%1: the thread is %2 tall").arg(where).arg(thread->height())));
            QVERIFY2(quick->isVisible() && writers->isVisible(), qPrintable(where));
            const QRectF t = box(thread);
            for (QQuickItem *other : {header, quick, writers, send})
                QVERIFY2(!t.intersects(box(other)), qPrintable(QStringLiteral("%1: %2 is over the thread").arg(where, other->objectName())));
            QVERIFY2(box(send).bottom() <= p.h && box(send).right() <= p.w, qPrintable(where));
            QVERIFY2(box(quick).bottom() <= p.h && box(quick).right() <= p.w, qPrintable(where));
            // Landscape: who's writing and the quick messages beside the thread.
            const bool side = where == QLatin1String("compact") || where == QLatin1String("wide");
            QQuickItem *column = find("messageSide"); // named only where it's beside the thread
            QCOMPARE(column && column->isVisible(), side);
            if (side)
                QVERIFY2(box(quick).left() >= t.right() && box(writers).left() >= t.right(), qPrintable(where));
            else
                QVERIFY2(box(quick).top() >= t.bottom(), qPrintable(where));
            QTest::qWait(900); // the screen's reveal
            shoot(QStringLiteral("messages-away-%1").arg(where));
            m_messages->setOpen(false);
            cleanup();
        }
        // As the live display has it: nobody listed. The column is the quick
        // messages alone, still beside the thread.
        m_messages->applySettings({{"message_names", QVariantList{}},
                                   {"away_since", now.addSecs(-600).toUTC().toString(Qt::ISODateWithMs)},
                                   {"away_until", now.addSecs(2 * 3600 + 299).toUTC().toString(Qt::ISODateWithMs)},
                                   {"away_name", "Ricky"}});
        QVERIFY(show("MessagesScreen { }", 1280, 800, QStringLiteral("compact")));
        QQuickItem *quick = find("quickMessages");
        QQuickItem *thread = find("messageThread");
        QTRY_VERIFY(quick && quick->isVisible());
        QVERIFY(!find("messageWriters") || !find("messageWriters")->isVisible());
        const auto box = [](QQuickItem *b) { return b->mapRectToScene(QRectF(0, 0, b->width(), b->height())); };
        QVERIFY(!box(thread).intersects(box(quick)));
        QVERIFY(box(quick).left() >= box(thread).right());
        QVERIFY(thread->height() >= 420);
        QTest::qWait(900);
        shoot(QStringLiteral("messages-away-nonames"));
        cleanup();
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo"}}});
    }

    // The keyboard up: whoever is typing can still say who they are, on every
    // panel, away or not, and nothing is over anything else. Send with nobody
    // picked asks, and a tap on a name sends it.
    void messagesNamesStayWithTheKeyboardUp()
    {
        struct Panel
        {
            int w, h, keyboard; // the page, and what the keyboard covers of it
            const char *tier;
            bool away;
        };
        const QDateTime now = m_store->now();
        m_messages->setDemoReplyMs(600000); // no answer in the middle of the counting
        for (const Panel &p : {Panel{1160, 800, 310, "compact", false}, Panel{1280, 800, 310, "compact", true},
                               Panel{800, 404, 118, "mini", false}, Panel{800, 480, 194, "mini", true},
                               Panel{720, 1196, 90, "tall", false}, Panel{720, 1280, 174, "tall", true}}) {
            const QString where = QString::fromLatin1(p.tier) + (p.away ? QStringLiteral(" away") : QString());
            QVariantMap settings{{"message_names", QVariantList{"Mia", "Leo"}}};
            if (p.away)
                settings.insert({{"away_since", now.addSecs(-600).toUTC().toString(Qt::ISODateWithMs)},
                                 {"away_until", now.addSecs(2 * 3600).toUTC().toString(Qt::ISODateWithMs)},
                                 {"away_name", "Dad"}});
            m_messages->applySettings(settings);
            m_messages->setWriter(QString());
            QVERIFY(show("MessagesScreen { }", p.w, p.h, QString::fromLatin1(p.tier)));
            m_screen->setProperty("keyboardHeight", p.keyboard);
            const auto box = [](QQuickItem *b) { return b->mapRectToScene(QRectF(0, 0, b->width(), b->height())); };
            QQuickItem *thread = find("messageThread");
            QQuickItem *writers = find("messageWriters");
            QQuickItem *send = find("messageSend");
            QVERIFY(thread && writers && send);
            const int before = m_messages->thread().size();
            for (const bool asked : {false, true}) {
                if (asked) {
                    QMetaObject::invokeMethod(m_screen, "send", Q_ARG(QVariant, QStringLiteral("Hello")), Q_ARG(QVariant, false));
                    QCOMPARE(m_screen->property("waiting").toString(), QStringLiteral("Hello"));
                }
                QTest::qWait(100); // laid out
                QVERIFY2(writers->isVisible() && writers->height() >= 64, qPrintable(where));
                QVERIFY2(box(writers).top() >= 0 && box(writers).bottom() <= p.h - p.keyboard, qPrintable(where));
                QVERIFY2(box(send).bottom() <= p.h - p.keyboard, qPrintable(where));
                QVERIFY2(!box(writers).intersects(box(thread)) && !box(writers).intersects(box(send)), qPrintable(where));
                QVERIFY2(thread->height() >= 90, qPrintable(QStringLiteral("%1: the thread is %2 tall").arg(where).arg(thread->height())));
            }
            QTest::qWait(700); // the screen's reveal
            shoot(QStringLiteral("messages-keyboard-") + QString(where).replace(QLatin1Char(' '), QLatin1Char('-')));
            // The first name, at the left of the names.
            QTest::mouseClick(m_window, Qt::LeftButton, {}, writers->mapToScene(QPointF(32, writers->height() / 2)).toPoint());
            QTRY_COMPARE(m_messages->thread().size(), before + 1);
            QCOMPARE(m_messages->thread().last().toMap().value("name").toString(), QStringLiteral("Mia"));
            cleanup();
        }
        m_messages->setDemoReplyMs(4000);
        m_messages->setWriter(QString());
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo"}}});
    }

    // Names and quick messages are whole, however long: each inside its
    // button and none cut, a long name on one line of its own.
    void messagesButtonsAreNeverCut()
    {
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo", "Grandmother Josephine An", "Wolfeschlegelsteinhausen"}}});
        for (const QString &tier : {QStringLiteral("compact"), QStringLiteral("wide"), QStringLiteral("tall")}) {
            const QSize size = tier == QLatin1String("wide") ? QSize(1776, 1080) : tier == QLatin1String("tall") ? QSize(720, 1196) : QSize(1160, 800);
            QVERIFY(show("MessagesScreen { }", size.width(), size.height(), tier));
            QTest::qWait(100);
            for (const char *grid : {"messageWriters", "quickMessages"}) {
                QList<QQuickItem *> words;
                collect(find(grid), QStringLiteral("buttonWords"), words);
                QCOMPARE(words.size(), QByteArray(grid) == "messageWriters" ? 4 : 6);
                for (QQuickItem *w : std::as_const(words)) {
                    const QString text = tier + QStringLiteral(": ") + w->property("text").toString();
                    QVERIFY2(!w->property("truncated").toBool(), qPrintable(text));
                    QVERIFY2(w->property("contentWidth").toReal() <= w->width() + 1, qPrintable(text));
                    QVERIFY2(w->height() <= w->parentItem()->height() && w->parentItem()->height() >= 64, qPrintable(text));
                    if (QByteArray(grid) == "messageWriters")
                        QVERIFY2(w->property("lineCount").toInt() == 1, qPrintable(text));
                }
            }
            cleanup();
        }
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo"}}});
    }

    // Someone reading back stays where they are when a line under a message
    // changes ("Sent" to "Seen"); at the newest, the line shows whole.
    void messagesThreadKeepsItsPlace()
    {
        QVERIFY(show("MessagesScreen { }", 1160, 800, QStringLiteral("compact")));
        QQuickItem *thread = find("messageThread");
        QVERIFY(thread);
        // Lists of our own from here, as each change brings the page a new one
        // (written so the page's own binding is gone: setProperty keeps it).
        QVariantList messages;
        for (int i = 0; i < 3; ++i)
            messages += m_messages->thread();
        QVariantMap last = m_messages->thread().last().toMap();
        last.insert("status", QString());
        messages << last;
        QQmlProperty::write(thread, "model", messages);
        QTRY_COMPARE(thread->property("count").toInt(), messages.size());
        QTRY_VERIFY(thread->property("atYEnd").toBool());
        // At the newest, a line under it shows whole.
        last.insert("status", QStringLiteral("Sent"));
        messages.last() = last;
        QQmlProperty::write(thread, "model", messages);
        QTest::qWait(100);
        QVERIFY(thread->property("atYEnd").toBool());

        const QPoint from = thread->mapToScene(QPointF(thread->width() / 2, 60)).toPoint();
        QTest::mousePress(m_window, Qt::LeftButton, {}, from);
        for (int dy = 20; dy <= 240; dy += 20)
            QTest::mouseMove(m_window, from + QPoint(0, dy), 10);
        QTest::mouseRelease(m_window, Qt::LeftButton, {}, from + QPoint(0, 240), 300); // held still first: no flick
        QTRY_VERIFY(!thread->property("moving").toBool());
        QVERIFY(!thread->property("atYEnd").toBool() && !thread->property("atYBeginning").toBool());
        // The first whole message in sight, and where it is.
        const auto first = [thread]() {
            QList<QQuickItem *> bubbles;
            collect(thread, QStringLiteral("messageBubble"), bubbles);
            QPair<qreal, QQuickItem *> top(1e9, nullptr);
            for (QQuickItem *b : std::as_const(bubbles)) {
                const qreal y = b->mapToItem(thread, QPointF()).y();
                if (y >= 0 && y < top.first)
                    top = {y, b};
            }
            return top;
        };
        const QString status[] = {QStringLiteral("Seen"), QStringLiteral("Sent")};
        for (int i = 0; i < 2; ++i) {
            if (i == 1) { // stopped in the gap between two messages
                thread->setProperty("contentY", first().second->parentItem()->y() - thread->property("spacing").toReal() / 2);
                QVERIFY(QMetaObject::invokeMethod(thread, "remember")); // as a flick does when it ends
            }
            const qreal at = first().first;
            last.insert("status", status[i]);
            messages.last() = last;
            QQmlProperty::write(thread, "model", messages);
            QTest::qWait(100);
            const QString now = QStringLiteral("%1: %2, was %3; row %4, at %5 of %6").arg(status[i]).arg(first().first).arg(at)
                                    .arg(thread->property("topRow").toInt()).arg(thread->property("contentY").toReal())
                                    .arg(thread->property("contentHeight").toReal());
            QVERIFY2(!thread->property("atYEnd").toBool() && !thread->property("atYBeginning").toBool(), qPrintable(now));
            QVERIFY2(qAbs(first().first - at) < 1, qPrintable(now));
        }

        // A new message brings the newest back.
        messages << last;
        QQmlProperty::write(thread, "model", messages);
        QTRY_VERIFY(thread->property("atYEnd").toBool());
    }

    // Away mode from here: "I'm heading out", how long, then the banner;
    // "I'm home" on it turns it off.
    void messagesScreenTurnsAwayOnAndOff()
    {
        m_messages->applySettings({{"message_names", QVariantList{"Mia", "Leo"}}});
        QVERIFY(show("MessagesScreen { }", 1180, 800, QStringLiteral("compact")));
        const auto tap = [this](QQuickItem *item) {
            QTest::mouseClick(m_window, Qt::LeftButton, {}, item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint());
        };
        QQuickItem *start = find("awayStart");
        QQuickItem *chooser = find("awayChooser");
        QQuickItem *choices = find("awayChoices");
        QQuickItem *banner = find("awayBanner");
        QVERIFY(start && chooser && choices && banner);
        QTRY_VERIFY(start->isVisible());
        QVERIFY(start->height() >= 64);
        QVERIFY(!chooser->isVisible());
        QTest::qWait(900); // the screen's reveal
        tap(start);
        QTRY_VERIFY(chooser->isVisible());
        QVERIFY(!start->isVisible());
        shoot(QStringLiteral("messages-away-choose"));
        QMetaObject::invokeMethod(choices, "picked", Q_ARG(QString, QStringLiteral("120")));
        QTRY_VERIFY(banner->isVisible());
        QVERIFY(m_messages->away());
        QVERIFY2(m_messages->awayLabel().contains(QStringLiteral("back around")), qPrintable(m_messages->awayLabel()));
        QVERIFY(!chooser->isVisible());
        QVERIFY(!start->isVisible());
        QQuickItem *end = find("awayEnd");
        QVERIFY(end && end->isVisible() && end->height() >= 64);
        QTest::qWait(300); // laid out, so the press lands on it
        const QPoint at = end->mapToScene(QPointF(end->width() / 2, end->height() / 2)).toPoint();
        // A tap, or a short press, does nothing: it's held to end.
        QMetaObject::invokeMethod(end, "clicked");
        QTest::mousePress(m_window, Qt::LeftButton, {}, at);
        QTest::qWait(600);
        QTest::mouseRelease(m_window, Qt::LeftButton, {}, at);
        QTest::qWait(200);
        QVERIFY(m_messages->away());
        QCOMPARE(end->property("progress").toReal(), 0.0);
        // Held for two seconds: home.
        QTest::mousePress(m_window, Qt::LeftButton, {}, at);
        QTRY_VERIFY_WITH_TIMEOUT(!m_messages->away(), 3500);
        QTest::mouseRelease(m_window, Qt::LeftButton, {}, at);
        QTRY_VERIFY(!banner->isVisible());
        QVERIFY(!m_messages->away());
        QTRY_VERIFY(start->isVisible());
        // Cancel puts the chooser away without turning anything on.
        QMetaObject::invokeMethod(start, "clicked");
        QTRY_VERIFY(chooser->isVisible());
        QMetaObject::invokeMethod(find("awayChooserClose"), "clicked");
        QTRY_VERIFY(!chooser->isVisible());
        QVERIFY(!m_messages->away());
    }

    // A reply from the person: the card shows who and what, and Reply asks for Messages.
    void messageCardShowsAReply()
    {
        QVERIFY(show("MessageCard { width: 680; height: implicitHeight }", 1280, 800, QStringLiteral("compact")));
        QSignalSpy replied(m_screen, SIGNAL(reply()));
        const QVariantMap message{{"id", "m9"}, {"name", "Dad"}, {"body", "On my way home, see you at 6!"}, {"timeLabel", "5:42 pm"}};
        QMetaObject::invokeMethod(m_screen, "show", Q_ARG(QVariant, message));
        QTRY_COMPARE(m_screen->property("opacity").toReal(), 1.0);
        QVERIFY(m_screen->property("shown").toBool());
        shoot(QStringLiteral("message-card"));
        QList<QQuickItem *> buttons;
        collect(qobject_cast<QQuickItem *>(m_screen), QString(), buttons);
        QQuickItem *reply = nullptr;
        for (QQuickItem *b : std::as_const(buttons))
            if (b->property("text").toString() == QLatin1String("Reply"))
                reply = b;
        QVERIFY(reply);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, reply->mapToScene(QPointF(reply->width() / 2, reply->height() / 2)).toPoint());
        QCOMPARE(replied.count(), 1);
    }

    // The question sheet on each panel, as Main.qml places it: inside the
    // window, its choices whole and each a full touch target tall, however
    // long the question is (the words scroll, the buttons stay). A tap answers,
    // and the undo puts it back.
    void askCardFitsAndAnswers()
    {
        const QByteArray sheet = "Item {\n"
                                 "    property alias asks: card.asks\n"
                                 "    AskCard {\n"
                                 "        id: card\n"
                                 "        objectName: \"card\"\n"
                                 "        readonly property real room: parent.height - 72 - 16\n"
                                 "        anchors.horizontalCenter: parent.horizontalCenter\n"
                                 "        y: Math.round((room - height) / 2)\n"
                                 "        width: Math.min(parent.width - 2 * Theme.pageMargin, Theme.wide ? 960 : 820)\n"
                                 "        height: implicitHeight\n"
                                 "        maxHeight: room - 2 * (Theme.mini ? 16 : 40)\n"
                                 "    }\n"
                                 "}";
        const QVariantList asks = m_store->asks();
        QVERIFY(asks.size() >= 2);
        const QString longest = QStringLiteral("The holiday batch is over its budget with six days left, and two of the five edits are still in review. ").repeated(6);
        struct Panel { int w; int h; const char *tier; };
        for (const Panel &p : {Panel{800, 480, "mini"}, Panel{720, 1280, "tall"}, Panel{1280, 800, "compact"}, Panel{1920, 1080, "wide"}}) {
            for (const QString &question : {asks.first().toMap().value("question").toString(), longest}) {
                const QString where = QStringLiteral("%1, %2 letters").arg(QLatin1String(p.tier)).arg(question.size());
                QVERIFY(show(sheet, p.w, p.h, QString::fromLatin1(p.tier)));
                // Four long choices: the most a question may have.
                QVariantMap busiest = asks.first().toMap();
                busiest.insert("question", question);
                busiest.insert("choices", QStringList{"Ship it to TestFlight now", "Hold until Monday", "Ask Lina first", "Cancel the release"});
                m_screen->setProperty("asks", QVariantList{busiest, asks.at(1)});
                QTRY_VERIFY(seen("noticeTitle"));
                QTest::qWait(100); // the Flow lays its buttons out on the next polish
                QCOMPARE(seen("noticeTitle")->property("text").toString(), question);
                QVERIFY(!seen("noticeTitle")->property("truncated").toBool());
                QVERIFY(seen("noticeHeading")->property("text").toString().endsWith(QStringLiteral("1 more")));
                const QRectF card = box(find("card"));
                QVERIFY2(QRectF(0, 0, p.w, p.h).contains(card),
                         qPrintable(QStringLiteral("%1: the sheet is %2 to %3").arg(where).arg(card.top()).arg(card.bottom())));
                QList<QRectF> buttons;
                for (const char *name : {"askChoice0", "askChoice1", "askChoice2", "askChoice3", "askLater"}) {
                    QQuickItem *b = seen(name);
                    QVERIFY2(b, name);
                    QVERIFY2(b->height() >= 64, qPrintable(where));
                    QVERIFY2(card.contains(box(b)), qPrintable(QStringLiteral("%1: %2 is outside the sheet").arg(where, QLatin1String(name))));
                    for (const QRectF &other : std::as_const(buttons))
                        QVERIFY2(!other.intersects(box(b)), qPrintable(where));
                    buttons << box(b);
                }
                if (question != longest)
                    shoot(QStringLiteral("ask-%1").arg(QLatin1String(p.tier)));
                cleanup();
            }
        }
        // The real one: a tap on its second choice answers it.
        QVERIFY(show("AskCard { height: implicitHeight; width: 820 }", 1280, 800, QStringLiteral("compact")));
        const QVariantMap first = asks.first().toMap();
        m_screen->setProperty("asks", asks);
        QTRY_VERIFY(seen("askChoice1"));
        QTest::qWait(700); // (a card that has just come up takes no tap)
        tapAt(box(seen("askChoice1")).center());
        QTRY_COMPARE(m_store->pendingAnswer().value("id").toString(), first.value("id").toString());
        QCOMPARE(m_store->pendingAnswer().value("choice").toString(), first.value("choices").toStringList().at(1));
        // The next question comes up under the same finger: the second half of a
        // double tap answers nothing.
        m_screen->setProperty("asks", asks.mid(1));
        QTRY_VERIFY(seen("askChoice0"));
        tapAt(box(seen("askChoice0")).center());
        QTest::qWait(50);
        QCOMPARE(m_store->pendingAnswer().value("id").toString(), first.value("id").toString());
        // The same question with its choices turned round is as new to the
        // finger over them; one whose labels moved on with the clock is not.
        QTRY_VERIFY(!m_screen->property("settling").toBool());
        QVariantMap again = asks.at(1).toMap();
        again.insert("askedLabel", QStringLiteral("a minute later"));
        m_screen->setProperty("asks", QVariantList{again});
        QVERIFY(!m_screen->property("settling").toBool());
        QStringList turned = again.value("choices").toStringList();
        std::reverse(turned.begin(), turned.end());
        again.insert("choices", turned);
        m_screen->setProperty("asks", QVariantList{again});
        QVERIFY(m_screen->property("settling").toBool());
        m_store->undoAnswer();
        QCOMPARE(m_store->asks().first().toMap().value("id").toString(), first.value("id").toString());
    }

    // The card sits over the page, not in a Layer, so it takes every touch
    // on it: a tap on its words, on its padding or between its buttons, a
    // finger, a drag and a wheel all leave the page underneath alone. Just
    // off the card, the page gets them.
    void askCardKeepsTouchesOffThePage()
    {
        QVERIFY(show("Item {\n"
                     "    id: root\n"
                     "    property int taps: 0\n"
                     "    Flickable {\n"
                     "        objectName: \"page\"\n"
                     "        anchors.fill: parent\n"
                     "        contentWidth: width\n"
                     "        contentHeight: 4000\n"
                     "        MouseArea { width: 1280; height: 4000; onClicked: root.taps++ }\n"
                     "    }\n"
                     "    AskCard { objectName: \"card\"; x: 300; y: 32; width: 680; height: implicitHeight }\n"
                     "}",
                     1280, 800, QStringLiteral("compact")));
        auto *page = m_screen->findChild<QQuickItem *>(QStringLiteral("page"));
        auto *card = m_screen->findChild<QQuickItem *>(QStringLiteral("card"));
        QVERIFY(page && card);
        card->setProperty("asks", m_store->asks());
        QTRY_VERIFY(seen("noticeTitle"));
        QTRY_COMPARE(card->opacity(), 1.0);
        QTest::qWait(50); // the Flow lays its buttons out on the next polish
        QList<QQuickItem *> first, second;
        collect(card, QStringLiteral("askChoice0"), first);
        collect(card, QStringLiteral("askChoice1"), second);
        QVERIFY(!first.isEmpty() && !second.isEmpty());
        const QRectF one = first.first()->mapRectToScene(QRectF(QPointF(0, 0), first.first()->size()));
        const QRectF two = second.first()->mapRectToScene(QRectF(QPointF(0, 0), second.first()->size()));
        QVERIFY2(qFuzzyCompare(one.center().y(), two.center().y()) && two.left() > one.right() + 4, "the choices share a row with a gap");
        QQuickItem *question = seen("noticeTitle");
        const QPoint words = question->mapToScene(QPointF(question->width() / 2, question->height() / 2)).toPoint();
        const QPoint padding = card->mapToScene(QPointF(card->width() / 2, 6)).toPoint();
        const QPoint between = QPointF((one.right() + two.left()) / 2, one.center().y()).toPoint();
        const QPoint off(640, 720); // under the card, on the page
        QVERIFY(!card->contains(card->mapFromScene(QPointF(off))));
        // A few notches, stamped as a wheel's would be: Flickable reads its
        // speed from the time between them.
        auto wheel = [this](const QPoint &at) {
            static quint64 stamp = 1000;
            for (int notch = 0; notch < 3; ++notch) {
                QWheelEvent e(QPointF(at), m_window->mapToGlobal(QPointF(at)), QPoint(), QPoint(0, -120), Qt::NoButton, Qt::NoModifier,
                              Qt::NoScrollPhase, false);
                e.setTimestamp(stamp += 30);
                QCoreApplication::sendEvent(m_window, &e);
            }
        };
        auto drag = [this](const QPoint &from) {
            QTest::mousePress(m_window, Qt::LeftButton, {}, from);
            for (int dy = 20; dy <= 300; dy += 20)
                QTest::mouseMove(m_window, from - QPoint(0, dy), 8);
            QTest::mouseRelease(m_window, Qt::LeftButton, {}, from - QPoint(0, 300), 8);
        };
        auto rest = [page]() {
            QMetaObject::invokeMethod(page, "cancelFlick");
            page->setProperty("contentY", 0);
        };

        // On the card: nothing reaches the page.
        for (const QPoint &at : {words, padding, between})
            QTest::mouseClick(m_window, Qt::LeftButton, {}, at);
        static QPointingDevice *finger = QTest::createTouchDevice();
        QTest::touchEvent(m_window, finger).press(0, words, m_window);
        QTest::touchEvent(m_window, finger).release(0, words, m_window);
        drag(words);
        wheel(words);
        QTest::qWait(300);
        QCOMPARE(m_screen->property("taps").toInt(), 0);
        QCOMPARE(page->property("contentY").toReal(), 0.0);
        QVERIFY(m_store->pendingAnswer().isEmpty()); // and nothing was answered

        // Off it, the page takes each of them.
        QTest::mouseClick(m_window, Qt::LeftButton, {}, off);
        QCOMPARE(m_screen->property("taps").toInt(), 1);
        drag(off);
        QTRY_VERIFY(page->property("contentY").toReal() > 0);
        rest();
        QTest::qWait(50);
        QCOMPARE(page->property("contentY").toReal(), 0.0);
        wheel(off);
        QTRY_VERIFY(page->property("contentY").toReal() > 0);
    }

    // What is on top keeps its taps, a finger's and a mouse's: a row's
    // TapHandler only watches a press, so without a handler that claims it a
    // tap on a row of a pushed page opens the row under it too.
    void tapsStopAtWhatIsOnTop_data()
    {
        QTest::addColumn<QByteArray>("over");
        QTest::newRow("notice") << QByteArray("NoticeCard { anchors.fill: parent; shown: true; title: \"Dentist at 3\"; PillButton { text: \"Done\" } }");
        QTest::newRow("pushed page") << QByteArray("PushedPage { open: true; Text { text: \"A story\" } }");
        QTest::newRow("rows on a pushed page") << QByteArray("PushedPage { open: true; RowList { anchors.fill: parent; Repeater { model: 3; ListRow { width: parent.width; title: \"Fact\" } } } }");
        QTest::newRow("a long list on a pushed page") << QByteArray("PushedPage { open: true; RowList { anchors.fill: parent; Repeater { model: 30; ListRow { width: parent.width; title: \"Fact\" } } } }");
        QTest::newRow("ask") << QByteArray("AssistantPanel { anchors.fill: parent; open: true }");
        QTest::newRow("icon button") << QByteArray("IconButton { anchors.fill: parent; icon: \"close\" }");
        QTest::newRow("pill button") << QByteArray("PillButton { anchors.fill: parent; text: \"Undo\" }");
    }
    void tapsStopAtWhatIsOnTop()
    {
        QFETCH(QByteArray, over);
        // Rows end to end under it, as on any page.
        QVERIFY(show("import QtQuick.Controls\nItem { id: page; property int hits: 0\n"
                     "RowList { anchors.fill: parent; Repeater { model: 12; ListRow { width: page.width; height: 100; title: \"Row\"; onClicked: page.hits++ } } }\n"
                     "Loader { objectName: \"over\"; anchors.fill: parent; sourceComponent: Component { Item { " + over + " } } } }",
                     1280, 800, "compact"));
        QTest::qWait(500); // up, and laid out
        static QPointingDevice *finger = QTest::createTouchDevice();
        // Clear of the edge: a button gives 6% under a press, 38 px of one this wide.
        for (int y = 30; y < 800; y += 55) {
            for (int x : {60, 210, 330, 640, 900, 1220}) {
                const QPoint at(x, y);
                QTest::touchEvent(m_window, finger).press(0, at, m_window);
                QTest::touchEvent(m_window, finger).release(0, at, m_window);
                QVERIFY2(m_screen->property("hits").toInt() == 0, qPrintable(QStringLiteral("a finger at %1,%2 went through").arg(x).arg(y)));
                QTest::mouseClick(m_window, Qt::LeftButton, {}, at);
                QVERIFY2(m_screen->property("hits").toInt() == 0, qPrintable(QStringLiteral("a click at %1,%2 went through").arg(x).arg(y)));
            }
        }
        // With it gone the same finger opens a row.
        m_screen->findChild<QObject *>("over")->setProperty("active", false);
        QTest::touchEvent(m_window, finger).press(0, QPoint(640, 330), m_window);
        QTest::touchEvent(m_window, finger).release(0, QPoint(640, 330), m_window);
        QCOMPARE(m_screen->property("hits").toInt(), 1);
    }

    // The Ask panel asks its chips as suggestions (AI.askSuggested, so they
    // never answer an agent's question) and what is typed as a message
    // (AI.ask); both join the conversation.
    void assistantPanelAsksChipsAsSuggestions()
    {
        m_ai->reset();
        QVERIFY(show("AssistantPanel { open: true }", 1280, 800, QStringLiteral("compact")));
        QQuickItem *chips = find("panelChips");
        QQuickItem *input = find("panelInput");
        QVERIFY(chips && input);
        QMetaObject::invokeMethod(chips, "picked", Q_ARG(QString, QStringLiteral("What can you do?")));
        QCOMPARE(m_ai->messages()->count(), 2);
        QCOMPARE(m_ai->messages()->at(0).text, QStringLiteral("What can you do?"));
        QTRY_VERIFY_WITH_TIMEOUT(!m_ai->busy(), 10000);
        input->setProperty("text", QStringLiteral("What's next?"));
        QMetaObject::invokeMethod(input, "accepted");
        QCOMPARE(m_ai->messages()->count(), 4);
        QCOMPARE(m_ai->messages()->at(2).text, QStringLiteral("What's next?"));
        QCOMPARE(input->property("text").toString(), QString());
        QTRY_VERIFY_WITH_TIMEOUT(!m_ai->busy(), 10000);
        m_ai->reset();
    }

    // Nothing asked yet: every question is a whole button, clear of the field,
    // with the on-screen keyboard up too.
    void assistantPanelOffersWholeQuestions_data()
    {
        QTest::addColumn<QString>("tier");
        QTest::addColumn<QSize>("size");
        QTest::addColumn<int>("keyboard");
        QTest::newRow("compact") << "compact" << QSize(1160, 800) << 0;
        QTest::newRow("compact, typing") << "compact" << QSize(1160, 800) << 310;
        QTest::newRow("mini") << "mini" << QSize(800, 404) << 0;
        QTest::newRow("mini, typing") << "mini" << QSize(800, 404) << 118;
        QTest::newRow("tall") << "tall" << QSize(720, 1196) << 0;
        QTest::newRow("wide") << "wide" << QSize(1776, 1080) << 0;
    }
    void assistantPanelOffersWholeQuestions()
    {
        QFETCH(QString, tier);
        QFETCH(QSize, size);
        QFETCH(int, keyboard);
        m_ai->reset();
        QVERIFY(show("AssistantPanel { open: true }", size.width(), size.height(), tier));
        m_screen->setProperty("keyboardHeight", keyboard);
        // Four; two while typing, over the keyboard.
        QQuickItem *chips = find("panelChips");
        QVERIFY(chips);
        const int many = keyboard > 0 ? 2 : 4;
        QCOMPARE(chips->property("items").toList().size(), many);
        // As long as a suggestion gets (Assistant.cpp cuts them at 80).
        const QString longest = QStringLiteral("What do I need for Creative review: holiday campaign and the first week of 2027?");
        QCOMPARE(longest.size(), 80);
        chips->setProperty("items", QStringList(many, longest));
        QTest::qWait(300);
        shoot(QStringLiteral("ask-") + QTest::currentDataTag());

        QQuickItem *input = find("panelInput");
        const QRectF field = input->mapRectToScene(QRectF(0, 0, input->width(), input->height()));
        QVERIFY(field.height() >= 64);
        QVERIFY(field.bottom() <= size.height() - keyboard);
        QList<QQuickItem *> buttons;
        collect(chips, QStringLiteral("suggestion"), buttons);
        QCOMPARE(buttons.size(), many);
        for (QQuickItem *button : std::as_const(buttons)) {
            const QRectF r = button->mapRectToScene(QRectF(0, 0, button->width(), button->height()));
            QVERIFY(button->isVisible());
            QVERIFY(r.height() >= 64);
            QVERIFY2(r.bottom() < field.top(), qPrintable(QStringLiteral("%1 %2").arg(r.bottom()).arg(field.top())));
            QVERIFY(r.top() >= 0 && r.left() >= 0 && r.right() <= size.width());
            const QList<QQuickItem *> inside = button->property("contentItem").value<QQuickItem *>()->childItems();
            QVERIFY(inside.first()->height() <= r.height());
            QVERIFY(!inside.first()->property("truncated").toBool());
        }
    }

    // A conversation: what McFly did and a cut-off answer say so, the last
    // answer alone offers what to ask next, and nothing already asked.
    void assistantPanelTellsWhatHappened()
    {
        ChatModel *chat = m_ai->messages();
        auto said = [](const char *role, const char *text) {
            ChatModel::Message m;
            m.role = QLatin1String(role);
            m.text = QLatin1String(text);
            return m;
        };
        chat->reset({said("user", "summarize my day"), said("assistant", "Two things today."),
                     said("user", "Add the dentist"), said("assistant", "Done, it")});
        QVERIFY(show("AssistantPanel { open: true; context: \"home\" }", 1160, 800, QStringLiteral("compact")));
        chat->finish(3, QStringLiteral("Done, it"), {QVariantMap{{"type", "add_event"}, {"summary", "Added Dentist, Friday at 3 pm"}}}, true);
        QTest::qWait(300);
        shoot(QStringLiteral("ask-happened"));

        auto shown = [this](const char *name) {
            QList<QQuickItem *> all, out;
            collect(qobject_cast<QQuickItem *>(m_screen), QLatin1String(name), all);
            for (QQuickItem *i : std::as_const(all))
                if (i->isVisible())
                    out << i;
            return out;
        };
        QCOMPARE(shown("question").size(), 2);
        QCOMPARE(shown("answer").size(), 2);
        QCOMPARE(shown("action").size(), 1);
        QCOMPARE(shown("action").first()->property("text").toString(), QStringLiteral("Added Dentist, Friday at 3 pm"));
        QCOMPARE(shown("cutShort").size(), 1);
        QCOMPARE(shown("followUps").size(), 1);
        const QList<QQuickItem *> next = shown("suggestion");
        QCOMPARE(next.size(), 2);
        const qreal under = shown("cutShort").first()->mapToScene(QPointF(0, 0)).y();
        for (QQuickItem *button : next) {
            QVERIFY(button->property("text").toString() != QStringLiteral("Summarize my day"));
            QVERIFY(button->height() >= 64);
            QVERIFY(button->mapToScene(QPointF(0, 0)).y() > under);
        }
        QVERIFY(find("newChat")->isVisible());
        m_ai->reset();
        QTRY_VERIFY(find("panelChips")->isVisible());
        QVERIFY(!find("newChat")->isVisible());
    }

    // Send is there once there is something to send, and never greyed out.
    void assistantPanelShowsSendWithWords()
    {
        m_ai->reset();
        QVERIFY(show("AssistantPanel { open: true }", 1160, 800, QStringLiteral("compact")));
        QQuickItem *button = find("panelButton");
        QVERIFY(button);
        QVERIFY(!button->isVisible()); // no voice service here, so no mic either
        QVERIFY(!find("panelTalk")->isVisible());
        find("panelInput")->setProperty("text", QStringLiteral("What's next?"));
        QVERIFY(button->isVisible());
        QCOMPARE(button->property("icon").toString(), QStringLiteral("send"));
        QTest::qWait(100); // the row makes room for it
        QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier,
                          button->mapToScene(QPointF(button->width() / 2, button->height() / 2)).toPoint());
        QCOMPARE(m_ai->messages()->count(), 2);
        // The next one waits in the field while the answer streams.
        find("panelInput")->setProperty("text", QStringLiteral("And then?"));
        QMetaObject::invokeMethod(find("panelInput"), "accepted");
        QCOMPARE(m_ai->messages()->count(), 2);
        QCOMPARE(find("panelInput")->property("text").toString(), QStringLiteral("And then?"));
        QTRY_VERIFY_WITH_TIMEOUT(!m_ai->busy(), 10000);
        QVERIFY(button->isVisible());
        m_ai->reset();
    }

    // The 7" panel at its fullest (the time, a question waiting, up next with
    // its ring or its bar, the rows after it) still fits above the bar.
    void homeFitsTheSmallPanel()
    {
        QVERIFY(show("HomeScreen { }", 800, 404, QStringLiteral("mini")));
        auto *tick = m_screen->findChild<QObject *>(QStringLiteral("clockTick"));
        QVERIFY(tick);
        tick->setProperty("running", false);
        for (const QTime &at : {QTime(15, 10), QTime(15, 45)}) {
            m_screen->setProperty("now", QDateTime(m_fake.date(), at));
            QTest::qWait(50);
            const qreal floor = box(find("moment")).bottom() + 0.5;
            QVERIFY(floor < 404);
            for (const char *part : {"needsList", "dayRows"}) {
                QQuickItem *item = seen(part);
                QVERIFY2(item, part);
                QVERIFY2(box(item).bottom() <= floor,
                         qPrintable(QStringLiteral("%1 at %2: %3 > %4").arg(QLatin1String(part), at.toString()).arg(box(item).bottom()).arg(floor)));
            }
            shoot(QStringLiteral("home-mini-") + at.toString(QStringLiteral("hhmm")));
        }
    }

    // Every tile where Store.boardLayout puts it; another board, and they
    // glide there rather than jump.
    void boardTilesFollowTheLayoutAndGlide()
    {
        QVERIFY(show("DashboardsScreen { }", 1280, 800, QStringLiteral("compact")));
        const auto tiles = [&]() {
            QList<QQuickItem *> out;
            QList<QQuickItem *> all;
            collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("tile"), all);
            for (QQuickItem *t : all)
                if (t->isVisible())
                    out << t;
            std::sort(out.begin(), out.end(), [](QQuickItem *a, QQuickItem *b) {
                return a->property("index").toInt() < b->property("index").toInt();
            });
            return out;
        };
        const auto check = [&](int board) {
            const QVariantList cells = m_store->boardLayout(board, 4);
            const QList<QQuickItem *> shown = tiles();
            if (shown.size() != cells.size())
                return false;
            const qreal colWidth = m_screen->property("colWidth").toReal();
            const qreal gap = m_screen->property("gap").toReal();
            for (int i = 0; i < cells.size(); ++i) {
                const QVariantMap c = cells.at(i).toMap();
                if (qAbs(shown.at(i)->x() - c.value("col").toInt() * (colWidth + gap)) > 0.5
                    || qAbs(shown.at(i)->width() - (c.value("colSpan").toInt() * colWidth + (c.value("colSpan").toInt() - 1) * gap)) > 0.5)
                    return false;
            }
            return true;
        };
        QTRY_VERIFY(check(0));
        // The ops board's hero is on the left, a metric one column in from the right.
        shoot(QStringLiteral("boards-ops"));

        QTest::qWait(300); // past the first placement
        QQuickItem *second = tiles().value(1);
        QVERIFY(second);
        const QPointF from = second->position();
        m_screen->setProperty("index", 1);
        QVERIFY(m_screen->property("gliding").toBool());
        QTest::qWait(120);
        const QPointF mid = second->position();
        QVERIFY2(mid != from, "the tile should be on its way");
        QTRY_VERIFY_WITH_TIMEOUT(check(1), 1500);
        QVERIFY2(mid != second->position(), "the tile should have glided, not jumped");
        QTRY_VERIFY(!m_screen->property("gliding").toBool());
        // The chart tile was kept for the new board's chart (10 points, not
        // 12): its line is drawn from the new points.
        QList<QQuickItem *> charts;
        collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("chart"), charts);
        QCOMPARE(charts.size(), 1);
        const QString line = charts.first()->property("linePath").toString();
        QVERIFY(!line.isEmpty());
        QVERIFY2(!line.contains(QLatin1String("NaN")) && line.count(QLatin1Char('L')) == 9, qPrintable(line));
        shoot(QStringLiteral("boards-launch"));
    }

    // A status that needs a look breathes on the ambient clock (30 updates a
    // second, not every frame the panel draws): its halo swells from 0.6 of
    // full size at 0.08 opacity to full size at 0.34 over Theme.breath, from
    // the start each time it starts, and is gone, not frozen, while stopped.
    void statusDotBreathesOnTheAmbientClock()
    {
        QVERIFY(show("StatusDot { size: 16; breathing: true }", 120, 120, QStringLiteral("compact")));
        auto *halo = m_screen->findChild<QQuickItem *>(QStringLiteral("halo"));
        auto *clock = m_screen->findChild<QObject *>(QStringLiteral("breath"));
        QVERIFY(halo && clock);
        QVERIFY(halo->isVisible());
        QVERIFY(clock->property("running").toBool());
        QCOMPARE(clock->property("fps").toInt(), 30);
        QVERIFY(clock->property("interval").toInt() <= 34);
        // Opacity and size move together, along the same eased curve.
        auto f = [&]() { return (halo->opacity() - 0.08) / 0.26; };
        auto inStep = [&]() { return qAbs(f() - (halo->scale() - 0.6) / 0.4) < 1e-6; };
        QTRY_VERIFY(f() > 0.05);
        QVERIFY(f() < 1 && inStep());
        QTRY_VERIFY_WITH_TIMEOUT(f() > 0.98, 4000); // the top, Theme.breath in
        QVERIFY(inStep());

        m_device.setAnimatedTiles(false);
        QVERIFY(!halo->isVisible());
        QVERIFY(!clock->property("running").toBool());
        m_device.setAnimatedTiles(true);
        QVERIFY(halo->isVisible());
        QVERIFY2(qAbs(f()) < 1e-6, qPrintable(QString::number(f()))); // from the start again
        QTRY_VERIFY(f() > 0.05);

        m_screen->setProperty("running", false);
        QVERIFY(!halo->isVisible());
        QVERIFY(!clock->property("running").toBool());
        m_screen->setProperty("running", true);
        m_screen->setProperty("breathing", false);
        QVERIFY(!halo->isVisible());
        QVERIFY(!clock->property("running").toBool());
    }

    // Setup's drifting lights, the card's float and the digits' wave keep the
    // ambient clock (30 updates a second, not every frame the panel draws),
    // along the curves their Animations had. The lights and the float stop
    // while the screen is idle, the float while the keyboard is up, all of
    // them with Animated tiles off; started again, a light rises from below
    // the screen and the digits wave from the first.
    void setupMovesOnTheAmbientClock()
    {
        QVERIFY(show("SetupScreen { sample: true }", 1280, 800, QStringLiteral("compact")));
        QObject *lights = m_screen->findChild<QObject *>(QStringLiteral("lights"));
        QObject *floats = m_screen->findChild<QObject *>(QStringLiteral("float"));
        QObject *wave = m_screen->findChild<QObject *>(QStringLiteral("wave"));
        QQuickItem *card = find("card");
        QVERIFY(lights && floats && wave && card);
        QList<QQuickItem *> found;
        QVector<QQuickItem *> light(6), digit(6);
        collect(m_window->contentItem(), QStringLiteral("light"), found);
        collect(m_window->contentItem(), QStringLiteral("digit"), found);
        QCOMPARE(found.size(), 12);
        for (QQuickItem *item : std::as_const(found))
            (item->objectName() == QLatin1String("light") ? light : digit)[item->property("index").toInt()] = item;
        const auto running = [](QObject *clock) { return clock->property("running").toBool(); };
        const auto offset = [&]() { return QQmlProperty(card, QStringLiteral("anchors.verticalCenterOffset")).read().toReal(); };
        const auto near = [](qreal a, qreal b) { return qAbs(a - b) < 1e-6; };
        for (QObject *clock : {lights, floats, wave}) {
            QVERIFY(running(clock));
            QCOMPARE(clock->property("fps").toInt(), 30);   // Theme.motionFps
            QVERIFY(clock->property("interval").toInt() <= 34);
        }
        const qreal y = light[0]->y(), at = offset();
        QTRY_VERIFY(light[0]->y() < y && light[0]->opacity() > 0 && offset() < at && digit[0]->scale() > 1);

        // The curves, at given times.
        m_device.setAnimatedTiles(false);
        for (QObject *clock : {lights, floats, wave})
            QVERIFY(!running(clock));
        // A light from 100 below the screen to 200 above it, 26 s for the first.
        const qreal riseFrom = m_screen->property("riseFrom").toReal();
        lights->setProperty("time", riseFrom + 13);
        QVERIFY2(near(light[0]->y(), (900 - 200) / 2.0), qPrintable(QString::number(light[0]->y())));
        lights->setProperty("time", riseFrom + 26);
        QVERIFY(near(light[0]->y(), 900));
        // Its light: up to 0.22 over 4 s and down to 0.06 over 6 s, from
        // nothing the first time, after 1.8 s per light.
        const QList<std::tuple<int, qreal, qreal>> glow = {
            {0, 2, 0.11}, {0, 4, 0.22}, {0, 7, 0.14}, {0, 10, 0.06}, {0, 12, 0.14},
            {2, 1, 0}, {2, 5.6, 0.11}, {2, 14.6, 0.06}};
        for (const auto &[i, t, want] : glow) {
            lights->setProperty("time", t);
            QVERIFY2(near(light[i]->opacity(), want), qPrintable(QStringLiteral("light %1 at %2 s: %3").arg(i).arg(t).arg(light[i]->opacity())));
        }
        // The card: up from -10 to -16 over 5 s, then to -4 and back, 5 s each way.
        const QList<std::pair<qreal, qreal>> lift = {{0, -10}, {2.5, -13}, {5, -16}, {7.5, -10}, {10, -4}, {15, -16}};
        for (const auto &[t, want] : lift) {
            floats->setProperty("time", t);
            QVERIFY2(near(offset(), want), qPrintable(QStringLiteral("float at %1 s: %2").arg(t).arg(offset())));
        }
        // A digit: to 1.06 and back, 420 ms each way, 220 ms after the one
        // before, every 4.24 s.
        const qreal waveFrom = digit[0]->property("waveFrom").toReal();
        for (const qreal cycle : {0.0, 4.24}) {
            wave->setProperty("time", waveFrom + cycle + 0.22 + 0.42);
            QVERIFY2(near(digit[1]->scale(), 1.06), qPrintable(QString::number(digit[1]->scale())));
            QVERIFY(digit[0]->scale() > 1 && digit[0]->scale() < 1.06);
            QVERIFY(near(digit[0]->scale(), digit[2]->scale()));
            QCOMPARE(digit[3]->scale(), 1.0);
        }

        // Started again: each light from below the screen, the first digit first.
        m_device.setAnimatedTiles(true);
        for (QObject *clock : {lights, floats, wave})
            QVERIFY(running(clock));
        for (QQuickItem *item : std::as_const(light))
            QVERIFY(near(item->y(), 900));
        for (QQuickItem *item : std::as_const(digit))
            QCOMPARE(item->scale(), 1.0);

        // The keyboard up: no float, the card just above it.
        m_screen->setProperty("keyboardHeight", 300);
        QVERIFY(!running(floats));
        QVERIFY(running(lights) && running(wave));
        QCOMPARE(offset(), -160.0);
        m_screen->setProperty("keyboardHeight", 0);
        QVERIFY(running(floats));

        // Idle: the lights and the float stop; the code's digits go on.
        m_device.setIdle(true);
        QVERIFY(!running(lights) && !running(floats));
        QVERIFY(running(wave));
        m_device.setIdle(false);
        QVERIFY(running(lights) && running(floats));

        // Hidden: nothing.
        qobject_cast<QQuickItem *>(m_screen)->setVisible(false);
        for (QObject *clock : {lights, floats, wave})
            QVERIFY(!running(clock));
    }

    // The screen saver eases off: what moves on it (here the arc's sky)
    // updates Theme.saverFps times a second, then Theme.saverCalmFps once
    // the screen has gone untouched for Theme.saverCalmAfter, which is the
    // saver's own time plus the idle timeout before it came up. Hidden (a
    // touch, the panel asleep) it starts over.
    void saverEasesOff()
    {
        QVERIFY(show("ScreenSaver {}", 1280, 800, QStringLiteral("wide")));
        QCOMPARE(m_screen->property("calmAfter").toInt(), (10 * 60 - 120) * 1000);
        QCOMPARE(m_screen->property("fps").toInt(), 30);
        QObject *content = m_screen->findChild<QObject *>(QStringLiteral("saverContent"));
        QVERIFY(content);
        QTRY_VERIFY(content->property("item").value<QObject *>());
        QObject *ambient = content->property("item").value<QObject *>();
        QObject *sky = nullptr;
        for (QObject *o : ambient->findChildren<QObject *>())
            if (QByteArray(o->metaObject()->className()).startsWith("Backdrop"))
                sky = o;
        QVERIFY(sky);
        QObject *slide = ambient->findChild<QObject *>(QStringLiteral("slide"));
        QVERIFY(slide);
        QCOMPARE(ambient->property("fps").toInt(), 30);
        QCOMPARE(sky->property("maxFps").toInt(), 30);
        QCOMPARE(slide->property("fps").toInt(), 30);

        // The minute's slide against burn-in: from where it is, on the saver's
        // clock, eased to the new spot over 4 s, then the clock stops.
        QVERIFY(!slide->property("running").toBool());
        QMetaObject::invokeMethod(ambient, "_slideTo", Q_ARG(QVariant, 12.0), Q_ARG(QVariant, -6.0));
        QVERIFY(slide->property("running").toBool());
        QCOMPARE(ambient->property("shiftX").toReal(), 0.0);
        QTRY_VERIFY(ambient->property("shiftX").toReal() > 0.5);
        QVERIFY(ambient->property("shiftX").toReal() < 12.0);
        QTRY_VERIFY_WITH_TIMEOUT(!slide->property("running").toBool(), 6000);
        QCOMPARE(ambient->property("shiftX").toReal(), 12.0);
        QCOMPARE(ambient->property("shiftY").toReal(), -6.0);

        m_screen->setProperty("calmAfter", 50);
        QTRY_COMPARE(m_screen->property("fps").toInt(), 15);
        QCOMPARE(ambient->property("fps").toInt(), 15);
        QCOMPARE(sky->property("maxFps").toInt(), 15);
        QCOMPARE(slide->property("fps").toInt(), 15);

        qobject_cast<QQuickItem *>(m_screen)->setVisible(false);
        QCOMPARE(m_screen->property("calm").toBool(), false);
        QCOMPARE(m_screen->property("fps").toInt(), 30);
    }

    // The SaverBase layouts (Poster, Split, Day line, Bento, Dial, Ticker)
    // come up at every panel shape without a warning, each with the minute's
    // slide on the saver's clock; the Ticker's band rolls on it too.
    void saverLayoutsComeUp()
    {
        QTest::failOnWarning(QRegularExpression(QStringLiteral("Saver|NextLine")));
        const struct { int w, h; const char *tier; } sizes[] = {{1280, 800, "wide"}, {768, 388, "mini"}, {800, 1280, "tall"}};
        for (const char *name : {"Poster", "Split", "DayLine", "Bento", "Dial", "Ticker"}) {
            for (const auto &size : sizes) {
                QVERIFY2(show(QByteArray(name) + "Saver {}", size.w, size.h, QLatin1String(size.tier)), name);
                QObject *slide = m_screen->findChild<QObject *>(QStringLiteral("slide"));
                QVERIFY2(slide, name);
                m_screen->setProperty("fps", 15);
                QCOMPARE(slide->property("fps").toInt(), 15);
                if (QObject *roll = m_screen->findChild<QObject *>(QStringLiteral("roll"))) {
                    QVERIFY(roll->property("running").toBool());   // the demo has quotes
                    QCOMPARE(roll->property("fps").toInt(), 15);
                }
                shoot(QStringLiteral("saver-%1-%2").arg(QString::fromLatin1(name).toLower(), QLatin1String(size.tier)));
                cleanup();
            }
        }
    }

    // A train since ten last night is today's as well, first of what is on;
    // a trip on all through today is not, as an all-day event isn't.
    void saversShowWhatIsOnSinceLastNight()
    {
        const auto restore = qScopeGuard([this]() { useEvents({}); });
        QJsonObject train = event(QStringLiteral("Night train"), QStringLiteral("22:00"), 25.9), trip = event(QStringLiteral("Trip"), QStringLiteral("09:00"), 60);
        train.insert("dayOffset", -1); // to 11:54 pm today
        trip.insert("dayOffset", -1);
        useEvents({train, trip});
        for (const char *name : {"PosterSaver {}", "AmbientSaver {}"}) {
            QVERIFY(show(name, 1280, 800, QStringLiteral("compact")));
            const QDateTime noon(QDate::currentDate(), QTime(12, 0));
            m_screen->setProperty("now", noon);
            QStringList on;
            for (const QVariant &e : m_screen->property("todaysEvents").toList())
                on << e.toMap().value("title").toString();
            QCOMPARE(on, QStringList{QStringLiteral("Night train")});
            cleanup();
        }
    }

    // Headlines pushes into a story's picture, to 1.08 over 14 s, on the
    // saver's clock rather than every frame, and slower when it eases off.
    void headlinesPushInOnTheSaverClock()
    {
        QTemporaryDir dir;
        QImage picture(64, 40, QImage::Format_RGB32);
        picture.fill(Qt::darkCyan);
        const QString file = dir.filePath(QStringLiteral("story.png"));
        QVERIFY(picture.save(file));

        QVERIFY(show("HeadlinesSaver {}", 1280, 800, QStringLiteral("wide")));
        // The current slot's picture (a Repeater's slots hang off the item tree).
        QQuickItem *image = nullptr;
        QObject *burns = nullptr;
        std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
            if (QObject *clock = item->findChild<QObject *>(QStringLiteral("kenBurns"), Qt::FindDirectChildrenOnly);
                clock && item->parentItem() && item->parentItem()->property("current").toBool()) {
                image = item;
                burns = clock;
            }
            for (QQuickItem *child : item->childItems())
                walk(child);
        };
        walk(qobject_cast<QQuickItem *>(m_screen));
        QVERIFY(image && burns);
        QCOMPARE(burns->property("fps").toInt(), 30);
        QVERIFY(!burns->property("running").toBool());   // no picture yet
        image->setProperty("source", QUrl::fromLocalFile(file));
        QTRY_VERIFY(image->isVisible());
        QVERIFY(burns->property("running").toBool());
        QVERIFY(image->scale() >= 1.0 && image->scale() < 1.005);   // from the start (a tick may be in)
        QTRY_VERIFY(image->scale() > 1.001);
        QVERIFY(image->scale() < 1.08);
        m_screen->setProperty("fps", 15);
        QCOMPARE(burns->property("fps").toInt(), 15);
    }

    // Waiting for a code: ten dots round a ring, from the top and clockwise,
    // fill one by one over a second and empty over the next, on the ambient
    // clock (the Basic BusyIndicator before them redrew every frame). They
    // stop once a code is in, with the panel off, and hidden. The glow
    // behind is shaded at half its pixels, as the field is.
    void setupWaitsOnTheAmbientClock()
    {
        QVERIFY(show("SetupScreen {}", 1280, 800, QStringLiteral("compact"))); // the demo store has no code
        QQuickItem *busy = find("busy");
        QObject *clock = m_screen->findChild<QObject *>(QStringLiteral("busyClock"));
        QVERIFY(busy && clock);
        QCOMPARE(find("glow")->property("resolution").toReal(), 0.5);
        const auto running = [&]() { return clock->property("running").toBool(); };
        QVERIFY(busy->isVisible() && running());
        QCOMPARE(clock->property("fps").toInt(), 30);   // Theme.motionFps
        QList<QQuickItem *> found;
        collect(m_window->contentItem(), QStringLiteral("busyDot"), found);
        QCOMPARE(found.size(), 10);
        QVector<QQuickItem *> dot(10);
        for (QQuickItem *item : std::as_const(found))
            dot[item->property("index").toInt()] = item;
        QVERIFY(dot[0]->y() < dot[5]->y() && qAbs(dot[0]->x() - dot[5]->x()) < 1e-6 && dot[2]->x() > dot[0]->x());
        const auto filled = [&]() {
            QString out;
            for (QQuickItem *item : std::as_const(dot))
                out += item->property("filled").toBool() ? QLatin1Char('#') : QLatin1Char('.');
            return out;
        };
        const QList<std::pair<qreal, QString>> ring = {
            {0, QStringLiteral("..........")}, {0.05, QStringLiteral("#.........")},
            {0.45, QStringLiteral("#####.....")}, {1, QStringLiteral("##########")},
            {1.25, QStringLiteral("...#######")}, {1.5, QStringLiteral("......####")},
            {1.95, QStringLiteral("..........")}, {2.45, QStringLiteral("#####.....")}};
        for (const auto &[t, want] : ring) {
            clock->setProperty("time", t);
            QVERIFY2(filled() == want, qPrintable(QStringLiteral("at %1 s: %2").arg(t).arg(filled())));
        }

        m_screen->setProperty("sample", true);   // a code
        QVERIFY(!busy->isVisible() && !running());
        m_screen->setProperty("sample", false);
        QVERIFY(busy->isVisible() && running());
        m_device.setScreenOff(true);
        QVERIFY(!running());
        m_device.setScreenOff(false);
        QVERIFY(running());
        qobject_cast<QQuickItem *>(m_screen)->setVisible(false);
        QVERIFY(!running());
    }

    // The code, its boxes while it is waited for, and the code to scan are
    // whole inside the card on every panel, with nothing to scroll to.
    void setupFitsEveryPanel_data() { panels(); }
    void setupFitsEveryPanel()
    {
        QFETCH(int, w);
        QFETCH(int, h);
        QFETCH(QString, tier);
        m_system.setProperty("wifiAvailable", true);   // the taller top row, with its button
        m_system.setProperty("wifiEnabled", true);
        m_system.setProperty("wifiSsid", QStringLiteral("Hill Valley"));
        for (const bool code : {true, false}) {
            QVERIFY(show(code ? "SetupScreen { sample: true }" : "SetupScreen {}", w, h, tier));
            QTest::qWait(400);   // the card's height settles
            QQuickItem *card = find("card");
            QObject *page = m_screen->findChild<QObject *>(QStringLiteral("page"));
            QVERIFY(card && page);
            QVERIFY2(page->property("contentHeight").toReal() <= card->height() + 1,
                     qPrintable(QStringLiteral("%1 in %2").arg(page->property("contentHeight").toReal()).arg(card->height())));
            QList<QQuickItem *> parts;
            collect(m_window->contentItem(), QStringLiteral("digit"), parts);
            QCOMPARE(parts.size(), 6);
            // Six side by side, filling the width.
            QVERIFY2(parts[0]->width() * 6 > card->width() * 0.75, qPrintable(QString::number(parts[0]->width())));
            QCOMPARE(find("scan")->isVisible(), code);
            if (code)
                parts << find("scan");
            for (QQuickItem *part : std::as_const(parts))
                QVERIFY(QRectF(0, 0, card->width(), card->height()).contains(part->mapRectToItem(card, QRectF(0, 0, part->width(), part->height()))));
            QVERIFY(QRectF(0, 0, w, h).contains(card->mapRectToScene(QRectF(0, 0, card->width(), card->height()))));
            shoot(QStringLiteral("setup-%1-%2").arg(code ? QStringLiteral("code") : QStringLiteral("waiting"), tier));
            cleanup();
        }
    }

    // Step 1: all the networks in one list, the password form in its place for
    // one that needs it, and a join asked for during a scan kept until the scan is over.
    void setupJoinsWifi_data() { panels(); }
    void setupJoinsWifi()
    {
        QFETCH(int, w);
        QFETCH(int, h);
        QFETCH(QString, tier);
        QTest::failOnWarning(QRegularExpression(QStringLiteral("SetupScreen.*(Error|loop)")));
        const auto network = [](const char *ssid, int signal, bool secure, bool saved) {
            return QVariantMap{{"ssid", QString::fromUtf8(ssid)}, {"signal", signal}, {"secure", secure}, {"saved", saved}, {"active", false}};
        };
        m_system.setProperty("ipAddress", QString());
        m_system.setProperty("wifiAvailable", true);
        QVERIFY(show("SetupScreen { sample: true }", w, h, tier));
        const auto shot = [&](const char *state) {
            QTest::qWait(450);   // the card's height settles
            shoot(QStringLiteral("wifi-%1-%2").arg(QLatin1String(state), tier));
        };
        const auto words = [&]() { return find("stepHelp")->property("text").toString(); };
        const auto press = [&](const QString &text) {
            QQuickItem *button = nullptr;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (item->isVisible() && item->inherits("QQuickAbstractButton") && item->property("text").toString() == text)
                    button = item;
                for (QQuickItem *child : item->childItems())
                    walk(child);
            };
            walk(m_window->contentItem());
            return button && click(button);
        };
        const auto row = [&](int i) {
            QList<QQuickItem *> rows;
            collect(m_window->contentItem(), QStringLiteral("network"), rows);
            return rows.value(i);
        };

        // Off: said, with the way on. The code and what goes with it are out of view.
        QList<QQuickItem *> digits;
        collect(m_window->contentItem(), QStringLiteral("digit"), digits);
        for (QQuickItem *digit : std::as_const(digits))
            QVERIFY(!digit->isVisible());
        QVERIFY(!find("scan")->isVisible());
        QVERIFY(words().contains(QStringLiteral("Wi-Fi is off")));
        shot("off");
        QVERIFY(press(QStringLiteral("Turn Wi-Fi on")));
        QCOMPARE(m_system.calls, QStringList{QStringLiteral("on")});

        // On: it looks by itself, once, and says when there is nothing.
        m_system.setProperty("busy", true);
        m_system.setProperty("wifiEnabled", true);
        QCOMPARE(words(), QStringLiteral("Looking for networks."));
        m_system.setProperty("busy", false);
        QTRY_COMPARE(m_system.calls, (QStringList{QStringLiteral("on"), QStringLiteral("scan")}));
        QVERIFY(words().contains(QStringLiteral("No networks found")));
        shot("none");
        m_system.setProperty("networks", QVariantList{
            network("Hill Valley", 92, true, false), network("Lyon Estates", 81, true, true),
            network("Clock Tower Guest", 77, false, false), network("Doc Brown's Garage Workshop 5GHz", 64, true, false),
            network("Cafe 80s", 52, false, false), network("Courthouse Square", 47, true, false),
            network("Enchantment Dance", 31, true, false), network("Twin Pines Mall", 12, true, false)});
        shot("list");
        QVERIFY(row(7) && !row(8));
        QQuickItem *card = find("card");
        QVERIFY(QRectF(0, 0, w, h).contains(card->mapRectToScene(QRectF(0, 0, card->width(), card->height()))));

        // A saved one and an open one join at a tap.
        m_system.calls.clear();
        QVERIFY(click(row(1)));
        m_system.setProperty("busy", true);
        QCOMPARE(words(), QStringLiteral("Joining Lyon Estates."));
        shot("joining");
        QVERIFY(click(row(2)));   // while it is busy: kept
        QCOMPARE(m_system.calls, QStringList{QStringLiteral("Lyon Estates||saved")});
        m_system.setProperty("busy", false);
        QTRY_COMPARE(m_system.calls, (QStringList{QStringLiteral("Lyon Estates||saved"), QStringLiteral("Clock Tower Guest|")}));

        // One with a password: its form, and back.
        m_system.calls.clear();
        QVERIFY(click(row(0)));
        QQuickItem *password = find("wifiPassword");
        QVERIFY(password->isVisible() && password->hasActiveFocus());
        QVERIFY(!row(0)->isVisible());
        shot("password");
        QVERIFY(press(QStringLiteral("Cancel")));
        QVERIFY(row(0)->isVisible() && !password->isVisible());
        QVERIFY(click(row(0)));
        QVERIFY(press(QStringLiteral("Join")));
        QCOMPARE(words(), QStringLiteral("Type the password first."));
        QVERIFY(m_system.calls.isEmpty());
        m_screen->setProperty("keyboardHeight", qRound(h * 0.45));
        shot("keyboard");
        const QRectF field = password->mapRectToScene(QRectF(0, 0, password->width(), password->height()));
        QVERIFY2(field.top() >= 0 && field.bottom() <= h - qRound(h * 0.45), qPrintable(QString::number(field.bottom())));
        password->setProperty("text", QStringLiteral("a test value"));
        QTest::keyClick(m_window, Qt::Key_Return);
        QCOMPARE(m_system.calls, QStringList{QStringLiteral("Hill Valley|a test value")});
        m_screen->setProperty("keyboardHeight", 0);
        QVERIFY(press(QStringLiteral("Cancel")));

        // A saved password that no longer works asks for the new one.
        m_system.setProperty("message", QStringLiteral("The saved password didn't work. Enter the new one."));
        emit m_system.passwordNeeded(QStringLiteral("Lyon Estates"));
        QVERIFY(password->isVisible() && password->property("text").toString().isEmpty());
        QCOMPARE(words(), m_system.property("message").toString());
        shot("again");

        // Joined: on to the code.
        m_system.setProperty("wifiSsid", QStringLiteral("Lyon Estates"));
        m_system.setProperty("ipAddress", QStringLiteral("192.0.2.10"));
        QCOMPARE(m_screen->property("joinSsid").toString(), QString());
        QVERIFY(digits[0]->isVisible() && !password->isVisible());
        QCOMPARE(find("otherStep")->property("text").toString(), QStringLiteral("Wi-Fi: joined Lyon Estates"));
        QSignalSpy change(m_screen, SIGNAL(wifiRequested()));
        QVERIFY(press(QStringLiteral("Change")));
        QCOMPARE(change.size(), 1);
    }

    // What a saver says can be read from across the room: nothing smaller than
    // the smallest size, no spaced-out capitals, no words over other words,
    // and on the Day line, the Dial, Poster and Split no name cut.
    void saversKeepTheTypeScale_data() { panels(); }
    void saversKeepTheTypeScale()
    {
        QFETCH(int, w);
        QFETCH(int, h);
        QFETCH(QString, tier);
        const QRegularExpression capitals(QStringLiteral("^[A-Z ]{3,}$|[A-Z]{6,}"));
        QStringList tickers;
        for (const QVariant &quote : m_store->property("quotes").toList())
            tickers << quote.toMap().value(QStringLiteral("symbol")).toString();
        // Split shows one of its five cards at a time.
        const QList<std::pair<QByteArray, int>> savers = {
            {"Ambient", 0}, {"Headlines", 0}, {"Clock", 0}, {"Poster", 0}, {"Split", 0}, {"Split", 1}, {"Split", 2},
            {"Split", 3}, {"Split", 4}, {"DayLine", 0}, {"Bento", 0}, {"Dial", 0}, {"Ticker", 0}};
        for (const auto &[name, page] : savers) {
            QVERIFY2(show(name + "Saver {}", w, h, tier), name);
            // At 8:48, with the demo's whole day ahead, whatever the time is here.
            for (QObject *timer : m_screen->findChildren<QObject *>())
                if (timer->inherits("QQmlTimer"))
                    timer->setProperty("running", false);
            m_screen->setProperty("now", QDateTime(m_store->todayDate(), QTime(8, 48)));
            if (page > 0) {
                QVERIFY(m_screen->property("pages").toList().size() > page);
                m_screen->setProperty("page", page);
            }
            QTest::qWait(60);
            const int least = theme()->property("fontXs").toInt();
            const bool whole = name == "DayLine" || name == "Dial" || name == "Poster" || name == "Split";
            QStringList wrong;
            QList<std::pair<QString, QRectF>> words;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (!item->isVisible() || item->opacity() == 0)
                    return;
                const QString text = item->property("text").toString();
                if (item->inherits("QQuickText") && !text.isEmpty()) {
                    const QFont font = item->property("font").value<QFont>();
                    if (font.pixelSize() < least)
                        wrong << QStringLiteral("\"%1\" at %2").arg(text).arg(font.pixelSize());
                    if (font.letterSpacing() > 0)
                        wrong << QStringLiteral("\"%1\" spaced out").arg(text);
                    if (text.contains(capitals) && !tickers.contains(text))
                        wrong << QStringLiteral("\"%1\" in capitals").arg(text);
                    if (whole && item->property("truncated").toBool())
                        wrong << QStringLiteral("\"%1\" cut").arg(text);
                    // Where the words are drawn, a pixel in from their box: a clock's line box is taller than its digits.
                    const qreal wide = item->property("contentWidth").toReal(), room = item->width();
                    const int align = item->property("effectiveHorizontalAlignment").toInt();
                    const qreal x = align & Qt::AlignRight ? room - wide : align & Qt::AlignHCenter ? (room - wide) / 2 : 0;
                    if (font.pixelSize() < 60)
                        words << std::pair(text, item->mapRectToScene(QRectF(x, 0, wide, item->height())).adjusted(1, 1, -1, -1));
                    // Nor past the edge of the card it is on (the Ticker's band rolls through its own).
                    for (QQuickItem *box = item->parentItem(); box && name != "Ticker"; box = box->parentItem()) {
                        const QRectF drawn = item->mapRectToItem(box, QRectF(x, 0, wide, item->height()));
                        if (box->clip() && (drawn.left() < -1 || drawn.right() > box->width() + 1))
                            wrong << QStringLiteral("\"%1\" runs past its card, %2 to %3 of %4").arg(text).arg(drawn.left()).arg(drawn.right()).arg(box->width());
                    }
                }
                for (QQuickItem *child : item->childItems())
                    walk(child);
            };
            walk(qobject_cast<QQuickItem *>(m_screen));
            QVERIFY2(words.size() > 0, name);
            for (int i = 0; i < words.size(); ++i) {
                // The Ticker's band rolls out of the panel at both ends.
                if (name != "Ticker" && !QRectF(0, 0, w, h).contains(words[i].second))
                    wrong << QStringLiteral("\"%1\" off the panel").arg(words[i].first);
                for (int j = 0; j < i; ++j)
                    if (words[i].second.intersects(words[j].second))
                        wrong << QStringLiteral("\"%1\" over \"%2\"").arg(words[i].first, words[j].first);
            }
            QVERIFY2(wrong.isEmpty(), qPrintable(QStringLiteral("%1 %2: %3").arg(QLatin1String(name)).arg(page).arg(wrong.join(QStringLiteral("; ")))));
            cleanup();
        }
    }

    // A health strip's statuses line up along the top, and a long run wraps
    // into rows of `perRow`, each starting at the left. All of them well, it
    // is one line; the one that is down says what is wrong and breathes.
    void healthStripAlignsAndWraps()
    {
        auto strip = [](const char *firstState) {
            QByteArray statuses = "[";
            const char *state = firstState;
            for (const char *name : {"API", "Web", "DB", "Cache", "Queue", "Search", "Mail"}) {
                statuses += QByteArray("{ label: '") + name + "', state: '" + state + "', stateLabel: 'Word', detail: 'Fine' },";
                state = "ok";
            }
            return "HealthStrip { summary: 'All OK'; perRow: 3; statuses: " + statuses + "] }";
        };
        QVERIFY(show(strip("down"), 700, 380, QStringLiteral("mini")));
        const qreal inFull = m_screen->property("implicitHeight").toReal();
        QList<QQuickItem *> cells;
        collect(m_window->contentItem(), QStringLiteral("healthStatus"), cells);
        QCOMPARE(cells.size(), 7);
        auto at = [&](int i) { return cells.at(i)->mapToScene(QPointF(0, 0)); };
        for (int i = 0; i < cells.size(); ++i)
            QCOMPARE(at(i).y(), at(i - i % 3).y());
        QVERIFY(at(3).y() > at(0).y() + 40 && at(6).y() > at(3).y() + 40);
        QCOMPARE(at(3).x(), at(0).x());
        QCOMPARE(at(6).x(), at(0).x());
        QVERIFY(qAbs(cells.at(0)->width() - cells.at(1)->width()) < 24); // equal shares
        QList<QQuickItem *> halos;
        collect(cells.at(0), QStringLiteral("halo"), halos);
        collect(cells.at(1), QStringLiteral("halo"), halos);
        QCOMPARE(halos.size(), 2);
        QVERIFY(halos.at(0)->isVisible() && !halos.at(1)->isVisible());
        QStringList said;
        for (QQuickItem *t : texts(cells.at(0)) + texts(cells.at(1)))
            said << t->property("text").toString();
        QCOMPARE(said, QStringList({"API", "Word: Fine", "Web", "Word"}));
        shoot(QStringLiteral("health-wrapped"));

        delete m_screen;
        m_screen = nullptr;
        delete m_window;
        m_window = nullptr;
        QVERIFY(show(strip("ok"), 700, 380, QStringLiteral("mini")));
        cells.clear();
        collect(m_window->contentItem(), QStringLiteral("healthStatus"), cells);
        for (QQuickItem *cell : std::as_const(cells))
            QVERIFY(!cell->isVisible());
        QVERIFY(m_screen->property("implicitHeight").toReal() < inFull / 2);
        shoot(QStringLiteral("health-calm"));

        // One row of three, as the demo's Ops board has: still level.
        delete m_screen;
        m_screen = nullptr;
        delete m_window;
        m_window = nullptr;
        QVERIFY(show("HealthStrip { summary: '1 down'; statuses: [{ label: 'API', state: 'ok', stateLabel: 'OK' },"
                     " { label: 'Workers', state: 'warn', stateLabel: 'Warning' }, { label: 'Search', state: 'down', stateLabel: 'Down' }] }",
                     760, 120, QStringLiteral("mini")));
        cells.clear();
        collect(m_window->contentItem(), QStringLiteral("healthStatus"), cells);
        QCOMPARE(cells.size(), 3);
        QCOMPARE(at(0).y(), at(1).y());
        QCOMPARE(at(0).y(), at(2).y());
        shoot(QStringLiteral("health-row"));
    }

    // On every panel a tile is as tall as what it says: its words stay inside
    // it, none is cut, and no tile lies over another.
    void boardTilesHoldTheirWords_data()
    {
        QTest::addColumn<QSize>("size");
        QTest::addColumn<QString>("tier");
        QTest::newRow("compact") << QSize(1160, 800) << "compact";
        QTest::newRow("wide") << QSize(1776, 1080) << "wide";
        QTest::newRow("mini") << QSize(800, 404) << "mini";
        QTest::newRow("tall") << QSize(720, 1196) << "tall";
    }
    void boardTilesHoldTheirWords()
    {
        QFETCH(QSize, size);
        QFETCH(QString, tier);
        QVERIFY(show("DashboardsScreen { }", size.width(), size.height(), tier));
        for (int board : {0, 1}) {
            m_screen->setProperty("index", board);
            QTRY_VERIFY_WITH_TIMEOUT(!m_screen->property("gliding").toBool(), 3000);
            QTest::qWait(50);
            QList<QQuickItem *> tiles;
            collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("tile"), tiles);
            tiles.removeIf([](QQuickItem *t) { return !t->isVisible(); });
            QCOMPARE(tiles.size(), m_store->boardLayout(board, theme()->property("widgetColumns").toInt()).size());
            for (QQuickItem *tile : std::as_const(tiles)) {
                const QRectF box(tile->position(), tile->size());
                for (QQuickItem *other : std::as_const(tiles))
                    QVERIFY(other == tile || !box.intersects(QRectF(other->position(), other->size())));
                const QList<QQuickItem *> words = texts(tile);
                QVERIFY(!words.isEmpty());
                for (QQuickItem *t : words) {
                    const QByteArray text = t->property("text").toString().toUtf8();
                    const QRectF in = t->mapRectToItem(tile, t->boundingRect());
                    QVERIFY2(in.top() >= 0 && in.left() >= 0 && in.right() <= tile->width() + 0.5 && in.bottom() <= tile->height() + 0.5, text.constData());
                    QVERIFY2(!t->property("truncated").toBool(), text.constData());
                }
            }
        }
    }

    // A list or a note longer than its tile says so, and a tap has all of it
    // on a page of its own: through a sync, until Back or another page.
    void boardTileOpensInFull()
    {
        const QStringList items{"One", "Two", "Three", "Four", "Five", "Six", "Seven"};
        const QString body = QStringLiteral("Everything else waits behind the holiday batch. ").repeated(12).trimmed();
        QTemporaryDir dir;
        auto load = [&](int version) {
            QJsonArray widgets{
                QJsonObject{{"type", "list"}, {"title", version == 1 ? "Waiting" : "Waiting (7)"}, {"items", QJsonArray::fromStringList(items)}},
                QJsonObject{{"type", "text"}, {"title", "The week"}, {"body", body}},
                QJsonObject{{"type", "list"}, {"title", "Short"}, {"items", QJsonArray{"One", "Two"}}},
                QJsonObject{{"type", "metric"}, {"label", "Version"}, {"value", version}}};
            if (version == 3)
                widgets.removeFirst();
            QFile file(dir.filePath(QStringLiteral("feed.json")));
            QVERIFY(file.open(QIODevice::WriteOnly));
            file.write(QJsonDocument(QJsonObject{{"dashboards", QJsonArray{QJsonObject{{"key", "one"}, {"title", "One"}, {"widgets", widgets}}}}}).toJson());
            file.close();
            qputenv("MCFLY_DEMO_FEED", file.fileName().toLocal8Bit());
            m_store->start();
        };
        const auto restore = qScopeGuard([this]() { // the demo again, for the rest
            qunsetenv("MCFLY_DEMO_FEED");
            m_store->start();
        });
        load(1);
        QVERIFY(show("DashboardsScreen { }", 1160, 800, QStringLiteral("compact")));
        QTest::qWait(100);
        QQuickItem *page = find("fullPage");
        QVERIFY(page && !page->isVisible());
        auto tap = [this](QQuickItem *item) {
            QTest::mouseClick(m_window, Qt::LeftButton, {}, item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint());
        };
        auto tile = [this](int index) {
            QList<QQuickItem *> all;
            collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("tile"), all);
            for (QQuickItem *t : std::as_const(all))
                if (t->property("index").toInt() == index)
                    return t;
            return static_cast<QQuickItem *>(nullptr);
        };
        auto says = [](QQuickItem *item, const QString &text) {
            const QList<QQuickItem *> words = texts(item);
            return std::any_of(words.begin(), words.end(), [&](QQuickItem *t) { return t->property("text").toString() == text; });
        };
        QVERIFY(says(tile(0), QStringLiteral("3 more")));
        QVERIFY(says(tile(1), QStringLiteral("Read all")));

        // One with nothing more to say stays where it is.
        QVERIFY(says(tile(2), QStringLiteral("Two")));
        tap(tile(2));
        QVERIFY(!m_screen->property("pushed").toBool());

        tap(tile(0));
        QTRY_COMPARE(page->opacity(), 1.0);
        load(2); // a sync makes the tiles and the rows again, a count in the title moved on
        QTest::qWait(50);
        QVERIFY(m_screen->property("pushed").toBool());
        QList<QQuickItem *> rows;
        collect(page, QStringLiteral("fullRow"), rows);
        QStringList titles;
        for (QQuickItem *row : std::as_const(rows))
            titles << row->property("title").toString();
        QCOMPARE(titles, items);
        shoot(QStringLiteral("boards-list"));
        QList<QQuickItem *> back;
        collect(page, QStringLiteral("headerBack"), back);
        QCOMPARE(back.size(), 1);
        tap(back.first());
        QTRY_VERIFY(!page->isVisible());

        tap(tile(1));
        QTRY_COMPARE(page->opacity(), 1.0);
        QQuickItem *full = find("fullText");
        QCOMPARE(full->property("text").toString(), body);
        QVERIFY(!full->property("truncated").toBool());
        // Left open, it isn't there on the way back.
        m_screen->setProperty("isCurrent", false);
        QTRY_VERIFY(!page->isVisible());
        m_screen->setProperty("isCurrent", true);
        QVERIFY(!m_screen->property("pushed").toBool());

        // The tile before it gone, another is in its place: back to the board.
        tap(tile(1));
        QTRY_COMPARE(page->opacity(), 1.0);
        load(3);
        QTRY_VERIFY(!page->isVisible());
    }

    // While an answer is on its way with the panel shut, a ring turns around
    // Ask; it fades away after, and holds still with Animated tiles off.
    void navRailThinkingRingTurns()
    {
        QVERIFY(show("NavRail { }", 120, 800, QStringLiteral("compact")));
        QList<QQuickItem *> rings;
        collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("thinkingRing"), rings);
        QCOMPARE(rings.size(), 1);
        QQuickItem *ring = rings.first();
        QVERIFY(!ring->isVisible());

        // An Animator turns it (on the render thread: `rotation` itself only
        // catches up when it stops), so ask the animator.
        auto *spin = ring->findChild<QObject *>(QStringLiteral("spin"));
        QVERIFY(spin);
        QVERIFY(!spin->property("running").toBool());

        m_screen->setProperty("thinking", true);
        QTRY_COMPARE(ring->opacity(), 1.0);
        QVERIFY(spin->property("running").toBool());
        QVERIFY2(QLineF(box(ring).center(), box(seen("railAsk")).center()).length() < 30, "the ring is round Ask's glyph");
        shoot(QStringLiteral("navrail-thinking"));

        m_device.setAnimatedTiles(false);
        QVERIFY(!spin->property("running").toBool());
        QVERIFY(ring->isVisible()); // still says it's thinking, holding still
        m_device.setAnimatedTiles(true);
        QVERIFY(spin->property("running").toBool());

        m_screen->setProperty("thinking", false);
        QTRY_VERIFY(!ring->isVisible());
        QVERIFY(!spin->property("running").toBool());
    }

    // Five places on every panel, as a rail or a bar. Each takes taps across
    // the whole of its slot, a full touch target at least, right up to its
    // neighbour's, and says which page it wants (Ask asks). Counts show on the
    // places you aren't at.
    void navTakesTapsAcrossItsSlots()
    {
        struct Nav { int w; int h; const char *tier; bool bar; };
        for (const Nav &n : {Nav{120, 800, "compact", false}, Nav{144, 1080, "wide", false}, Nav{800, 76, "mini", true}, Nav{720, 84, "tall", true}}) {
            const QString where = QString::fromLatin1(n.tier);
            QVERIFY(show("NavRail { }", n.w, n.h, where));
            m_screen->setProperty("horizontal", n.bar);
            QCOMPARE(theme()->property(n.bar ? "navHeight" : "navWidth").toInt(), n.bar ? n.h : n.w); // the size Main.qml gives it
            m_screen->setProperty("badges", QVariantMap{{"0", 2}, {"8", 12}});
            QTest::qWait(50);
            QList<QQuickItem *> places;
            collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("navItem"), places);
            QCOMPARE(places.size(), 4);
            places.insert(3, seen("railAsk"));
            const QList<int> screens = {0, 6, 8, -1, 9};
            QSignalSpy asks(m_screen, SIGNAL(askRequested()));
            QSignalSpy picked(m_screen, SIGNAL(selected(int)));
            for (int i = 0; i < 5; ++i) {
                const QRectF slot = box(places.at(i));
                QVERIFY2(slot.width() >= 64 && slot.height() >= 64, qPrintable(where));
                QVERIFY2(QRectF(0, 0, n.w, n.h).adjusted(-0.5, -0.5, 0.5, 0.5).contains(slot), qPrintable(where));
                if (i > 0)
                    QCOMPARE(n.bar ? slot.left() : slot.top(), n.bar ? box(places.at(i - 1)).right() : box(places.at(i - 1)).bottom());
                for (const QPointF &at : {slot.center(), slot.topLeft() + QPointF(3, 3), slot.bottomRight() - QPointF(3, 3)}) {
                    asks.clear();
                    picked.clear();
                    tapAt(at);
                    QCOMPARE(asks.count(), i == 3 ? 1 : 0);
                    QCOMPARE(picked.count(), i == 3 ? 0 : 1);
                    if (i != 3)
                        QCOMPARE(picked.first().first().toInt(), screens.at(i));
                }
            }
            // At Home its own count goes, and Messages' says 9+; from Messages, the other way round.
            const auto badge = [&](int place) {
                QList<QQuickItem *> found;
                collect(places.at(place), QStringLiteral("badge"), found);
                return found.first();
            };
            QVERIFY(!badge(0)->isVisible() && badge(2)->isVisible() && !badge(1)->isVisible() && !badge(4)->isVisible());
            QVERIFY2(QRectF(0, 0, n.w, n.h).contains(box(badge(2))), qPrintable(where));
            m_screen->setProperty("currentIndex", 8);
            QVERIFY(badge(0)->isVisible() && !badge(2)->isVisible());
            shoot(QStringLiteral("nav-%1").arg(where));
            cleanup();
        }
    }

    // The nav's words and counts are no smaller than the smallest size, and a
    // count reads on its disc, by day and in the dark, where the red is light.
    void navCountsCanBeRead()
    {
        const auto light = [](const QColor &color) {
            const auto channel = [](double v) { return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4); };
            return 0.2126 * channel(color.redF()) + 0.7152 * channel(color.greenF()) + 0.0722 * channel(color.blueF()) + 0.05;
        };
        struct Nav { int w; int h; const char *tier; int shortSide; bool dark; };
        for (const Nav &n : {Nav{120, 800, "compact", 800, false}, Nav{120, 800, "compact", 800, true}, Nav{144, 1080, "wide", 1080, false},
                             Nav{800, 76, "mini", 480, false}, Nav{720, 84, "tall", 720, false}}) {
            m_device.setDarkMode(n.dark);
            QVERIFY(show("NavRail { badges: ({ 0: 2, 8: 12 }) }", n.w, n.h, QString::fromLatin1(n.tier)));
            theme()->setProperty("shortSide", n.shortSide); // the panel's, not the nav's own
            m_screen->setProperty("horizontal", n.h < n.w);
            QTRY_VERIFY(!theme()->property("fading").toBool());
            QStringList wrong;
            int counts = 0;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (item->inherits("QQuickText")) {
                    const QString text = item->property("text").toString();
                    const int size = item->property("font").value<QFont>().pixelSize();
                    if (size < theme()->property("fontXs").toInt())
                        wrong << QStringLiteral("\"%1\" at %2").arg(text).arg(size);
                    if (item->parentItem()->objectName() == QLatin1String("badge") && ++counts) {
                        const double ink = light(item->property("color").value<QColor>());
                        const double disc = light(item->parentItem()->property("color").value<QColor>());
                        if (qMax(ink, disc) / qMin(ink, disc) < 4.5)
                            wrong << QStringLiteral("\"%1\" %2 to 1").arg(text).arg(qMax(ink, disc) / qMin(ink, disc));
                    }
                }
                for (QQuickItem *child : item->childItems())
                    walk(child);
            };
            walk(qobject_cast<QQuickItem *>(m_screen));
            QVERIFY(counts > 0);
            QVERIFY2(wrong.isEmpty(), qPrintable(QStringLiteral("%1%2: %3").arg(QLatin1String(n.tier), QLatin1String(n.dark ? ", dark" : ""), wrong.join(QStringLiteral("; ")))));
            cleanup();
        }
    }

    // The nav and More between them reach every page there is (Main.qml's
    // indexes, 0 to 9), each from one place only; and More has the two things
    // done to the display itself.
    void everyPageHasOnePlace()
    {
        QVERIFY(show("NavRail { }", 120, 800, QStringLiteral("compact")));
        QList<int> pages;
        for (const QVariant &v : m_screen->property("items").value<QJSValue>().toVariant().toList())
            if (v.toMap().value("screen").toInt() >= 0)
                pages << v.toMap().value("screen").toInt();
        cleanup();

        QVERIFY(show("MoreScreen { }", 1160, 800, QStringLiteral("compact")));
        QSignalSpy opened(m_screen, SIGNAL(openScreen(int)));
        QSignalSpy settings(m_screen, SIGNAL(openSettings()));
        for (const char *tile : {"more-briefs", "more-markets", "more-news", "more-projects", "more-boards", "more-games"}) {
            QTRY_VERIFY2(seen(tile), tile);
            tapAt(box(seen(tile)).center());
        }
        QCOMPARE(opened.count(), 6);
        // One line or two under them, the names of a row stand level.
        const auto nameY = [this](const char *tile) { return box(texts(seen(tile)).first()).y(); };
        QCOMPARE(nameY("more-news"), nameY("more-briefs"));
        QCOMPARE(nameY("more-games"), nameY("more-boards"));
        for (const QList<QVariant> &args : std::as_const(opened))
            pages << args.first().toInt();
        std::sort(pages.begin(), pages.end());
        QCOMPARE(pages, (QList<int>{0, 1, 2, 3, 4, 5, 6, 7, 8, 9}));
        m_device.sleeps = 0;
        tapAt(box(seen("more-settings")).center());
        tapAt(box(seen("more-sleep")).center());
        QCOMPARE(settings.count(), 1);
        QCOMPARE(m_device.sleeps, 1);
        QCOMPARE(opened.count(), 6);
    }

    // On Wide the brief read beside the list is marked in it, and still is
    // after a sync.
    void briefsOutlineSurvivesASync()
    {
        QVERIFY(show("BriefsScreen { }", 1920, 1080, QStringLiteral("wide")));
        auto *list = find("briefList");
        QVERIFY(list);
        // The one row marked, and it is the one drawn so (the ListRow in it).
        const auto onlyRow = [&](int index) {
            for (int i = 0; i < 3; ++i) {
                QQuickItem *row = nullptr;
                QMetaObject::invokeMethod(list, "itemAtIndex", Q_RETURN_ARG(QQuickItem *, row), Q_ARG(int, i));
                auto *line = row ? row->findChild<QQuickItem *>(QStringLiteral("briefRow")) : nullptr;
                if (!line || !line->isVisible() || line->property("chosen").toBool() != (i == index))
                    return false;
            }
            return true;
        };
        QTRY_VERIFY(onlyRow(0));
        QVERIFY(QMetaObject::invokeMethod(m_screen, "pick", Q_ARG(QVariant, 2)));
        QTRY_VERIFY(onlyRow(2));

        // A sync: every list is read again.
        m_store->showSource(QStringLiteral("nobody"));
        m_store->showSource(QString());
        QTRY_VERIFY(onlyRow(2));
        shoot(QStringLiteral("briefs-picked"));
    }

    // On the small panels a tap opens a brief as a page: the latest from its
    // block, an earlier one from its row. A sync leaves it open, and the list
    // where it was.
    void briefsOpenAsAPage()
    {
        QVERIFY(show("BriefsScreen { }", 800, 320, QStringLiteral("mini"))); // short, so the list scrolls
        auto *list = find("briefList");
        auto *reader = find("briefReader");
        QVERIFY(list && reader);
        QVERIFY(!reader->isVisible());
        QList<QQuickItem *> latest;
        collect(list, QStringLiteral("latestBrief"), latest);
        QCOMPARE(latest.size(), 1);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, latest.first()->mapToScene(QPointF(40, 40)).toPoint());
        QTRY_VERIFY(reader->isVisible());
        QCOMPARE(m_screen->property("current").toMap().value("id"), m_store->briefs().value(0).toMap().value("id"));
        QMetaObject::invokeMethod(m_screen, "closeDetail");
        QTRY_VERIFY(!reader->isVisible());

        const qreal end = list->property("contentHeight").toReal() - list->height();
        QVERIFY(end > 60);
        list->setProperty("contentY", 60);
        m_store->showSource(QStringLiteral("nobody"));
        m_store->showSource(QString());
        QTest::qWait(50);
        QCOMPARE(list->property("contentY").toReal(), 60.0);

        QVERIFY(QMetaObject::invokeMethod(m_screen, "pick", Q_ARG(QVariant, 1)));
        const QVariant second = m_store->briefs().value(1).toMap().value("id");
        QTRY_VERIFY(reader->isVisible());
        m_store->showSource(QStringLiteral("nobody"));
        m_store->showSource(QString());
        QCOMPARE(m_screen->property("current").toMap().value("id"), second);
        QVERIFY(reader->isVisible());
    }

    // ---- Projects

    // The list opens on what is going on now: rows a full touch target high,
    // every name whole. A tap opens the project as a page of its own, and
    // closeDetail() (Main.qml calls it on the way out) shuts it.
    void projectsOpenFromTheirRow()
    {
        struct Page { int w; int h; const char *tier; };
        for (const Page &p : {Page{1160, 800, "compact"}, Page{800, 404, "mini"}}) {
            const QString where = QString::fromLatin1(p.tier);
            QVERIFY(show("ProjectsScreen { }", p.w, p.h, where));
            const QVariantMap first = m_store->currentProjects().first().toMap();
            const QByteArray name = "project-" + first.value("id").toByteArray();
            QTRY_VERIFY2(seen(name.constData()), name.constData());
            QTest::qWait(500); // the rows settle in
            QQuickItem *row = seen(name.constData());
            QVERIFY(row->height() >= theme()->property("rowHeight").toReal());
            QCOMPARE(row->property("title").toString(), first.value("name").toString());
            QVERIFY(!seen("headerBack"));
            tapAt(box(row).center());
            QTRY_VERIFY(seen("headerBack"));
            QCOMPARE(m_screen->property("selected").toString(), first.value("id").toString());
            QTest::qWait(400);
            shoot(QStringLiteral("project-%1").arg(where));
            QMetaObject::invokeMethod(m_screen, "closeDetail");
            QTRY_VERIFY(!seen("headerBack"));
            cleanup();
        }
    }

    // Main.qml calls closeDetail() on the way out: whoever opens the page next
    // finds it at its top, not where it was left.
    void aPageLeftIsBackAtItsTop()
    {
        for (const QByteArray &page : {QByteArray("ProjectsScreen { }"), QByteArray("BriefsScreen { }"), QByteArray("MarketsScreen { }")}) {
            QVERIFY(show(page, 800, 320, QStringLiteral("mini"))); // short, so the list scrolls
            QQuickItem *list = find(page.startsWith("Projects") ? "projectsList" : page.startsWith("Briefs") ? "briefList" : "marketsList");
            QVERIFY2(list, page.constData());
            QTRY_VERIFY2(list->property("contentHeight").toReal() > list->height() + 60, page.constData());
            list->setProperty("contentY", 60);
            QVERIFY(QMetaObject::invokeMethod(m_screen, "closeDetail"));
            QCOMPARE(list->property("contentY").toReal(), 0.0);
            cleanup();
        }
    }

    // What an open page shows can leave the feed: the page goes back to its
    // list, never on to another item's.
    void anOpenPageClosesWhenItsItemIsGone()
    {
        for (const QByteArray &page : {QByteArray("ProjectsScreen { }"), QByteArray("BriefsScreen { }"), QByteArray("MarketsScreen { }")}) {
            QVERIFY(show(page, 1160, 800, QStringLiteral("compact")));
            const QVariant which = page.startsWith("Projects") ? m_store->currentProjects().at(1).toMap().value("id")
                                   : page.startsWith("Briefs") ? QVariant(1) : QVariant(QStringLiteral("AAPL"));
            QVERIFY(QMetaObject::invokeMethod(m_screen, "pick", Q_ARG(QVariant, which)));
            QTRY_VERIFY2(seen("headerBack"), page.constData());
            m_screen->setProperty("selected", QStringLiteral("gone"));
            QTRY_VERIFY2(!seen("headerBack"), page.constData());
            cleanup();
        }
    }

    // ---- Markets

    // Three chips, opening on the holdings; a row a symbol, tall enough to
    // tap, with every price ending on one line; a chip changes the rows; a tap
    // opens a symbol's page and closeDetail() shuts it, a metric's alike.
    void marketsRowsOpenAPage()
    {
        QVERIFY(show("MarketsScreen { }", 1160, 800, QStringLiteral("compact")));
        const auto rows = [&] { QList<QQuickItem *> out; collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("marketsRow"), out); return out; };
        const auto titles = [&] { QStringList out; for (QQuickItem *r : rows()) out << r->property("title").toString(); return out; };
        const auto tap = [&](QQuickItem *item) { QTest::mouseClick(m_window, Qt::LeftButton, {}, item->mapToScene(QPointF(200, item->height() / 2)).toPoint()); };

        QStringList chips;
        for (const QVariant &v : find("marketsChips")->property("model").toList())
            chips << v.toMap().value("label").toString();
        QCOMPARE(chips, QStringList({"Holdings 4", "Watchlist 2", "Metrics"}));
        QCOMPARE(titles(), QStringList({"SPY", "AAPL", "NVDA", "MSFT"}));
        QCOMPARE(m_screen->property("segment").toString(), QStringLiteral("markets"));
        QVERIFY(find("marketsWorth")->isVisible());

        QList<QQuickItem *> prices;
        collect(qobject_cast<QQuickItem *>(m_screen), QStringLiteral("marketsPrice"), prices);
        QCOMPARE(prices.size(), 4);
        for (QQuickItem *p : std::as_const(prices)) {
            QCOMPARE(p->width(), prices.first()->width());
            QCOMPARE(p->mapToScene(QPointF(0, 0)).x(), prices.first()->mapToScene(QPointF(0, 0)).x());
            QVERIFY(p->childrenRect().width() <= p->width());
        }
        const QList<QQuickItem *> held = rows();
        for (QQuickItem *r : held)
            QVERIFY(r->height() >= theme()->property("rowHeight").toReal());
        // What to keep an eye on stands after the name.
        QVERIFY(held.at(1)->property("detail").toString().contains(QStringLiteral("Earnings")));

        auto *md = find("marketsDetail");
        shoot(QStringLiteral("markets"));
        QTRY_VERIFY(held.at(1)->opacity() == 1);
        tap(held.at(1));
        QTRY_VERIFY(md->property("pushed").toBool());
        QCOMPARE(md->property("detailTitle").toString(), QStringLiteral("AAPL"));
        QCOMPARE(md->property("detailSubtitle").toString(), QStringLiteral("Apple"));
        QTest::qWait(300);
        shoot(QStringLiteral("markets-detail"));
        QVERIFY(QMetaObject::invokeMethod(m_screen, "closeDetail"));
        QVERIFY(!md->property("pushed").toBool());

        // The list's own first row is the one beside it, not AAPL still.
        QVERIFY(QMetaObject::invokeMethod(find("marketsChips"), "picked", Q_ARG(QString, QStringLiteral("watching"))));
        QCOMPARE(md->property("detailTitle").toString(), QStringLiteral("TSLA"));
        QCOMPARE(titles(), QStringList({"TSLA", "BTC-USD"}));
        QVERIFY(!find("marketsWorth")->isVisible());

        // No bars of the day yet: its page draws the last prices instead.
        QVERIFY(QMetaObject::invokeMethod(m_screen, "pick", Q_ARG(QVariant, QStringLiteral("BTC-USD"))));
        QTRY_VERIFY(find("marketsHistory")->isVisible());
        QTRY_VERIFY(find("marketsHistory")->height() > 0);
        QCOMPARE(find("marketsHistory")->opacity(), 1.0);
        QVERIFY(QMetaObject::invokeMethod(m_screen, "closeDetail"));

        m_screen->setProperty("filter", QStringLiteral("metrics"));
        QCOMPARE(m_screen->property("segment").toString(), QStringLiteral("metrics"));
        QCOMPARE(rows().size(), 8);
        QTest::qWait(300); // the page that was open has faded out
        tap(rows().first());
        QTRY_VERIFY(md->property("pushed").toBool());
        QCOMPARE(md->property("detailTitle").toString(), rows().first()->property("title").toString());
    }

    // On every panel the rows keep to the page, and a price is never cut.
    void marketsFitsEveryPanel()
    {
        const struct { const char *tier; int w, h; } panels[] = {{"compact", 1160, 800}, {"wide", 1776, 1080}, {"mini", 800, 404}, {"tall", 720, 1196}};
        for (const auto &panel : panels) {
            QVERIFY(show("MarketsScreen { filter: 'watching' }", panel.w, panel.h, QLatin1String(panel.tier)));
            auto *screen = qobject_cast<QQuickItem *>(m_screen);
            QList<QQuickItem *> prices;
            collect(screen, QStringLiteral("marketsPrice"), prices);
            QCOMPARE(prices.size(), 2);
            for (QQuickItem *p : std::as_const(prices)) {
                QVERIFY2(p->mapToItem(screen, QPointF(p->width(), 0)).x() <= panel.w, panel.tier);
                QVERIFY2(p->childrenRect().width() <= p->width() && p->childrenRect().x() >= 0, panel.tier);
            }
            QVERIFY(QMetaObject::invokeMethod(m_screen, "pick", Q_ARG(QVariant, QStringLiteral("TSLA"))));
            QTest::qWait(300);
            shoot(QStringLiteral("markets-detail-%1").arg(QLatin1String(panel.tier)));
            cleanup();
        }
    }

    // ---- Calendar
private:
    // Items that show, by name, in tree order.
    QList<QQuickItem *> shownItems(const char *name)
    {
        QList<QQuickItem *> all, out;
        collect(qobject_cast<QQuickItem *>(m_screen), QLatin1String(name), all);
        for (QQuickItem *item : std::as_const(all))
            if (item->isVisible())
                out << item;
        return out;
    }
    void tapOn(QQuickItem *item)
    {
        QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint());
    }
    // The demo with other events (its own never overlap); none puts its own back.
    void useEvents(const QJsonArray &events)
    {
        if (events.isEmpty()) {
            qunsetenv("MCFLY_DEMO_FEED");
        } else {
            QFile demo(QStringLiteral(":/McFly/resources/demo/feed.json"));
            QVERIFY(demo.open(QIODevice::ReadOnly));
            QJsonObject root = QJsonDocument::fromJson(demo.readAll()).object();
            root.insert("events", events);
            QFile file(m_feedDir.filePath(QStringLiteral("feed.json")));
            QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
            file.write(QJsonDocument(root).toJson());
            qputenv("MCFLY_DEMO_FEED", file.fileName().toLocal8Bit());
        }
        m_store->start();
    }
    static QJsonObject event(const QString &title, const QString &start, double hours)
    {
        return {{"calendar", "Work"}, {"title", title}, {"dayOffset", 0}, {"start", start}, {"hours", hours}, {"color", "#5B7CF5"}};
    }
    QTemporaryDir m_feedDir;

private slots:
    // Seven days, a button each, and Later for what comes after them: today
    // is the one chosen, a free day says so, a day after the week opens from
    // Later, and closeDetail() (idle, the nav item tapped again) is back at
    // today and the list.
    void calendarPicksADay()
    {
        const struct { int w; int h; const char *tier; } panels[] = {{1160, 800, "compact"}, {1776, 1080, "wide"}, {800, 404, "mini"}, {720, 1196, "tall"}};
        for (const auto &p : panels) {
            const QString where = QString::fromLatin1(p.tier);
            QVERIFY(show("CalendarScreen { }", p.w, p.h, where));
            QTRY_COMPARE(shownItems("dayButton").size(), 7);
            const auto chosen = [this]() {
                QStringList out;
                const auto buttons = shownItems("dayButton");
                for (QQuickItem *b : buttons)
                    if (b->property("chosen").toBool())
                        out << b->property("number").toString();
                return out;
            };
            const QDate today = m_fake.date();
            QCOMPARE(chosen(), QStringList{QString::number(today.day())});
            QTRY_COMPARE(shownItems("eventRow").size(), 3);

            // Big enough to tap, apart, and on the page.
            const QList<QQuickItem *> strip = shownItems("dayButton") + shownItems("laterButton");
            QCOMPARE(strip.size(), 8);
            const auto box = [](QQuickItem *b) { return b->mapRectToScene(QRectF(0, 0, b->width(), b->height())); };
            QTRY_VERIFY(box(strip.last()).right() > p.w / 2);
            for (int i = 0; i < strip.size(); ++i) {
                QVERIFY2(box(strip.at(i)).width() >= 64 && box(strip.at(i)).height() >= 64 && box(strip.at(i)).right() <= p.w, qPrintable(where));
                if (i > 0)
                    QVERIFY2(box(strip.at(i)).left() - box(strip.at(i - 1)).right() >= 7.5, qPrintable(where));
            }

            // Nothing is on in five days.
            tapOn(strip.at(5));
            QCOMPARE(chosen(), QStringList{QString::number(today.addDays(5).day())});
            QTRY_COMPARE(shownItems("nothingPlanned").size(), 1);
            QCOMPARE(shownItems("eventRow").size(), 0);
            shoot(QStringLiteral("calendar-free-%1").arg(where));

            tapOn(strip.at(7));
            QTRY_COMPARE(shownItems("laterRow").size(), 2); // in 8 and in 11 days
            QCOMPARE(chosen(), QStringList());
            QTRY_VERIFY(shownItems("laterRow").last()->y() > 60); // laid out, not in a pile
            tapOn(shownItems("laterRow").first());
            QTRY_COMPARE(shownItems("eventRow").size(), 1);
            QCOMPARE(shownItems("eventRow").first()->property("title").toString(), QStringLiteral("Board prep"));
            QCOMPARE(shownItems("headerBack").size(), 1);

            m_screen->setProperty("hours", true);
            QMetaObject::invokeMethod(m_screen, "closeDetail");
            QCOMPARE(chosen(), QStringList{QString::number(today.day())});
            QVERIFY(!m_screen->property("hours").toBool());
            QTRY_COMPARE(shownItems("eventRow").size(), 3);
            cleanup();
        }
    }

    // What is to do stands under the day's events, what has a time first. A
    // reminder dims once its time has come; a to-do stays to do. A day with
    // nothing else on is a list whatever view is picked.
    void calendarListsWhatIsToDo()
    {
        const QDateTime before = m_fake;
        const auto restore = qScopeGuard([&]() { m_fake = before; useEvents({}); });
        useEvents({event(QStringLiteral("Standup"), QStringLiteral("09:30"), 0.25)});
        QVERIFY(show("CalendarScreen { }", 1160, 800, QStringLiteral("compact")));
        const auto said = [this]() {
            QStringList out;
            const auto rows = shownItems("taskRow");
            for (QQuickItem *row : rows)
                out << QStringList{row->property("from").toString(), row->property("title").toString(), row->property("detail").toString(),
                                   row->opacity() < 1 ? QStringLiteral("over") : QString()}.join(QLatin1Char('|'));
            return out;
        };
        const QStringList today{QStringLiteral("5:30 pm|Call mom||"), QStringLiteral("To do|Renew the passport|Grok|"),
                                QStringLiteral("To do|Send the Q4 invoice|Due today · Acme, net 30|")};
        QTRY_COMPARE(said(), today);
        QTRY_VERIFY(box(shownItems("tasksLabel").first()).top() >= box(shownItems("eventRow").first()).bottom());
        QVERIFY(box(shownItems("taskRow").first()).top() >= box(shownItems("tasksLabel").first()).bottom());
        shoot(QStringLiteral("calendar-todo"));

        m_fake.setTime(QTime(17, 31));
        emit m_store->nowAngleChanged(); // a minute later
        QTRY_COMPARE(said().first(), QStringLiteral("5:30 pm|Call mom||over"));
        QCOMPARE(said().mid(1), today.mid(1));

        // Hours is the events' own; in two days there is only the to-do.
        m_screen->setProperty("hours", true);
        QTRY_COMPARE(shownItems("hourBlock").size(), 1);
        QCOMPARE(shownItems("taskRow").size(), 0);
        tapOn(shownItems("dayButton").at(2));
        QTRY_COMPARE(said(), QStringList{QStringLiteral("To do|Book flights for Austin||")});
        QCOMPARE(shownItems("calendarView").size(), 0);
        QCOMPARE(shownItems("dayDot").size(), 2);
    }

    // A row of Home opens the day at what it is about: a to-do as well, under
    // every event of the day.
    void calendarOpensAtAToDo()
    {
        const auto restore = qScopeGuard([this]() { useEvents({}); });
        QJsonArray events;
        for (int hour = 8; hour < 20; ++hour)
            events << event(QStringLiteral("Call %1").arg(hour), QStringLiteral("%1:00").arg(hour, 2, 10, QLatin1Char('0')), 0.5);
        useEvents(events);
        QVERIFY(show("CalendarScreen { }", 1160, 800, QStringLiteral("compact")));
        QTRY_COMPARE(shownItems("eventRow").size(), 12);
        const auto inView = [this]() { return box(find("dayList")).contains(box(shownItems("taskRow").last()).center()); };
        QTest::qWait(400);
        QVERIFY(!inView());
        const QVariant id = m_store->eventDays().first().toMap().value("tasks").toList().last().toMap().value("id");
        QVERIFY(QMetaObject::invokeMethod(m_screen, "settle", Q_ARG(QVariant, id)));
        QTRY_VERIFY(inView());
    }

    // Midnight moves today on, unless a day still to come is open.
    void calendarRollsOverAtMidnight()
    {
        const QDateTime before = m_fake;
        const auto restore = qScopeGuard([&]() { m_fake = before; m_store->start(); });
        QVERIFY(show("CalendarScreen { }", 1160, 800, QStringLiteral("compact")));
        const auto chosen = [this]() {
            const auto buttons = shownItems("dayButton");
            for (int i = 0; i < buttons.size(); ++i)
                if (buttons.at(i)->property("chosen").toBool())
                    return qMakePair(i, buttons.at(i)->property("number").toString());
            return qMakePair(-1, QString());
        };
        const auto number = [&](int days) { return QString::number(before.date().addDays(days).day()); };
        QTRY_COMPARE(chosen(), qMakePair(0, number(0)));
        m_fake = QDateTime(before.date().addDays(1), QTime(0, 1));
        m_store->start();
        QTRY_COMPARE(chosen(), qMakePair(0, number(1)));
        QTRY_VERIFY(shownItems("dayButton").at(3)->x() > shownItems("dayButton").at(2)->x() + 64); // laid out again
        tapOn(shownItems("dayButton").at(3));
        QTRY_COMPARE(chosen(), qMakePair(3, number(4)));
        m_fake = m_fake.addDays(1);
        m_store->start();
        QTRY_COMPARE(chosen(), qMakePair(2, number(4)));
    }

    // Two things at once say so on both rows, whole however long the names;
    // Hours puts them side by side, and a tap on one is back in the list.
    void calendarNamesAClashAndShowsTheHours()
    {
        const QString planning = QStringLiteral("Quarterly planning with the leadership team, finance and the holiday crew");
        useEvents({event(QStringLiteral("Early run"), QStringLiteral("06:30"), 0.5), event(QStringLiteral("Breakfast"), QStringLiteral("08:00"), 0.5),
                   event(QStringLiteral("Standup"), QStringLiteral("09:30"), 0.25), event(QStringLiteral("Lunch"), QStringLiteral("12:00"), 1),
                   event(planning, QStringLiteral("15:00"), 1), event(QStringLiteral("Dentist"), QStringLiteral("15:30"), 1),
                   event(QStringLiteral("Dinner"), QStringLiteral("19:00"), 1), event(QStringLiteral("Film"), QStringLiteral("20:30"), 1)});
        const auto restore = qScopeGuard([this]() { useEvents({}); });
        QVERIFY(show("CalendarScreen { }", 1160, 800, QStringLiteral("compact")));
        QTRY_COMPARE(shownItems("eventRow").size(), 8);

        QStringList said;
        const auto labels = shownItems("clashLabel");
        for (QQuickItem *label : labels) {
            said << label->property("text").toString();
            QVERIFY(!label->property("truncated").toBool());
        }
        QCOMPARE(said, (QStringList{QStringLiteral("Overlaps Dentist"), QStringLiteral("Overlaps ") + planning}));
        QCOMPARE(shownItems("dayDot").size(), 2); // today, and a to-do in two days
        QCOMPARE(shownItems("dayDot").first()->property("color").value<QColor>(), theme()->property("danger").value<QColor>());
        QCOMPARE(shownItems("dayDot").last()->property("color").value<QColor>(), theme()->property("textMuted").value<QColor>());

        // At ten past three it opens with what is on now in view, scrolled past the morning.
        QQuickItem *list = find("dayList");
        QVERIFY(list);
        const auto rowY = [&](int i) { return shownItems("eventRow").at(i)->mapToItem(list, QPointF(0, 0)).y(); };
        QTRY_VERIFY(rowY(0) < -60);
        QVERIFY(rowY(4) >= 0 && rowY(5) + 88 < list->height());
        shoot(QStringLiteral("calendar-clash"));
        // A sync leaves the page where the person scrolled it.
        const auto staysPut = [&](QQuickItem *view) {
            QTest::qWait(500); // done placing itself
            view->setProperty("contentY", 37);
            m_store->start();
            QTest::qWait(500);
            return view->property("contentY").toReal();
        };
        QCOMPARE(staysPut(list), 37.0);

        // Hours, by the switch: what overlaps side by side, now in view.
        QQuickItem *views = find("calendarView");
        QVERIFY(views);
        QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, views->mapToScene(QPointF(views->width() - 40, views->height() / 2)).toPoint());
        QTRY_COMPARE(shownItems("hourBlock").size(), 8);
        QCOMPARE(shownItems("eventRow").size(), 0);
        // Asked for each time: a new width makes the blocks again.
        const auto block = [this](int i) {
            const QQuickItem *b = shownItems("hourBlock").at(i);
            return QRectF(b->position(), b->size());
        };
        QTRY_VERIFY(block(4).right() < block(5).left());
        QVERIFY(block(5).top() < block(4).bottom());
        QQuickItem *hours = find("dayHours");
        QQuickItem *now = find("nowLine");
        QVERIFY(hours && now && now->isVisible());
        const auto nowY = [&]() { return now->mapToItem(hours, QPointF(0, 0)).y(); };
        QTRY_VERIFY(nowY() > 0 && nowY() < hours->height());
        // The store's clock, not the wall's: ten minutes into the block at three.
        QVERIFY(now->y() > block(4).top() && now->y() < block(5).top());
        shoot(QStringLiteral("calendar-hours"));
        QCOMPARE(staysPut(hours), 37.0);

        hours->setProperty("contentY", block(5).top() - 60);
        tapOn(shownItems("hourBlock").at(5));
        QTRY_COMPARE(shownItems("eventRow").size(), 8);
        QCOMPARE(views->property("currentIndex").toInt(), 0);
        QTRY_VERIFY(rowY(5) >= 0 && rowY(5) < list->height() - 88);
        shoot(QStringLiteral("calendar-tapped"));
    }
};

QTEST_MAIN(TestScreens)
#include "tst_screens.moc"
