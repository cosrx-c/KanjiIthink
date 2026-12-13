# Sumi 墨 — kanji, one card at a time

A native SwiftUI kanji trainer for iPhone and iPad, from JLPT N5 to N1 and
beyond. Built in Swift Playgrounds and synced through GitHub.

*"Sumi" (墨, ink) is a working name — rename it in Swift Playgrounds' app
settings.*

## Design: munkens mat, moving like a feed

*Munkens mat* — the monk's meal — serves only what nourishes. Every screen
offers one thing to do; everything else happens out of sight. Study has no
buttons at all: the page is the control, and it moves the way people
already move through short-video feeds.

**The feed.** Sumi opens straight into a reel — no front door, no Review
button — and the feed never ends. Seven kinds of reel take turns, each in
its own light: **Meet** (a new kanji writes itself and is spoken),
**Remember** (a due review), **Quick pick** (tap one of three: a meaning, a
kanji, a word you heard, which look-alike is which), **Guess** (人 + 木 = ?
… a beat … 休), **Say it** (a word or a sentence, spoken; the English a beat
later), **Story** (each text as a mini-series, one line per reel) and rare
**Moments** (the day's seal, a best run, a text you can now read). The
day's reviews and new kanji come first, two or three at a time between
lighter reels; once they're done the seal is pressed and everything after
it is extra — never graded, so scrolling longer can't disturb the schedule.
The mix leans toward the kinds you linger on, replay or save and away from
the ones you flick past, and its kanji lean toward the ones you hold least
well. Tap the kanji under a reel for its page; Watch on that page plays
every reel about it; Saved is a second feed at the top, like Following.

**Three places, one bar.** **Today**, **Kanji**, **Read** — always
visible, always labelled, in a single glass bar that floats in the thumb's
reach and holds only what the moment needs. At the top of a place it is
the three places and the menu. Scroll down to read and it steps back to
two small circles; scroll up and it returns. Open a kanji and the places
fold into one circle while that kanji's own controls unfold beside it —
Save, Write, Practice; open a text and they are Listen, Furigana, English.
On Today it steps back to two small circles once you start scrolling.
Today is the feed; Kanji is the library (all, or only what you've saved);
Read holds the short texts, the most readable first.

**The menu.** The three-stroke button at the end of the bar — which is
also the kanji 三 — opens a sheet at half height with what is worth
changing mid-session (appearance, furigana, typeface, sound) and pulls up
into the rest: pace, reminders, your data, how Sumi works. On iOS 26 it is
Liquid Glass and grows out of its button.

**The feed: full-bleed reels, no buttons on them**

Each reel fills the screen. Drag up and it lifts away like a sheet, and the
next one, already waiting beneath it, grows to fill the screen; drag down
and the previous reel drops back over it. A new kanji gets a reel of its
own, and you're asked about it two reels later (a quick pick), then again a
few reels after that (its reading), with other reels in between — so the
first recall comes while it's fresh and the gaps grow.

| Gesture | Action | Borrowed from |
|---|---|---|
| Tap | Reveal the answer (tap again: hear it); on a quick pick, answer | Tap to play |
| Swipe ↑ | Next — counts as "knew it" unless marked | Next reel |
| Swipe ↓ | Previous reel, its answer undone (in a Watch, on the first reel: close) | Previous reel; pulling a photo down to close it |
| ✕ | Close a Watch (pinching works too) | Every full-screen view on iOS |
| Swipe → | Forgot | Mail-style swipe action |
| Swipe ← | Save for later | Mail-style swipe action |
| Double-tap | Easy — a heart pops (on a new kanji: "I already know this"; anywhere else, a like the feed learns from) | Liking a post |
| Hold | Stroke order and sound together, a soft tap on every stroke | Pressing a Live Photo |
| Pinch | Close | Pinching a photo closed |

Touch is recognized by UIKit's gesture recognizers, so a tap is never
swallowed by a swipe and a hold is never cut short by a tap; a swipe locks
to its direction only after the finger has clearly chosen one. Swiping up
on a hidden answer reveals it as the card moves, so you always see what
you're confirming. Swiping sideways uncovers the action behind the card —
a vermilion Forgot panel or an indigo Save panel, as in Mail — and a tick
marks the point where letting go commits. A saved card wears a bookmark
ribbon on its top edge; a marked card carries a small Forgot or Easy badge.
The first five cards each teach one gesture in a single line of text, then
the hints are gone for good. A ✕ closes the session; so do pinching and
pulling the first card down. Hardware keys (Space, Return, ↑ ↓ ← →, E, P,
Esc) and VoiceOver actions cover every gesture.

**The look: ink, light and water**

Every screen is a sheet of washi with a wash of soft colour behind it;
whatever is alive is written in ink; whatever floats is glass.

- *Paper:* warm off-white by day, true black by night. Every surface is a
  step on one ladder of light — the page, a sheet lying on it, a well
  pressed into it — told apart by lightness, never by a border. Sheets
  catch light along their top edge and cast two warm shadows; wells hold
  a soft inner shadow; the page is faintly vignetted.
- *Colour:* behind everything a wash of pastel drifts like pigment in
  water (a mesh gradient on iOS 18) — tints from the traditional palette,
  thinned with paper until ink always reads on them. It means one of two
  things: the time (Today follows the hour — dawn, day, dusk, night;
  study gathers a cool light; a finished day settles into amber) or the
  level a kanji or text belongs to (N5 pale blue, N4 pale green, N3
  eggshell, N2 cherry, N1 wisteria). A change of colour is a ramp of a
  second or two, never a cut. Text and controls stay ink and one indigo.
- *Line:* the app is about writing, so its lines are drawn. The top card
  on Today and the glyph on a kanji's page are written as you arrive;
  every section's rule draws itself as it scrolls into view; a level's
  rule is also its progress; rings draw round; the session's progress is
  a line of ink with a wet tip; the forgetting curve in *How Sumi works*
  is drawn by the scroll itself. A kanji's page has a stroke-order strip
  (筆順), its sections are numbered 一 二 三, and the day's ring carries
  the day's own kanji — 日 月 火 水 木 金 土 (tap it to hear the day).
- *Transitions:* a tile opens into its kanji and a row into its text, and
  each folds back where it came from (iOS 18 and later). Holding a tile
  lifts a glance at the kanji out of it.
- *Depth:* the deck on Today and the glyph on a kanji page lean a few
  degrees as you move the phone and a sheen slides across them; a soft
  light follows your finger. On iPad, the pointer lifts and highlights
  what it's over. Study cards stay still, so nothing moves under the
  character you're reading.
- *Type:* San Francisco for text, New York (Apple's serif) for a few
  display lines, SF Rounded for numbers, Hiragino for Japanese. Everything
  scales with Dynamic Type and keeps at least 4.5:1 contrast.
- *Story:* onboarding is four pages you swipe up through: the 墨 mark writes
  itself, a forgetting curve draws as its page arrives, the gestures
  arrive one by one, and you set your daily pace on a 3D number wheel —
  while the light moves through a day, dawn to night.
- *One switch:* every either-or — All or Saved, Automatic, Light or Dark,
  when to show furigana — is the same small sliding switch: a well with a
  sheet of paper for a thumb.

**Built to feel like it belongs on iOS**

- *Motion:* springs that start from where things are and inherit the
  finger's velocity, so a flick carries straight into the page turn;
  momentum is projected the way scroll views decelerate; edges resist with
  Apple's rubber-band curve. Everything that answers a touch settles within
  0.4 s, and nothing waits for an animation: a finger that lands while a
  card is still flying away takes hold of the next one, so you can flick
  through a review as fast as you read. What happens often moves plainly;
  the rare moments are allowed more — the heart pops where you tapped and
  lands with a squash, a saved bookmark flies along a curve into its
  ribbon, which swings as it lands, the hanko is pressed rather than faded
  in, and the bar's highlight stretches like a drop of water as it moves.
  Reduce Motion turns all of it into crossfades.
- *Spatial continuity:* the session rises from Home on the same swipe up
  that starts it; the cover is clear, so pulling the first page down or
  pinching shows Home underneath; the recap and the onboarding lift away
  like the Lock Screen.
- *Haptics (Core Haptics):* a soft tap per stroke in time with the drawing,
  a rising double pop for the heart, two dull knocks for Forgot, a crisp
  click for Save, a selection tick at commit points, a barely-there detent
  as each page lands. Each one fires on the same frame as its visual, and
  all of them can be switched off.
- *Sound:* the best Japanese voice installed (Premium, then Enhanced), or
  the one you pick in Settings. Automatic speech follows the Ring/Silent
  switch and mixes with your music; anything you ask for (tap, hold)
  plays and briefly ducks it.
- *Materials:* Liquid Glass (iOS 26) for the floating layer only — the
  bar, the menu, the ✕ and the pill buttons, the one primary action
  tinted indigo — never for content. Before iOS 26 the bar is frosted
  glass with a lit rim and the prominent button is lit from above and
  blooms softly onto the page. Bloom appears only where something is
  alive (the day's ring as it closes, the prominent button, wet ink) so
  it still means something.

**Light gamification, no anxiety.** The day's seal — a ring round the
day's kanji at the top of the feed — fills as the day's reviews and new
kanji are done: a goal to close, like the Activity rings, never a streak to
lose. The ring closing, and the Moment that presses the hanko just after,
are the day's one celebration; the feed carries on, ungraded, for as long
as you like. A combo chip (×3, ×4…) counts first-try answers and correct
picks and quietly resets on a miss; milestones (5, 10, 20…) make it leap
and flash, and beating your best run is a Moment of its own. In the
library, the kanji you'll learn next is the one tile marked NEXT. Saved
kanji form a second feed. There are no streaks, lives, points or
leaderboards.

**Screens**

| Screen | Contents |
|---|---|
| **Today** | The feed, edge to edge. Along the top: the run of first-try answers, For you · Saved, and the day's seal; the first reel of the day carries a one-line greeting (おはよう · 12 to review · 3 new). Each reel's caption says what kind it is and why it's here, and offers its kanji's page. When the day's work is done a Moment presses the hanko, and the feed carries on ungraded. |
| **Kanji** | The library: all kanji by level, or only the ones you've saved. Each level has its own pastel and a rule that is also its progress. A kanji you haven't started sits pressed into the paper; once started, its tile lies on top, and its ink deepens as you learn it — faint at first, full black once known. Search takes kanji, English, kana or romaji; hold a tile for a glance (and Watch it). The kanji your next lesson teaches is the one tile marked NEXT. Watch saved opens the Saved feed. |
| **Read** | Short texts with furigana only above kanji you haven't learned. The one to read next is set large with its opening line; the rest follow, each with a ring showing how much of it you can already read. Tap any word to look it up; Listen, Furigana and English are in the bar. |
| **Kanji page** | The glyph on a sheet of practice paper, written as you arrive (hold for strokes and sound, double-tap to save), then numbered sections: meaning and readings, a memory hook (or your own), a stroke-order strip, words and a sentence — tap any of them to hear it. Save, Strokes and Watch (every reel about this kanji) are in the bar. |
| **Menu** | Appearance, furigana, typeface, audio, voice, haptics; then pace, type readings, a daily reminder, import/export, how Sumi works, privacy, reset. |

**What happens behind it**

- **FSRS-6 scheduling** at a 90% recall target — intervals are never shown.
- **Pacing:** reviews always come before new kanji; after a long break,
  reviews arrive 50 at a time, most-at-risk first, and new lessons pause.
- **Order:** parts are taught before the kanji that contain them.
- **Two skills per kanji:** meaning, and the reading inside a real word
  (said in your head and checked by ear, or typed in kana/romaji with
  *Type readings*). Holding any card plays its stroke order.
- **Context cards:** right after a miss, an ungraded sentence shows the
  kanji at work while the correction is fresh; one also follows every
  tenth first-try success.
- **Mistakes are noticed for you:** typed near misses (small っ, long
  vowels, ゛ marks, a valid reading the word doesn't use) get a hint and a
  free retry; the type of slip is logged silently; the memory hook and
  look-alike tips appear only for new, relearning or repeatedly forgotten
  cards.
- **Adaptive furigana** shows readings only above kanji you haven't learned.
- **Audio** plays automatically on reveal but respects the Ring/Silent
  switch; a tap or hold plays even in silent mode.
- **Reminders** (opt-in, offered once after your first session) state the
  exact number of reviews waiting and keep the app badge accurate.

Stroke order data comes from [KanjiVG](https://kanjivg.tagaini.net)
(CC BY-SA 3.0) — see [content/KANJIVG-NOTICE.md](content/KANJIVG-NOTICE.md).

The research behind every decision is in [docs/RESEARCH.md](docs/RESEARCH.md).

## Project layout

```
Sumi.swiftpm/              ← the app. Open this folder in Swift Playgrounds or Xcode.
  Package.swift            app manifest (iOS 17+, iPhone + iPad)
  Sources/
    MyApp.swift            @main entry point — just WindowGroup { ContentView() }
    ContentView.swift      the whole app: design system, FSRS, store, all screens,
                           and the starter content embedded as JSON
content/core-n5.json       editable source of the starter content
docs/RESEARCH.md           pain points, learning science, UX and design-system rationale
docs/CONTENT_SCHEMA.md     how to write content packs for N4–N1
tools/                     validate and re-embed content (Python 3, optional)
```

Swift Playgrounds treats any folder ending in `.swiftpm` as an app project, so
`Sumi.swiftpm` opens directly — nothing to create or copy first. Docs and tools
live outside it so the project stays clean in Playgrounds.

`ContentView.swift` is self-contained: it owns its data store, so any App can
host it with `ContentView()`.

## Opening and building it

Requires Swift Playgrounds 4.4 or later on iPadOS 17+ (or a Mac with Swift
Playgrounds or Xcode 15+).

### On iPad, with GitHub sync (recommended)

[Working Copy](https://workingcopy.app) is a Git client whose repositories
appear in the Files app, so Swift Playgrounds can open the package in place
and every edit lands straight in the Git checkout.

1. In Working Copy, tap **+ → Clone repository** and enter
   `https://github.com/cosrx-c/KanjiIthink.git`.
2. Open Swift Playgrounds, tap **Locations** (or the folder icon) and choose
   **Working Copy → KanjiIthink → Sumi.swiftpm**. It opens as the app *Sumi*.
3. Press **▶︎** to build and run. First launch shows the onboarding.
4. **To sync:** edits made in Playgrounds show up as changes in Working Copy —
   commit and push there. Pull in Working Copy to bring in changes made
   elsewhere, then reopen the project.
5. **To check which version you have:** open the menu (三) and scroll to the
   bottom. It reads *Revision N · local build*; the revision should match
   the one on the [latest release](https://github.com/cosrx-c/KanjiIthink/releases/latest).
   If it's older after a pull, Swift Playgrounds is running a copy rather
   than the Working Copy folder: delete the project from Playgrounds' own
   list and open it again through **Locations → Working Copy** (step 2).

If Swift Playgrounds can't see the Working Copy location, use Working Copy's
*Link Repository to Directory* instead: link the repository to a folder in
iCloud Drive and open `Sumi.swiftpm` from there.

### On iPad, without Git (quick try)

1. In Safari, open the repository on GitHub and choose **Code → Download ZIP**.
2. In Files, tap the ZIP to unzip it, open the folder and tap
   **Sumi.swiftpm** — it opens in Swift Playgrounds.
3. Press **▶︎**. (Changes made this way aren't synced back to GitHub.)

### On a Mac

Clone the repository and double-click `Sumi.swiftpm` to open it in Swift
Playgrounds, or open it from Xcode (**File → Open**) and run it on a
simulator or device.

Notes:

- Swift Playgrounds rewrites `Package.swift` when you change the app's name,
  icon or color in its settings. Afterwards, check the target still says
  `path: "Sources"`.
- Signing in with an Apple ID in Playgrounds adds a `teamIdentifier` to
  `Package.swift`; commit that change.
- Change `bundleIdentifier` to your own reverse-domain ID before publishing.
- To rename the project, rename the folder (e.g. `KanjiIthink.swiftpm`) and the
  `name` fields in `Package.swift`; then update the path in
  `tools/embed_content.py`.

### On an iPhone, without a Mac

Swift Playgrounds can only run the app inside itself, on the iPad. To put
Sumi on an iPhone the build has to come out of Xcode, so the repository
builds itself on GitHub's macOS machines instead
([.github/workflows/ios.yml](.github/workflows/ios.yml)):

1. Every push to `main` that touches `Sumi.swiftpm` runs the **iOS build**
   workflow (or start one by hand under **Actions → iOS build → Run
   workflow**). It takes a few minutes.
2. When it's done, the build is published as the release called **latest**:
   <https://github.com/cosrx-c/KanjiIthink/releases/latest> — download
   `Sumi-unsigned.ipa` from there (no GitHub login needed). The same file
   is also attached to the run as an artifact. If the run failed, each
   compile error is listed on the run's page as an annotation, and the
   **build-log** artifact has the compiler's full output.
3. On a Windows PC, install [Sideloadly](https://sideloadly.io) and Apple's
   own iTunes (from apple.com, not the Microsoft Store build). Plug the
   iPhone in, open Sideloadly, drag the `.ipa` onto it, enter your Apple ID,
   and press **Start**. Sideloadly signs the app with your Apple ID and
   installs it.
4. On the iPhone: turn on **Settings → Privacy & Security → Developer
   Mode**, then trust your Apple ID under **Settings → General → VPN &
   Device Management**.
5. To check what's installed, open the menu (三) and scroll to the bottom:
   it reads *Revision N · build N · commit*, the same as the title and
   notes of the latest release. If it shows an older build, the file you
   dragged in was an old download — browsers save a second download as
   `Sumi-unsigned (1).ipa`, so delete old copies before downloading again.

With a free Apple ID the app expires after 7 days (install it again to
renew; progress is kept) and you can have three sideloaded apps at once. A
paid Apple Developer membership removes both limits and opens the door to
TestFlight. Private repositories get 2,000 free Actions minutes a month,
and macOS minutes count ten times over, so that's roughly 25–40 builds;
public repositories are unlimited.

### Looking at a change before it's published

A push to a branch named `try/…` (for example `try/new-home`) is compiled
the same way but **not** published. Instead the app is also run in an
iPhone simulator and each screen is photographed, in light and dark; the
pictures are attached to the run and to a prerelease called
[`try-screens`](https://github.com/cosrx-c/KanjiIthink/releases/tag/try-screens).
When they look right, merge the branch into `main` to publish; that build
removes the pictures again. **Nothing on a `try/…` branch reaches the
release, Working Copy's `main` or anyone's phone until it is merged.**

The app can be opened on a given screen with sample progress by setting
`SUMI_SCENE` (`feed`, `feed-answer`, `feed-meet`, `feed-pick`,
`feed-picked`, `feed-which`, `feed-sound`, `feed-lookalike`, `feed-guess`,
`feed-guessed`, `feed-word`, `feed-sentence`, `feed-story`, `feed-done`,
`feed-saved`, `watch`, `recap`, `kanji`, `page`, `read`, `text`, `menu`,
`about`, `onboarding`; add `-end` to open a screen scrolled to its end) and
optionally `SUMI_HOUR` when launching it in a simulator — see *Showcase* in
`ContentView.swift`.
Nothing on a device can set these, so none of it runs there.

## Adding content

The starter pack covers 59 N5 + 5 N4 kanji and 5 passages so the whole app
can be exercised. To add more, write a JSON pack (schema and examples in
[docs/CONTENT_SCHEMA.md](docs/CONTENT_SCHEMA.md)) and either:

- import it in the app: **the menu → Import a content pack or backup** —
  no rebuild; or
- add it to `content/core-n5.json`, fetch stroke order for any new kanji,
  then validate and re-embed:

  ```bash
  python tools/add_strokes.py
  ```

  ```bash
  python tools/validate_content.py content/core-n5.json
  ```

  ```bash
  python tools/embed_content.py
  ```

## A note on "JLPT approved"

The JLPT (run by the Japan Foundation and JEES) doesn't endorse study apps,
and it hasn't published official kanji lists since the 2010 revision — every
"JLPT kanji list" is reconstructed from past papers and prep books. The app
labels levels as a study guide and disclaims affiliation; in store listings,
describe it as **JLPT-aligned** rather than approved or official. "JLPT" is a
registered trademark.

## Verification status

The code is written on a Windows machine without Xcode. Every push to
`main` is compiled for iPhone by the GitHub Actions workflow in
`.github/workflows/ios.yml` (Xcode 26.3, iOS 26 SDK, unsigned), so a green
run means the whole app builds; the result is published as the `latest`
release. What is checked before each push: the Swift file's syntax (parsed
with tree-sitter) and bracket/string structure, the starter content (every
kanji annotated with furigana, readings in the right script, every word
containing its kanji, passage answers in range), and that the content
tools round-trip the embedded JSON exactly. A change can first be pushed to
a `try/…` branch, where the workflow also runs the app in an iPhone
simulator and photographs each screen in light and dark, so the layout
can be looked at before it is published. What still needs a person:
using it on a device — motion, haptics, sound, and the feel of the
gestures can only be judged there.

## Roadmap

- Content: N5 complete (~80), then N4, N3, N2, N1 packs; audio recordings.
- Stroke-by-stroke writing checks against KanjiVG (the animation is in).
- iCloud sync (CloudKit) so iPhone, iPad and a future Mac app share progress.
- Per-learner FSRS parameter optimization from the review log.
- iPad and Mac layouts with a sidebar (`NavigationSplitView`).
- Optional gentle reminders and a "reviews due" widget.
- Handwriting recognition with the Vision framework.
