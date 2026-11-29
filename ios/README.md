# Strata

A calendar for iPhone and Mac built around one idea: your events and reminders are
a single continuous timeline, and you spread two fingers on it, the way you would
zoom a photo, to make every event say more.

Strata is a working name. To change it, rename the targets in Xcode and update
`PRODUCT_BUNDLE_IDENTIFIER` (`com.zaak.strata` on iPhone, `com.zaak.strata.mac` on Mac).

## The timeline

The text never changes size. Each level adds words to the one before, and they
arrive one at a time under your fingers. Let go and the timeline settles on the
nearest level.

| Level | What each event says |
| --- | --- |
| Titles | Its title |
| Times | Its start time slides in beside the title |
| Details | Adds the end time, place and calendar |
| Notes | Adds the opening of its notes |

| Titles | Times | Details | Notes |
| --- | --- | --- | --- |
| ![Titles](docs/screenshots/ios/level-0-titles.png) | ![Times](docs/screenshots/ios/level-1-times.png) | ![Details](docs/screenshots/ios/level-2-details.png) | ![Notes](docs/screenshots/ios/level-3-notes.png) |

## Events and reminders

Strata reads and writes Apple Calendar and Apple Reminders. Reminders sit on the
timeline beside events, with a round checkbox in their list's colour where an event
has a dot. Tick it to complete the reminder.

- A reminder shows on the day it is due. One without a time reads "Anytime".
- Overdue reminders are carried to today and marked "Overdue", so they can't slip away.
- Reminders completed today stay on the timeline, struck through, until tomorrow.
- Reminders without a date stay out of the timeline. The Mac's Reminders view lists them.

**Making something new always asks which one you want.** The + button offers New
Event or New Reminder. Tapping or clicking an empty time slot in a day's hour view
shows a small chooser: Event or Reminder. On the Mac, press E or R. The editor that
opens already has that day and time filled in.

| + menu | Day hour by hour | Time slot chooser |
| --- | --- | --- |
| ![Add menu](docs/screenshots/ios/add-menu.png) | ![Day sheet](docs/screenshots/ios/day-sheet.png) | ![Slot chooser](docs/screenshots/ios/slot-chooser.png) |

## iPhone

- The **hero card** shows today over a sky drawn for the time of day, and the week
  ahead as a strip of dots: filled when a day has something on it, hollow when it is
  free. Tap a day to jump to it.
- The round button on the card opens **view options**: pick a level without
  pinching (VoiceOver's zoom action does the same), or load earlier events.
- Tap a **day's heading** to see that day hour by hour. Tap an empty slot there to
  add an event or reminder at that time.
- Tap an event to see it in full, or a reminder to edit it. Touch and hold for more.
  Touch and hold a day's heading to add an event or reminder on that day.
- Today shows what is live: the event in progress is marked "Now", the next one
  shows how soon it starts, and once times are showing a marker sits at the
  current time.
- The floating bar holds two tabs, **Timeline** and **Calendars** (calendars and
  reminder lists to show or hide), and the + button.
- The timeline opens on today and runs two years ahead. Earlier events load three
  months at a time.

## Mac

The Mac app is built for the keyboard. Every action has a shortcut, and the
**Keyboard Shortcuts** button at the bottom of the sidebar (or ⌘/) lists them all.
The list is generated from the same table the menus use, so it can't go out of date.

| Timeline with the inspector | Day, after clicking a time slot | Keyboard shortcuts |
| --- | --- | --- |
| ![Mac timeline](docs/screenshots/mac/mac-selection.png) | ![Mac day](docs/screenshots/mac/mac-slot-chooser.png) | ![Mac shortcuts](docs/screenshots/mac/mac-shortcuts.png) |

- **Sidebar**: Timeline, Day and Reminders, then every calendar and reminder list
  with a checkbox in its colour.
- **Timeline**: the same rows as the iPhone in a readable column. Pinch the
  trackpad, use the toolbar's segmented control, or press ⌘= and ⌘- to change the
  detail level.
- **Day**: the selected day hour by hour. Hover a slot to see its time; click it to
  choose Event or Reminder. ← and → change the day.
- **Reminders**: every open reminder, grouped Overdue, Today, Upcoming and No Date.
- **Inspector**: the selected item's details on the right (⌥⌘I to show or hide).
- Click selects, double-click edits. ↑ and ↓ move the selection.

| Action | Shortcut |
| --- | --- |
| New Event / New Reminder | ⌘N / ⇧⌘N |
| Event or Reminder, after clicking a time slot | E / R |
| Timeline / Day / Reminders | ⌘1 / ⌘2 / ⌘3 |
| More detail / Less detail / Titles only | ⌘= / ⌘- / ⌘0 |
| Today | ⌘T |
| Previous day / Next day | ⌘[ / ⌘] (← / → in the Day view) |
| Select previous / next item | ↑ / ↓ |
| Edit the selected item | ↩ or ⌘E |
| Tick off a reminder, or show an event's details | Space |
| Mark reminder completed | ⇧⌘C |
| Delete the selected item | ⌫ or ⌘⌫ |
| Show or hide details | ⌥⌘I |
| Show or hide the sidebar | ⌃⌘S |
| Refresh calendars | ⌘R |
| Keyboard shortcuts | ⌘/ |

## Running it

Requires Xcode 16 or later. The iPhone app targets iOS 17, the Mac app macOS 14.
Built with Xcode 26, the floating controls use Liquid Glass on iOS and macOS 26;
otherwise they use a blurred material.

1. Open `ios/Strata.xcodeproj`. The `ios` folder holds both apps.
2. Pick the **Strata** scheme and an iPhone simulator, or the **StrataMac** scheme
   and "My Mac", and press Run.
3. To run on your own iPhone, select the Strata target, open Signing & Capabilities
   and choose your team. The Mac app runs without a team ("Sign to Run Locally");
   choose a team before sharing it with anyone.

The simulator has almost no calendar data. Choose **Try with sample events** on the
first screen, or add `-demoData YES` to the scheme's launch arguments, to see a full
timeline with sample events and reminders.

The first time you connect, the app asks for Calendar access and then Reminders
access. If you already gave Calendar access before reminders existed, it asks for
Reminders the first time you make one.

## How it is put together

```
Shared/        Code both apps compile: models, EventKit, the store, timeline rows,
               the hour grid and the Event or Reminder chooser.
  Models/      Events, reminders, drafts. Timeline grouping, hour-grid layout, zoom.
  Providers/   CalendarProvider protocol, the Apple provider, sample data.
  Store/       CalendarStore: the one object the views read from.
  Views/       Timeline rows, hero card, day grid, dialogs, reminder form.
Strata/        The iPhone app: tabs, sheets, editors.
StrataMac/     The Mac app: window, sidebar, menus, shortcuts, inspector, editors.
StrataTests/       Unit tests for grouping, reminders, the hour grid, zoom and the store.
StrataUITests/     iPhone UI tests, including the pinch and the time slot chooser.
StrataMacUITests/  Mac UI tests, driven from the keyboard.
```

The views never touch EventKit. They read `CalendarStore`, which talks to one or
more `CalendarProvider`s and merges what they return.

### Apple Calendar and Reminders

`AppleCalendarProvider` uses EventKit with full access to events and reminders. It
reads every calendar and reminder list set up on the device, so iCloud, Exchange and
any Google account added in Settings already appear, grouped by account. Events and
reminders can be added, edited, moved between calendars or lists, and deleted.
Repeating events ask whether a change applies to this event or to all future ones.
A reminder with a time gets an alert at that time, as in the Reminders app.

### Adding Google Calendar

Write a `GoogleCalendarProvider` that conforms to `CalendarProvider` and pass it to
`CalendarStore` next to the Apple one:

```swift
CalendarStore(providers: [AppleCalendarProvider(), GoogleCalendarProvider()])
```

Calendar and event ids are prefixed with the provider's id, so the two can't
collide. The store already merges calendars from several providers, groups them by
account, and handles moving an event from one provider to another. What a Google
provider needs to supply is sign-in (OAuth), the Calendar API calls behind the
event methods, and a call to `onChange` when its data changes. The reminder methods
have defaults, so a provider without reminders (Google Calendar has none) can leave
them out. Google Tasks could fill them in later.

## Tests

```
xcodebuild test -project ios/Strata.xcodeproj -scheme Strata \
  -destination 'platform=iOS Simulator,name=iPhone 17'
xcodebuild test -project ios/Strata.xcodeproj -scheme StrataMac -destination 'platform=macOS'
```

The `Strata` GitHub Actions workflow builds both apps and runs their tests on macOS
runners for every push that touches `ios/`. When a commit message contains
`[screenshots]`, it also saves the UI tests' screenshots to `ios/docs/screenshots`,
which is where the images above come from.
