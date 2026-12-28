# Display layouts: one grammar, every panel

The McFly display runs on four kinds of panel. They are four settings of one
design, not four designs: the same homeOS language (the nav with its gliding
glass pill, surfaces on the warm time-of-day canvas or on black, one
GradientTile, glass controls, cross-fading pages, 64 px targets, no hover)
bent, never broken, to the room it has. `layout-manifest.json` is the same
spec as data.

## The rules

What keeps a page calm, on every panel. A new page or a new feed follows
them before it follows anything else here.

1. **One main thing a screen**, and at most three that support it. The rest is
   one tap away: a list opens its item as a page, a tile opens its list.
2. **A fact is told once.** A count shows in one place, a title is not
   repeated inside what it opens.
3. **Rows, not boxes.** A list is rows straight on the page with a hairline
   between them (`RowList`, `ListRow`). A surface is for one short group
   (what needs you, the glances) or for a tile of the one bento (Boards, More).
4. **Nothing smaller than `fontXs`**, no capitals, no spaced letters. A quiet
   label is `SectionLabel`: small, muted, in sentence case.
5. **Names, questions and errors wrap; they are never cut.** Only a second
   line may end in "…", and then a tap shows all of it.
6. **Colour means something**: red blocked, down or in conflict; green up;
   amber paused or a warning; the accent for what is chosen or the one main
   action. At most one soft highlight a view.
7. **No dead control.** One that can't work now isn't there, or says why.
8. **Empty says what will appear and how to get it**, in two lines and one
   code to scan.

## Two axes

Both come out of one measurement of the window, in `Main.qml`:

- **Tier** (the frame): where the nav goes, how many columns the page has,
  whether a detail stands beside its list or is a page of its own.
  Decided by orientation and width.
- **Scale** (the size): type, radius, padding. Decided by the shorter side of
  the window, because that is what limits how big type can be. Wide sets its
  type a step larger still: it is read from further off.

```
tier  = portrait ? tall : width < 1000 ? mini : width < 1600 ? compact : wide
scale = shortSide < 600 ? s : m
```

`Theme.compact` is `tier !== "wide"`, so a `Theme.compact ? a : b` binding
holds at Compact, Mini and Tall.

## Tiers

| | Wide | Compact | Mini | Tall |
|---|---|---|---|---|
| Rule | landscape, width ≥ 1600 | landscape, 1000 ≤ width < 1600 | landscape, width < 1000 | portrait (height > width) |
| Panels | 1920×1080 TV or monitor; 4K at scale 2; the 10.1" at scale 1 | the 10.1" 1920×1200 at `QT_SCALE_FACTOR=1.5` → 1280×800 (primary) | the 7" Touch Display, 800×480 | the Touch Display 2, 720×1280 |
| Scale | m, a step larger | m | s | m (s below 600 wide) |
| Nav | rail 144 wide | rail 120 wide | bar 76 tall | bar 84 tall |
| Page margin / spacing | 56 / 32 | 40 / 24 | 16 / 12 | 24 / 20 |
| Page area | 1664×968 | 1080×720 | 768×372 | 672×1148 |
| A detail (`MasterDetail`) | beside its list | a page, with a back arrow | a page | a page |
| Rows at least | 100 | 88 | 68 | 88 |
| Pictures | yes | yes | no | yes |
| Home | fits the screen | fits the screen | fits the screen, without the ask and the glances (the bar and More have them) | scrolls |

Settings' rows are 16 less, never under a touch target: there are more of them
to look down.

`Theme.paned` is Wide and Compact: the tiers with a rail. A detail stands
beside its list on Wide alone (`MasterDetail.paned`): at Compact the two
halves were each too tight to read from across the room.

## Scale

| token | s | m | Wide |
|---|---|---|---|
| fontXs / Sm / Md / Lg / Xl | 14 / 16 / 20 / 26 / 36 | 18 / 21 / 26 / 36 / 48 | 20 / 24 / 30 / 42 / 56 |
| fontHuge (saver clocks) / fontClock (Home) | 64 / 104 | 88 / 140 | 112 / 196 |
| radius / radiusSm | 24 / 16 | 28 / 18 | 28 / 18 |
| touchTarget | 64 | 64 | 64 |
| readWidth (text to read) | 760 | 760 | 860 |

A page's title is `fontLg`, a row's `fontMd` less 2, the line under it
`fontSm`. The touch target never drops, so Mini shows fewer things rather
than smaller ones.

Type of 96 and up (clocks, a board's headline number, the pairing code) sets
`renderTypeQuality: Text.VeryHighRenderTypeQuality`. Without it Qt enlarges
the shape it keeps for small type, and corners and curves come out rough.

## Collapse rules, in the order every region follows

1. **Shrink**: fewer rows, then the type of the smaller scale.
2. **Stack**: at Tall a page's regions go top to bottom in their
   left-to-right order inside one `FocusFlickable`.
3. **Push**: below Wide a detail is a page over its list with a back arrow in
   the header. `MasterDetail.qml` does it for every screen.
4. **Drop**: at Mini (and the ask at Tall) a region leaves, and the rule says
   where its content still is (the bar's Ask instead of Home's ask; More
   instead of Home's glances).

## Navigation

Five places, in this order on every panel: **Home, Calendar, Messages, Ask,
More**. More (`MoreScreen.qml`) is a tile each for the pages that aren't among
them (Briefs, Markets, News, Projects, Boards, Games) with the one line that
says whether to open it, and the two things done to the display itself,
Settings and Sleep. It stays lit while one of its pages is up. Every page has
one place only (`everyPageHasOnePlace` in `tests/tst_screens.cpp`).

`NavRail.qml` has one model and two shapes: a rail, or with `horizontal` a
bar. Either way the five slots share its length, an icon over its word in
each, always both, and a slot takes taps across all of it. Messages carries
its unread count and Home the questions waiting for an answer; neither shows
on the place you are at. While an answer is on its way and the assistant is
shut, a ring turns round Ask.

The page indexes are fixed (`Main.qml`): Home 0, Briefs 1, Markets 2, News 3,
Projects 4, Boards 5, Calendar 6, Games 7, Messages 8, More 9. The store's
rows carry them as their `target`.

The controls are glass (`Lens.qml`, drawn by `shaders/lens.frag`; what they
share is `Glass.qml`). The nav's pill is clear glass that gathers the aura.
Everything chosen is the same "active" glass under `Glass.ink`: the segment
thumb, the chosen chip, the lit place. A PillButton left as it is is the
primary action in `Glass.primary`; everything else is its own fill, lit like
glass. Without shaders each is a plain rounded rect, the active ones in
`Theme.accentSoft`.

## The kit

Every page is made of these (`qml/components`), so they line up:

- `ScreenHeader`: the first row: the title, a quiet line under it, a back arrow
  on a pushed page, the page's controls at the right. At Mini and Tall the
  controls move to a row of their own when the title needs the width, so a
  title is never cut.
- `ChipRow` under it: filters. Not there with only one choice.
  `SegmentedControl` in the header: two or three views of the same thing.
- `RowList` with `ListRow`s: the list. A title that wraps, a line under it, one
  thing at the right. The list reaches past the margins so a pressed row's
  plate does too, and its words keep to them.
- `MasterDetail`: a list and what it opens. `PushedPage`: a page laid over
  another, which `MasterDetail`, News and Boards all use.
- `NoticeCard`: whatever floats over a page (a question, a reminder, a
  message). In the dark it is a step lighter than the cards it covers.
- `NextCard`, `NeedsList`, `Glances`, `AskPill`: Home's four parts. Every layout
  has the first two.
- `EmptyState` and `QrPanel`: nothing here yet, and the code that sets it up.
  Behind "On your phone", a page's code shows when asked for.

## Layers

Bottom to top (`Main.qml`): the nav and the pages; `AssistantPanel` over the
pages; the question sheet and the banner (2); Controls popups in the overlay
(Settings); the keyboard (2), the toast and the undo (3), the screen saver
(4), QuickAnswer and the reminder and message cards (5), the sleep cover (6).
At bar tiers the toast and QuickAnswer sit above the bar. Where the foot of the
window is taken (the assistant, Messages, the voice card) the toast and the
undo go to the top. A question's card stands clear of the undo's place at the
foot, so the next question's answers are never under it, and what has just come
up takes no tap for 0.6 s: a double tap can't answer it unread.

**What lies on top keeps its taps.** A row's `TapHandler` only watches a press,
so a tap on a row of an overlay would open the row under it too. An overlay
with rows on it (`PushedPage`, the Settings sheet) or a handler of its own (the
undo) therefore has one more on its background that claims the press:
`TapHandler { gesturePolicy: TapHandler.WithinBounds }`. One without, like
`NoticeCard`, does with a `MouseArea` (`tapsStopAtWhatIsOnTop` in
`tests/tst_screens.cpp`).

## Screens

What each has on it, on the 10.1" panel first: that is the one to design for.
The other three are the same page with the changes listed. "Row" is a
`ListRow`; "page" is one pushed over the list with a back arrow (on Wide, the
pane beside it).

| screen | On it, at Compact | Elsewhere |
|---|---|---|
| Home, *Today* | Left: the date and the clock, what needs you (questions, then trouble), the ask. Right: what's next on the gradient tile, a ring emptying in its last hour or a bar filling while it's on, then the rest as rows and "5 more today, 7 tomorrow". Along the bottom a line each from the newest brief, the markets and the news. With nothing waiting the clock grows | Mini: no ask and no glances. Tall: one column, without the ask, scrolling when it has to |
| Home, *Bento* | Six equal places: the time, what's next, what needs you (the list, as on the other two), the brief, the markets, the lead story. A tile keeps its place when it's empty | Tall: 2 × 3 |
| Home, *Assistant* | A dark card on the voice glow: what matters now in a few words, the questions to ask next, the mic. Beside it what's next and what needs you | Mini: the card alone, with a waiting question as its one chip. Tall: the card over the rest, one question on it |
| Calendar | The day, named; List or Hours; seven day buttons and Later. A row per event with what it overlaps (one of several days is on each: All day, and Until on its last), then the day's reminders and to-dos | Hours is a taller grid on Wide and Tall |
| Messages | The thread and its box; beside them who's writing and the quick messages as buttons. Away: the whole window, a header counting down over the thread | Mini: a row each for the names and the quick messages. Tall: both under the thread |
| Ask | "What do you want to know?", four questions, the mic, the field. Two questions while typing. Then the conversation | Mini: the mic is beside the field. Tall: the questions in one column |
| More | A tile for every other page with the line that says whether to open it, then Settings and Sleep, 4 × 2 | Mini: no title. Tall: 2 × 4 |
| Briefs | The latest on a surface with its first lines; the earlier ones a row each under their day → page | Wide: rows \| the one read |
| Markets | Holdings, Watchlist, Metrics. What the holdings are worth; a row per symbol with its line, price and what the agent says to watch → page: the day large, the holding, signals, notes, low to high | Mini: no lines in the rows. Wide: rows \| the symbol |
| News | The lead story on a surface, its picture beside the words; the rest a row each under their section → page. The other reports are a page of their own | Mini: no pictures. Tall: the picture over the words |
| Projects | Opens on Now (blocked and lately changed); a chip per status has the rest. A row says the one thing that matters → page: the stage or the progress, what's next, updates | Wide: rows \| the project |
| Boards | One board at a time, a bento of 4: a tile is a name and one number, word or line. The health strip has what's worst first. A list or note too long for its tile → page | Wide: a bento of 6. Mini and Tall: of 2, without the large first tile |
| Games | A picture each with its name and players, 3 across → the whole window, over the nav, with × and how to play | Wide: 4 across. Tall: 2 |
| Settings | A sheet of 960 with six tabs, rows in groups; more than two choices open a page inside it, and a look (home screen, screen saver, backdrop, weather) is picked from pictures of each, 3 across, drawn by `scripts/previews.sh` | Wide: 1200. Mini and Tall: the whole window |
| Setup | One step at a time on a glass card: join the Wi-Fi, then the code as wide as the card with one QR under it | Tall: the steps' parts in one column |
| Voice card | A quiet line for the state, the words or the answer large, Open chat and Stop | 960 wide on Wide, else 820 or the page |

The savers say less, larger. All drift a few pixels a minute, keep their words
in `fontXs` or more and wrap a name rather than cut it.

| saver | On it | Elsewhere |
|---|---|---|
| Ambient | Clock 168, the date, what's next and then; 3 cards | Wide: 200, 4 cards. Tall: 150, 2 × 2. Mini: 104, 2 cards, no "then" |
| Clock | Clock, date, latest brief, 5 symbols | Mini: 3 symbols |
| Headlines | One story at a time, headline 54, clock 96 | Wide: 64. Tall: 44. Mini: 36, no takeaway |
| Poster | A clock as wide as the page, what's next | |
| Split | Clock \| one card, turning every 30 s | Tall: clock over the card |
| Day line | Clock over the day as a ribbon, its names above and below it | |
| Bento | 4 columns of tiles, the clock 2 × 2 | Tall: 2 columns |
| Dial | The next twelve hours as arcs, 5 events named beside it | Tall and Mini: 3 events |
| Ticker | Clock, over a band 84 tall rolling 30 px a second | Mini: 56 |

### Home at Compact (1080 × 720)

```
+-------+--------------------------------------------------+
|       | Thursday, October 15       [ Up next        (40)]|
| Home  | 2:20                      [ Creative review min ]|
|       |                             3:30  Pulse review   |
| Cal.  | Needs you                  --------------------- |
|       | [ The batch is over …   ]   4:00  1:1 with Sam   |
| Msgs  | [ Ops asks     (Answer) ]  --------------------- |
|       | [ Onyx is blocked    × ]   5 today, 7 tomorrow > |
| Ask   | [ * Ask McFly       (mic)]                       |
|       |                                                  |
| More  | [ Brief      | Your holdings  | News            ]|
+-------+--------------------------------------------------+
```

### Home at Mini (768 × 372) and Tall (672 × 1148)

```
+------------------------------------------+   +----------------------+
| Thu, October 15     [ Up next       (40)]|   | Thursday, October 15 |
| 2:20                [ Creative review   ]|   | 2:20                 |
| Needs you             3:30 Pulse review  |   | Needs you            |
| [ The batch is over ] ------------------ |   | [ The batch is …   ] |
| [ Ops asks (Answer) ] 4:00 1:1 with Sam  |   | [ Onyx is blocked  ] |
| [ Onyx is blocked  ×] 12 more today    > |   | [ Up next     (40) ] |
+------------------------------------------+   |   3:30 Pulse review  |
| Home |Calendar|Messages| Ask  |   More   |   |   13 more today    > |
+------------------------------------------+   | [ Brief            ] |
                                               | [ Your holdings    ] |
                                               | [ News             ] |
                                               +----------------------+
                                               |Home|Cal.|Msgs|Ask|More|
                                               +----------------------+
```

## Motion

One grammar for movement, the same on every panel (`Theme.qml` tokens):

- **Arriving.** A screen's contents settle in each time it is picked
  (`Reveal.qml`, `Theme.revealDuration`, 600 ms; the screen's `isCurrent`,
  so closing the assistant panel over it plays nothing): each region or row fades
  up 14 px over `Theme.enter`, a beat after the one before, the seventh and
  later together, so everything is in place well inside a second. Rows a
  sync makes again (every minute) bind to the same value and are simply
  there: nothing arrives from a delegate's `onCompleted`. Rings sweep in and
  lines draw on (a clip) with it.
- **Moving.** Things that change place glide (`Theme.glide`, 480 ms,
  `Theme.standard`): the nav's pill, a board's tiles when the board or the
  tier changes. A value this display saw change in the last 3 s (`changedMs`)
  slides in from the way it moved.
- **Breathing.** The only loops on a page: Home's Up next tile drifts, a status
  that is down breathes (`Theme.breath`, 2.2 s each way), and the nav's Ask
  turns a ring while an answer is on its way and the assistant is shut. Nothing
  blinks.
- **Gating.** Loops run only while their screen is shown and the screen is
  not idle, and everything (arrivals included) is off with Settings →
  Animated tiles and glows. Every slow loop (a status's breath, Setup's drift
  and its dots waiting for a code) keeps the ambient clock (`MotionClock`,
  `Theme.motionFps`): an Animator steps on every frame the panel draws, 60 a
  second for a drift of a pixel a second, so a screen nobody is touching would
  never let the render loop sleep. Animators (opacity, scale, rotation) are for
  motion that ends (arrivals, glides) and for what moves only while an answer
  is on its way (the Ask ring); never `Layout.*` or a font size. A stopped loop
  leaves nothing half-way: its halo is hidden, not frozen.
- **Software.** Without a GPU (the fallback, and the offscreen pictures in
  `screenshots.sh`) there are no arrivals or sweeps: the pages are simply
  there. Qt's software renderer also draws a Shape (a ring, a line) past a
  scrolling view's clip, so a tile cut by the bottom edge can show its ring
  over the nav bar in those pictures; the GPU clips it.

## Common behaviour

- **Empty**: `EmptyState`, centred in the region: an icon, a line, where the
  feed comes from and a code to scan for the mcfly.bot page that sets it up
  (`/bots`, `/agents`, `/calendars`, `/memory`). A new account sees these
  everywhere, so they say what to do. Home's empty day has a chip for each of
  the three ways to fill it, one code at a time.
- **Codes**: a page's own code (a story, a project's link) is behind
  "On your phone", not on the page.
- **Offline**: nothing blanks; the last rows stay, and "Offline" shows at the
  foot of the rail or, with a bar, in the top right corner; in away mode the
  header says it.
- **Overflow**: lists scroll, fading at an edge with more behind it; names
  wrap; a second line may elide; only a `ChipRow` scrolls sideways.
- **Idle**: `Device.idle` closes every pushed detail, the sheet, the keyboard
  and the assistant, then goes Home, so a device never wakes into a stale
  page.

## Checking it

```bash
display/scripts/screenshots.sh build/shots --no-build
```

shoots every screen at 1280×800, 1920×1080, 800×480 and 720×1280 from the
demo data. `--busy` fills it as a real account does
(`display/scripts/busy_feed.py`), which is where crowding shows. The review
criteria are the rules above: one main thing, nothing cut off, nothing under
`fontXs`, no target under 64 px, no sideways scrolling but chips.
