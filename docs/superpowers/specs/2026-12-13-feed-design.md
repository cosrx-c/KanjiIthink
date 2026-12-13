# Revision 11 — the feed: TikTok's loop, for kanji

Approved by the owner on 2026-12-13 ("Go") after the proposal in chat. Items
marked *(builder's call)* were filled in while writing this up; everything
else was in the approved proposal.

## Intent

Sumi already borrows the short-video feed's gestures (swipe up, double-tap
heart, hold) but not its loop. You open onto Today, press Review, work through
a fixed deck (0/12) that ends with "Reviewed · Done", then "All done" until the
next review. Every card looks the same and every card is a test you grade
yourself.

The aim is that you open Sumi the way you open TikTok — many times a day,
without deciding to study — and those minutes add up to far more Japanese than
one daily review. Kanji stays at the centre (option A): every reel is about a
kanji — meeting it, recalling it, hearing it in a word, a sentence or a story.

## Goals

- Open straight into content: no front door, no Review button.
- Every swipe can bring something different (variable reward): seven kinds of
  reel, each with its own colour and motion.
- The feed never ends, and scrolling longer can never damage the schedule.
- The feed adapts to what you linger on, replay, save or flick past.
- Every reel leads somewhere deeper (the kanji's page, the whole text).

## Non-goals

- Words, phrases and grammar as review items of their own (option B; later, via
  content packs).
- New content. The 64 kanji, 194 words, 64 sentences, 37 part breakdowns, 11
  look-alike sets and 5 texts are the fuel. A heavy scroller will see repeats
  within days; more kanji is the next step, not this one.
- Accounts, other people, sharing, counts of likes.

## Anti-goals (a failure even if it works)

- Scrolling inflates or corrupts the FSRS schedule (passive swiping graded as
  "knew it" outside the day's due work).
- Streaks, points, hearts/lives, leaderboards, loss-framed nudges.
- A row of buttons down the side of the reel (revision 4: "the buttons need to
  go").
- Breaking what revisions 5–10 settled: the gesture map, `GestureSurface` as
  the one touch surface, the ink/paper/wash/glass language, Doherty (settle
  ≤ 0.4 s, never wait on an animation), frequency of use (frequent = plain).

## Constraints

- One file: `Sumi.swiftpm/Sources/ContentView.swift`. iOS 17 target, Swift 5
  mode, no macros; iOS 18/26 APIs behind `#if compiler(>=6.0/6.2)` +
  `#available`.
- CI is the only compiler. Iterate on `try/rev11`, read the simulator pictures,
  then squash-merge into `main` in the same session; bump
  `BuildInfo.revision` to 11.
- Showcase scenes drive the pictures; every new reel kind needs a scene and a
  `shoot` line.

## Approaches considered

1. **Feed-first (picked).** The Today tab's root becomes the endless feed;
   Kanji and Read stay as places; the study cover remains only for finite
   "Watch" feeds launched from a kanji or from Saved. Matches the magic: the
   first frame is content.
2. **Endless session behind the old front door.** Keep Today with its deck and
   button; Review opens a cover that never ends. Less churn, but keeps the
   decision point TikTok removes.
3. **A fourth place, "Feed", beside Today.** Two homes, and the old one would
   still be where people land.

How it is built: extend the existing machinery rather than write a parallel
one. `StudyItem` gains new kinds; `SessionModel` gains a `.feed` mode that
refills itself from a `FeedPlanner`; `ReelsFeed` becomes a full-bleed pager;
`ReelPage` draws every kind. *(builder's call)*

## The design

### Opening

- The Today tab's root is `FeedView`: a full-bleed vertical pager. No greeting
  screen, no deck, no Review button. The tab keeps its name and symbol
  *(builder's call: "For you" would appear twice, since the feed's own switch
  says it)*.
- On the first reel of each day a one-line greeting floats under the top row —
  "おはよう · 12 to review · 3 new" — and fades after a few seconds or the first
  swipe.
- Top row over every reel: the For you · Saved switch (the existing
  `SlidePill`, compact; hidden while nothing is saved) in the middle, the day's
  ring (`DaySeal`) on the right, the combo chip on the left once a run reaches
  three.
- The floating bar stays. After the first swipe it steps back to its two
  circles (existing compact mode); tapping the circle brings the places back.
- Reels fill the screen edge to edge. The paper-card frame and the stacked deck
  go: the reel being read lifts away and the next one is already beneath it,
  scaled down a little, and grows to full size as it is uncovered *(builder's
  call: keeps the "sheets" depth language with full bleed)*.

### The seven kinds

Each has its own wash (new `Wash.reel(_)` tones from the traditional palette:
blue, cherry, pale green, wisteria, eggshell, aqua, amber) and a caption block
bottom-left — the kind, one quiet line saying why the reel is here, and (once
nothing would be given away) a chip with the kanji and its meaning that opens
its page.

| Kind | What you see and do | Graded? |
|---|---|---|
| **Meet** (new kanji) | The kanji writes itself and is spoken; meaning, readings, parts, hook, words, sentence. Double-tap: "I already know this". | It's a page |
| **Remember** (due review) | Today's card: tap reveal, swipe up = knew it, → forgot, double-tap easy, hold strokes. | Yes |
| **Quick pick** | Tap one of three: the meaning of a kanji; the kanji for a meaning; the word you heard; which look-alike means X (with the tip after); a story's question. | Only as a new kanji's first check |
| **Guess** | 人 + 木 = ? … after a beat (or a tap) the parts give way to the kanji writing itself: 休, rest. Also for kanji coming up next (pretesting). | No |
| **Say it** | A word or a sentence spoken aloud; the English arrives a beat later. Tap to hear again. | No |
| **Story** | Each text becomes a mini-series, one line per reel ("Part 2 of 6"), spoken, English a beat later; the next part turns up a few reels later; its question follows the last line. | No |
| **Moments** | Rare: the day's work done (hanko pressed, the ring closes), a new best run, a milestone of kanji known, "you can now read 75% of 日記". | No |

### The day's work and the endless rest

- The planner keeps the feed five reels ahead and builds it one reel at a time.
- **Work first.** Due reviews (most at risk first) come two or three at a time
  — the count varies, so the rhythm itself is unpredictable — with one lighter
  reel between runs. Reviews always come before new kanji.
- **New kanji, one at a time, at your pace.** When nothing is due and the day's
  pace (`newPerDay`) isn't used up, the next kanji in study order gets a Meet
  reel; its meaning is checked by a graded Quick pick two reels later and its
  reading by a graded Remember card about five reels later (expanding
  retrieval, as the lesson weave did). At most two new kanji are in flight.
- A miss comes back three to six reels later, preceded by its sentence (as
  now).
- **Day done.** When nothing graded is left — nothing due, nothing left to
  learn today, nothing graded queued — the next reel is the day's Moment: the
  hanko, what the day held, "From here on, everything is extra." Once per day.
- **The endless rest is ungraded.** Light reels never call `Store.record`.
  Practice recall reels are labelled "Practice", not "Remember". Learning cards
  that fall due later in the day (the 4-hour check) are woven back in as work.

### How it learns you

- Every light reel's kind has a taste weight (0.5–1.8, saved). Flicked past in
  under 0.8 s: down a little. Lingered on (4 s+), replayed, held, saved or
  double-tapped: up. Weights shift the mix; they never remove a kind.
- Which kanji a light reel is about is weighted by need: lower recall,
  past lapses, still learning, saved — and not one of the last four shown. Never
  the same kanji twice in a row, never the same kind three times in a row.
- The caption's reason line says why: "Due today", "Missed earlier — once
  more", "New kanji · 3 of 10 today", "Check · met a moment ago", "Saved",
  "Last seen 3 days ago", "Coming up", "Part 2 of 6".

### Digging deeper

- The caption chip opens the kanji's page (pushed on the Today stack; back
  returns to the same reel). On a story reel it opens the whole text.
- The kanji page's "Practice" becomes **Watch**: a finite feed of every reel
  about that kanji, in the existing cover (✕, progress line, recap).
- **Saved** is a second feed at the top, like Following: endless, ungraded,
  only saved kanji. Library's "Practice saved" becomes "Watch saved" and opens
  it.

### What stays

The gesture map (tap, ↑ next, ↓ back with undo, → forgot, ← save, double-tap
heart, hold strokes + sound; pinch and ✕ close only in the Watch cover), FSRS
and its learning steps, Kanji and Read, the menu, the ink/paper/wash/glass
look, haptics and speech etiquette (automatic speech is ambient and honours the
silent switch), keyboard keys and VoiceOver actions for everything (plus 1–4 to
answer a pick), Reduce Motion crossfades. No streaks, points or side rail.

## Builder's calls, in one place

- Tab keeps "Today"; the feed's own switch says "For you".
- Full-bleed sheets: the next reel waits beneath, scaled to 0.94 and dimmed,
  and grows as the current one lifts; corners round only while moving.
- The Quick pick for a new kanji's meaning is graded (recognition with
  look-alike lures, as a first check); every other pick is ungraded.
- Combo counts graded first-try answers and correct picks; a wrong pick or a
  miss resets it quietly.
- Saved mark on a reel: a small swinging ribbon in the caption row (the top
  edge now belongs to the status bar and the top row).
- The ring's progress counts lessons only while there is something left to
  learn (fixes a ring that could never close once the library was learned).
- Pull-down on the very first reel of the home feed rubber-bands (no refresh);
  pinch does nothing there.
- Old Showcase scenes for Today/study/lesson give way to `feed-…` scenes, one
  per kind.

## What's left to the builder

Exact copy, spacing, the seven wash palettes, lure selection, the taste and
need constants, and how the planner state is snapshotted for undo.
