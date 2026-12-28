#pragma once

#include <QDate>
#include <QDateTime>
#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QSettings>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

class SupabaseClient;

// Single source of feed data for the QML UI: what the agents pushed.
//
// Modes:
//   demo    - no backend configured (or --demo): sample data
//   pairing - backend configured but this display has no session yet
//   live    - signed in as the device user; data synced from Supabase
//
// Rows keep their database shape (snake_case) and are decorated with a few
// display-ready fields (labels, colors, sparkline points) in rebuild().
//
// `today` is the one local date the whole UI treats as today. It moves on at
// local midnight (and when the clock jumps).
class FeedStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString mode READ mode NOTIFY modeChanged)
    Q_PROPERTY(bool online READ online NOTIFY statusChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY statusChanged)
    Q_PROPERTY(QString pairingCode READ pairingCode NOTIFY pairingChanged)
    Q_PROPERTY(QString today READ today NOTIFY todayChanged)       // local date, yyyy-MM-dd
    Q_PROPERTY(QString displayName READ displayName NOTIFY dataChanged)
    Q_PROPERTY(QString lastSyncLabel READ lastSyncLabel NOTIFY statusChanged)

    Q_PROPERTY(QVariantList agents READ agents NOTIFY dataChanged)
    // Shared notes McFly keeps about the user (memory), pinned first:
    // { text, pinned, updatedLabel }. Read-only here; edited on the web.
    Q_PROPERTY(QVariantList memories READ memories NOTIFY dataChanged)
    // Calendar subscriptions and their health: { name, color, enabled,
    // syncedLabel, error, eventCount }. Managed on the web.
    Q_PROPERTY(QVariantList calendarSources READ calendarSources NOTIFY dataChanged)
    // What to say when a calendar's last sync failed ("Family didn't sync: the
    // link answered 404"); empty while they all read.
    Q_PROPERTY(QString calendarTrouble READ calendarTrouble NOTIFY dataChanged)
    // Briefs carry `summary` (the first words, plain), `bullets` (the body's
    // "- " points) and `blocks`, the body in order for a reader:
    // [{ kind: "paragraph", text } | { kind: "points", items }]. Quotes
    // and metrics carry their range over the history (low, high, lowLabel,
    // highLabel, rangePos 0..1), `ranges` (a quote's day and year, then that
    // one: { label, lowLabel, highLabel, pos }) and changedMs / changedUp
    // (when this display saw the value move; 0 until it does). Quotes add
    // `swingPct`, `watchText` (the first signal to keep an eye on) and, on a
    // big mover, `moveLabel` ("4.8× its usual daily move"); metrics add trend,
    // good, anomaly and usualLabel. Board widgets carry `known`: QML skips a
    // type it can't draw.
    Q_PROPERTY(QVariantList briefs READ briefs NOTIFY dataChanged)     // newest first
    Q_PROPERTY(QVariantMap latestBrief READ latestBrief NOTIFY dataChanged)
    Q_PROPERTY(QVariantList quotes READ quotes NOTIFY dataChanged)     // in display order, hidden ones left out
    // The holdings among the shown quotes, summed: { held, count, valueLabel,
    // dayChangeLabel, dayPctLabel, dayUp, totalChangeLabel, totalPctLabel, totalUp }.
    Q_PROPERTY(QVariantMap portfolio READ portfolio NOTIFY dataChanged)
    // The same quotes in two lists, an empty one left out:
    // [{ id: "held" | "watching", label, count, quotes }].
    Q_PROPERTY(QVariantList quoteGroups READ quoteGroups NOTIFY dataChanged)
    // Today's big movers, strongest first, shaped like highlights.
    Q_PROPERTY(QVariantList movers READ movers NOTIFY dataChanged)
    // The report on show (the newest, or the one picked): `hero` is its lead
    // story, `others` the rest in order, `sections` all of them by section.
    Q_PROPERTY(QVariantMap news READ news NOTIFY dataChanged)
    Q_PROPERTY(QVariantList newsReports READ newsReports NOTIFY dataChanged) // every report, newest first
    Q_PROPERTY(QVariantList stories READ stories NOTIFY dataChanged)   // the shown report's items, flat, in order
    Q_PROPERTY(QVariantList newsSources READ newsSources NOTIFY dataChanged) // agents with a report, newest first
    Q_PROPERTY(QString newsSource READ newsSource NOTIFY dataChanged)  // the agent id filtering the reports, or ""
    // Blocked first, done last. `line` is the one line a list shows under the
    // name: "Blocked in App Review for 5 days", "Next: …", the last update.
    Q_PROPERTY(QVariantList projects READ projects NOTIFY dataChanged)
    // The projects in a group per status, in the order the list shows them
    // (groupProjects()).
    Q_PROPERTY(QVariantList projectGroups READ projectGroups NOTIFY dataChanged)
    // The ones to look at first: every blocked one, then what moved in the last
    // week, newest first (not the done ones), twelve in all unless more are blocked.
    Q_PROPERTY(QVariantList currentProjects READ currentProjects NOTIFY dataChanged)
    Q_PROPERTY(QVariantList metrics READ metrics NOTIFY dataChanged)   // visible metrics in display order, each with history
    Q_PROPERTY(QVariantList metricGroups READ metricGroups NOTIFY dataChanged) // [{ name, metrics: [...] }]
    Q_PROPERTY(QVariantList dashboards READ dashboards NOTIFY dataChanged) // visible, in order, widgets decorated
    // Events from yesterday on, by start. `place` is the location as a person
    // says it (a meeting link is its service, "Zoom"), `line` the calendar and
    // the place.
    Q_PROPERTY(QVariantList events READ events NOTIFY dataChanged)
    // Calendar's days: today and the six after it, there even when nothing is
    // on, then every later day with something on: { day, short ("Fri"), number
    // ("25"), name ("Today", "Tomorrow", "Sunday"), heading (with the date past
    // the week, "Friday, January 1"), dateLabel ("December 25"), countLabel
    // ("7 events, 4 to do", empty on a free day), line (all of it by name),
    // conflictCount, loadLabel ("Busiest 10:00 am – 12:30 pm, 1 conflict"),
    // events, tasks }. These events carry `clash` ("conflict", "backToBack" or
    // "", by dayLoad) and its words, `clashLabel` ("Overlaps Pulse review").
    // Tasks are the open to-dos and reminders, timeline rows with `when` and
    // `line`, each on the day it is due (today when overdue or undated), what
    // has a time first.
    Q_PROPERTY(QVariantList eventDays READ eventDays NOTIFY dataChanged)
    Q_PROPERTY(QVariantList upcoming READ upcoming NOTIFY dataChanged) // the next few events from now
    // Today in time order: the Pulse report, briefs, project updates and events,
    // each { kind, startMs, endMs, timeLabel, title, detail, color, target, ... }.
    // Past, now and next are left to QML, which has a ticking clock.
    Q_PROPERTY(QVariantList timeline READ timeline NOTIFY dataChanged)
    // What is still planned, for Home: { next, rest }. `next` is the one thing
    // to know (on now, else the next with a time today, else an all-day one,
    // else tomorrow's first, else the next event there is; empty when there is
    // none), `rest` the others today and tomorrow. Timeline rows, each with its
    // `day`, its `dayLabel` and `when` ("5:30 pm", "All day", "To do"). What has
    // ended leaves on the minute.
    Q_PROPERTY(QVariantMap ahead READ ahead NOTIFY aheadChanged)
    Q_PROPERTY(QString assistantProvider READ assistantProvider NOTIFY dataChanged) // platform_settings: claude | grok
    // What stands out right now, at most five, ranked the way the console's
    // lib/insights.ts ranks them (a board's status going down slots in second):
    // { id, kind, icon, title, detail, color, tone, screen, segment, itemId,
    // question, ... }. Time-relative ("starts in 12 min"), so it is checked
    // again each minute, apart from dataChanged.
    Q_PROPERTY(QVariantList highlights READ highlights NOTIFY highlightsChanged)
    // The blocked projects McFly calls out ("Needs you" on Home, Ambient and
    // the glance): `projects`' blocked ones, less those dismissed.
    Q_PROPERTY(QVariantList needsYou READ needsYou NOTIFY dismissalsChanged)
    // Everything waiting on the person, for Home and the nav's count: the
    // oldest open ask first (kind "ask", `count` of them), then what stands
    // out as wrong (highlights that are blocked, down or unusually bad):
    // { kind, id, icon, title, detail, color, count, screen, segment, board, itemId }.
    Q_PROPERTY(QVariantList needs READ needs NOTIFY needsChanged)
    // The dismissal waiting out its undo: { id, label }, or empty.
    Q_PROPERTY(QVariantMap pendingDismissal READ pendingDismissal NOTIFY pendingDismissalChanged)
    // Questions agents asked that are still open (the asks table, oldest
    // first), less one being answered here and any put off (putOffAsk):
    // { id, question (tidied for the
    // card), rawQuestion (as the server has it, for answer_ask), detail,
    // choices (2 to 4 labels exactly as the server has them, the first the
    // main one), url, agentName, agentColor, askedLabel ("12 min ago"),
    // expiresLabel ("until 6:00 PM", or "") }. One that runs out leaves on
    // the minute.
    Q_PROPERTY(QVariantList asks READ asks NOTIFY asksChanged)
    // The answer waiting out its undo: { id, choice, agentName, question (the
    // raw one it answers) }, or empty.
    Q_PROPERTY(QVariantMap pendingAnswer READ pendingAnswer NOTIFY pendingAnswerChanged)
    // How the quotes moved today: { up, down, flat, total, label ("16 up ·
    // 19 down"), line (with the time of the newest price before it) }.
    Q_PROPERTY(QVariantMap marketBreadth READ marketBreadth NOTIFY dataChanged)
    // Where now sits on a 24-hour dial: degrees clockwise from midnight at the
    // top (noon at the bottom), like the timeline's startAngle. Each minute.
    Q_PROPERTY(double nowAngle READ nowAngle NOTIFY nowAngleChanged)

public:
    FeedStore(SupabaseClient *client, bool forceDemo, QObject *parent = nullptr);

    void start();

    QString mode() const { return m_mode; }
    bool online() const { return m_online; }
    QString lastError() const { return m_lastError; }
    QString pairingCode() const { return m_pairingCode; }
    QString today() const { return m_today.toString(Qt::ISODate); }
    QDate todayDate() const { return m_today; }
    QString displayName() const { return m_displayName; }
    QString lastSyncLabel() const;

    QVariantList agents() const { return m_agents; }
    QVariantList memories() const { return m_memories; }
    QVariantList calendarSources() const { return m_calendarSources; }
    QString calendarTrouble() const { return m_calendarTrouble; }
    // Sends a patch of this display's settings to the server
    // (device_update_settings). Live mode only.
    void pushDeviceSettings(const QVariantMap &patch);
    // Runs fn with a session, refreshing it first when there is none.
    // onFail runs instead when fn won't: the refresh failed, or the display
    // was re-paired (or signed out) meanwhile. MessageStore reads and writes
    // the thread through it too.
    void withSession(std::function<void()> fn, std::function<void()> onFail = {});
    QVariantList briefs() const { return m_briefs; }
    QVariantMap latestBrief() const { return m_latestBrief; }
    QVariantList quotes() const { return m_quotes; }
    QVariantMap portfolio() const { return m_portfolio; }
    QVariantList quoteGroups() const { return m_quoteGroups; }
    QVariantList movers() const { return m_movers; }
    QVariantMap news() const { return m_news; }
    QVariantList newsReports() const { return m_newsReports; }
    QVariantList stories() const { return m_stories; }
    QVariantList newsSources() const { return m_newsSources; }
    QString newsSource() const { return m_newsSourceId; }
    QVariantList projects() const { return m_projects; }
    QVariantList projectGroups() const { return m_projectGroups; }
    QVariantList currentProjects() const { return m_currentProjects; }
    QVariantList needsYou() const { return m_needsYou; }
    QVariantList needs() const { return m_needs; }
    QVariantMap pendingDismissal() const { return m_pendingDismissal; }
    QVariantList asks() const { return m_asks; }
    QVariantMap pendingAnswer() const { return m_pendingAnswer; }
    QVariantList metrics() const { return m_metrics; }
    QVariantList metricGroups() const { return m_metricGroups; }
    QVariantList dashboards() const { return m_dashboards; }
    QVariantList events() const { return m_events; }
    QVariantList eventDays() const { return m_eventDays; }
    QVariantList upcoming() const { return m_upcoming; }
    QString assistantProvider() const { return m_assistantProvider; }
    QVariantList timeline() const { return m_timeline; }
    QVariantMap ahead() const { return m_ahead; }
    QVariantList highlights() const { return m_highlights; }
    QVariantMap marketBreadth() const { return m_marketBreadth; }
    double nowAngle() const;
    // The store's clock (local time): the wall clock, or the tests' stand-in.
    // The assistant's suggestions use it too, so both agree on "now".
    QDateTime now() const { return m_clock ? m_clock() : QDateTime::currentDateTime(); }

    // A board (an index into `dashboards`) laid out as a bento for a grid of
    // `columns`: [{ index, indexes, col, row, colSpan, rowSpan, kind }], in
    // reading order, with no holes. The first metric is a 2×2 hero from four
    // columns up; two or more status widgets in a row become one full-width
    // "health" strip ({ kind: "health", indexes (the worst state first), state,
    // stateColor, summary, perRow }), one row tall for each row of `perRow` statuses it wraps to
    // (at most one a column, three on two columns, rows evened out);
    // a chart is 4×2 on six columns and full width on four or fewer; lists and
    // notes are 2×1; the rest 1×1. Unknown widget types get no cell. It reads
    // `dashboards`, so a binding should too to follow a sync.
    Q_INVOKABLE QVariantList boardLayout(int board, int columns) const;

    // Syncs now (live), or asks for a pairing code again now if the last try
    // failed (e.g. Wi-Fi was just joined). Also re-checks the date.
    Q_INVOKABLE void refresh();
    // The network is back: sync now if offline, instead of at the next retry.
    void networkUp();
    // Shows another day's report (an id from newsReports); "" goes back to the newest.
    Q_INVOKABLE void showReport(const QString &reportId);
    // Shows only one source's reports (an agent id from newsSources); "" shows every source.
    Q_INVOKABLE void showSource(const QString &agentId);
    // A project by id, decorated like the `projects` rows, or an empty map.
    Q_INVOKABLE QVariantMap project(const QString &id) const;
    // Dismiss a callout everywhere (the dismissals table, 20261021000070):
    // `id` is a highlight's id, or "blocked:<project id>" for Needs you. It
    // hides here at once and reaches the server after a few seconds unless
    // undoDismiss() takes it back; `label` names it on the undo bar. A
    // second dismissal sends the first straight away.
    Q_INVOKABLE void dismiss(const QString &id, const QString &label = QString());
    Q_INVOKABLE void undoDismiss();
    Q_INVOKABLE bool isDismissed(const QString &id) const;
    // Answer an ask (an id from `asks`) with one of its choices: it leaves
    // `asks` at once and reaches the server (answer_ask, with the question as
    // shown) after a few seconds unless undoAnswer() takes it back. Answered
    // on another screen in the meantime: a note says with what. Changed by
    // the agent meantime, or not sent at all (no session, signed out): it
    // comes back, with a note. A second answer sends the first now.
    Q_INVOKABLE void answer(const QString &id, const QString &choice);
    Q_INVOKABLE void undoAnswer();
    // Later: this ask leaves `asks` for half an hour, or half of what is left
    // when it closes sooner. Only here, and not kept over a restart; the agent
    // isn't told.
    Q_INVOKABLE void putOffAsk(const QString &id);
    // Forgets this display's session and shows a new pairing code (Settings → Re-pair).
    Q_INVOKABLE void unpair();
    // The quote for a symbol, decorated like the `quotes` rows, or an empty map.
    Q_INVOKABLE QVariantMap quote(const QString &symbol) const;

    // A short, spoken-style summary of what's on the display, for the
    // assistant's prompt and the demo answers.
    Q_INVOKABLE QString snapshotText(int maxChars = 6000) const;

    // A project's stages as the console draws them (stageTrack() in
    // admin/lib/feed-layout.ts): { steps: [{ name, state, word }], current,
    // index, headline, position }. Stages before the one it is in are done,
    // that one takes the project's status (blocked or paused, else current),
    // the rest are next; a done project has been through them all. `index`
    // is -1 before the first stage and the count once done. Empty for a
    // project without stages.
    static QVariantMap stageTrack(const QStringList &stages, const QString &stage, const QString &status);
    // How long a project has been in its stage: "under an hour", "5 hr",
    // "3 days", "2 wk", "4 mo"; empty when `since` isn't a time.
    static QString timeInStage(const QDateTime &since, const QDateTime &now);
    // Decorated projects (in `projects` order) as the Projects list groups
    // them, as the console's List view does: Blocked, Active, Paused, Up next
    // (planned), Done, every group present: { status, label, color, count,
    // offset (its first project's place in the whole list), projects }. A
    // status the display doesn't know joins Active.
    static QVariantList groupProjects(const QVariantList &projects);
    // How full one day is, by the app's rules (DayLoad.swift) and the
    // console's (lib/day-load.ts), from the day's event maps (id, startMs,
    // endMs, all_day) and its bounds: { conflicts: [{ startMs, endMs }]
    // (where two or more run at once, joined), kinds: { id: "conflict" or
    // "backToBack" (the next starts 0 to 5 minutes after the last ends) },
    // conflictCount, backToBackCount (links: three in a row is two),
    // busiestStartMs, busiestEndMs (the run of two or more events, 15
    // minutes or less apart, with the most booked time when that is an hour
    // or more; 0 when none) }. All-day events take no time; one running past
    // either edge counts only its part of the day. Their heat strip has no
    // place here.
    static QVariantMap dayLoad(const QVariantList &events, qint64 dayStartMs, qint64 dayEndMs);

    // Tests: a stand-in for the wall clock (local time). Call before start().
    void setClock(std::function<QDateTime()> now) { m_clock = std::move(now); }
    // Tests: how often live mode syncs.
    void setSyncIntervalMs(int ms);

signals:
    // This display's settings as the server has them (devices.settings),
    // after each sync that read them; empty when the server has none yet.
    void deviceSettingsReceived(const QVariantMap &settings);
    void modeChanged();
    void statusChanged();
    void pairingChanged();
    void todayChanged();
    void dataChanged();
    void highlightsChanged();
    void needsChanged();
    void aheadChanged();
    void dismissalsChanged();
    void pendingDismissalChanged();
    void asksChanged();
    void pendingAnswerChanged();
    // Once a minute, on the minute (and nothing else changes with it).
    void nowAngleChanged();
    void notify(const QString &message);
    // A reminder's time has come, once per reminder while this display runs
    // (or within a few minutes of it, at start): { id, title, notes, timeLabel }.
    void reminderDue(const QVariantMap &reminder);

private:
    void setMode(const QString &mode);
    void setOnline(bool online, const QString &error = {});
    void loadDemo();
    void loadLive();
    void retrySoon();
    void stopRetrying();
    void checkIn();
    void startPairing();
    void pollPairing();
    void rebuild();
    QVariantList publishedState() const;
    void rebuildProductivity(const QHash<QString, QVariantMap> &agentById);
    void rebuildTimeline(const QHash<QString, QVariantMap> &agentById);
    void rebuildDays();
    void armReminders();
    void fireReminders();
    void rebuildHighlights();
    void rebuildNeeds();
    void rebuildAhead();
    void onMinute();
    // Stamps a quote or metric row with when its value last changed, as this
    // display saw it (0 until it does): { changedMs, changedUp }.
    void markChange(QVariantMap &row, const QString &key, double value);
    bool updateToday();
    bool rollDay();
    QString dayLabel(const QDate &day) const;
    // A day's label as it reads inside a sentence: "yesterday", "Tuesday".
    QString inSentence(const QString &day) const;
    // "8:48 am" today, else the day: "As of yesterday".
    QString whenInSentence(const QDateTime &when) const;
    // When something last moved, short enough for a row's end: the time today,
    // then the day, then the date.
    QString movedLabel(const QDateTime &when) const;
    // A day on the calendar's agenda: its name and month/day, "Saturday 10/17".
    QString dayHeading(const QDate &day) const;
    QString timeLabel(const QDateTime &when) const;

    SupabaseClient *m_client;
    QSettings m_settings;
    bool m_forceDemo;
    QString m_mode = QStringLiteral("demo");
    bool m_online = false;
    QString m_lastError;

    QTimer m_syncTimer;
    QTimer m_retryTimer; // a failed sync, tried again before the next one
    int m_retryMs = 0;   // its last delay; 0 after a clean sync
    QTimer m_pairTimer;
    QTimer m_pairRetryTimer;
    QString m_pairingCode;
    QString m_pairingSecret;
    // Bumped for each new code and once paired; answers to older pairing
    // requests (a slow poll, a retry that crossed one) are ignored.
    int m_pairAttempt = 0;
    // Bumped when the device's session is dropped (re-pair, lost session) so
    // answers to requests made before are ignored.
    int m_generation = 0;
    // When this display last set devices.last_seen_at (monotonic; invalid until it has).
    QElapsedTimer m_lastCheckIn;
    QDateTime m_lastSync;

    std::function<QDateTime()> m_clock; // tests only; empty means the real clock
    QDate m_today;
    QTimer m_dayTimer; // fires just after local midnight
    QTimer m_minuteTimer; // fires just after each minute: nowAngle, highlights
    QTimer m_dismissTimer; // a dismissal's undo window
    QTimer m_answerTimer;  // an answer's undo window
    QTimer m_reminderTimer;     // fires at the next reminder's time
    QSet<QString> m_reminded;   // reminders already announced, by id

    // Raw rows as loaded (demo JSON or Supabase).
    QString m_displayName = QStringLiteral("McFly");
    QVariantList m_rawAgents, m_rawBriefs, m_rawQuotes, m_rawSymbols, m_rawReports;
    // Dismissals: the server's rows (key, hide_until), and the ones made here
    // that a sync hasn't brought back yet.
    QVariantList m_rawDismissals;
    QSet<QString> m_localDismissed;
    QVariantMap m_pendingDismissal;
    QVariantList m_needsYou;
    void commitDismissal();
    // needsYou and the highlights again, after a dismissal or a sync.
    void applyDismissals();
    QVariantList m_rawQuoteData; // quotes_latest: symbol, agent_id, as_of, data
    QVariantList m_rawMemories, m_memories;
    QVariantList m_published; // what the last dataChanged announced (publishedState)
    QVariantList m_rawCalendarSources, m_calendarSources;
    QString m_calendarTrouble;
    QVariantMap m_deviceSettings;
    bool m_deviceSettingsSeen = false;
    QVariantList m_rawProjects, m_rawMetrics, m_rawMetricSettings, m_rawDashboards, m_rawEvents;
    QVariantList m_rawTodos; // open todos and reminders (todos)
    // Open asks as loaded; the ones answered here that a sync still lists
    // (the server hasn't been told, or its answer is on the way); the answer
    // waiting out its undo; and what QML shows.
    QVariantList m_rawAsks;
    QSet<QString> m_localAnswered;
    QHash<QString, QDateTime> m_asksPutOff; // id → until
    QVariantMap m_pendingAnswer;
    QVariantList m_asks;
    void rebuildAsks();
    void commitAnswer();
    QString m_shownReportId; // "" = the newest
    QString m_newsSourceId;  // "" = every source
    QString m_assistantProvider = QStringLiteral("claude");

    // Decorated rows for QML.
    QVariantList m_agents, m_briefs, m_quotes, m_newsReports, m_stories, m_newsSources;
    QVariantList m_projects, m_projectGroups, m_metrics, m_metricGroups, m_dashboards, m_events, m_eventDays, m_upcoming;
    QVariantList m_timeline, m_tomorrow, m_tasks;
    QVariantMap m_latestBrief, m_news, m_portfolio;
    QVariantMap m_ahead{{"next", QVariantMap()}, {"rest", QVariantList()}};
    QVariantList m_highlights, m_needs, m_quoteGroups, m_currentProjects;
    QVariantMap m_marketBreadth;
    // Ranked once per rebuild, for the highlights: the metrics far off their
    // usual and the big movers, strongest first.
    QVariantList m_anomalies, m_movers;

    // The last value seen per quote ("q:SYM") and metric ("m:key"), across
    // rebuilds: QML animates a change from changedMs without needing its
    // delegate to survive the rebuild.
    struct Seen
    {
        double value = 0;
        qint64 changedMs = 0;
        bool up = true;
    };
    QHash<QString, Seen> m_seen;
};
