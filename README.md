# Cornerstone Island

![Cornerstone Island](assets/banner.png)

A Dynamic Island for the top of the Omarchy screen: a pill that shows music, timers, the next meeting, notifications,
short messages and live activities from your own scripts.

## Screenshots

<table>
  <tr>
    <td valign="top">
      <img src="assets/screenshots/media.png" alt="The island collapsed, with music playing" width="380"><br>
      Collapsed, music playing
    </td>
    <td valign="top">
      <img src="assets/screenshots/expanded.png" alt="The island expanded into a music player" width="380"><br>
      Expanded player
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="assets/screenshots/split.png" alt="A screen recording row above the music row" width="380"><br>
      Recording and music, one above the other
    </td>
    <td valign="top">
      <img src="assets/screenshots/notification-actions.png" alt="A notification with Reply and Mark as Read buttons" width="380"><br>
      A notification with actions
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="assets/screenshots/toast.png" alt="A toast saying a build finished" width="380"><br>
      A toast
    </td>
    <td valign="top">
      <img src="assets/screenshots/charging.png" alt="The island showing Charging at 80%" width="380"><br>
      Charging
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="assets/screenshots/idle-expanded.png" alt="The expanded island with the clock and timer buttons" width="380"><br>
      Clock and timers
    </td>
    <td valign="top">
      <img src="assets/screenshots/track.png" alt="The compact island showing a new song" width="380"><br>
      Track change: the compact pill with the new song
    </td>
  </tr>
</table>

These pictures use the island's built-in demo mode (`omarchy-shell dynamic-island demo <kind>`), so the song, the notification and the toast text are made up. The look and the layouts are the real thing.

## What it shows

- **Music.** Cover art, the song, a small equaliser, and a full player with seek, previous and next, and a "Play on"
  output picker. Click the cover or the song in the opened player to bring the playing app to the front.
- **Status.** Screen recording, the microphone or camera in use, Bluetooth devices connecting and leaving, volume and
  brightness, charging and low battery.
- **Time.** A timer, a stopwatch, the next calendar event and a month view. Calendars can be added from the calendar view.
- **Notifications.** An inbox, short messages (toasts), and live activities from scripts. Two things at once split into the
  pill and a bubble beside it.
- **Dictation.** When Cornerstone Dictation is running, its states show here: "Listening" with a running time,
  "Transcribing", then "Typed N words", "Nothing heard" or "Dictation failed". This needs Cornerstone Dictation, which is a
  separate project. Without it this part stays empty.
- **Artwork.** Cover art at the largest size the music service offers. For browser video that sends no artwork, posters
  are looked up by title (see "Network" below).

## Install

```
git clone https://github.com/KushBeaverTTV/cornerstone-island ~/.config/omarchy/plugins/cornerstone.island
```

The shell loads the folder. The island then appears at the top of the screen.

**It takes over two Omarchy jobs.** While the island is enabled it replaces Omarchy's notification service and its
on-screen display: the volume, brightness, microphone, keyboard light, power and download popups. Only one program can
do each job, so Omarchy's versions are turned off while the island runs.

To hand them back, either set `"notifications": false` or `"osd": false` in the island's settings, or remove
`cornerstone.island` from `~/.config/omarchy/shell.json`. When the island is removed, the hand-back code checks
about four seconds later and returns both jobs to Omarchy. This is the code path; it has not been run in a live shell.

**It also writes one keybinding** (SUPER + ALT + I by default), which toggles the space kept free for the island. The
island writes that binding into a marked block of `~/.config/hypr/bindings.lua`. If another binding already uses the key,
the island leaves it alone. Set `"keybind": false` to remove the block, or remove the island to remove it too.

## Settings

Every setting lives in the island's entry in `~/.config/omarchy/shell.json`. The defaults are written there on first
run. The main ones:

| Setting | What it does |
|:--|:--|
| `style` | `notch` or `island` |
| `background` | `theme` or `black` |
| `idle` | `pill` or `hidden` when nothing is showing |
| `idleFace` | `ticker`, `clock`, `lens` or `none` |
| `scale`, `topMargin`, `notchWidth`, `notchHeight`, `notchRadius` | size and position |
| `keybind` | the key that toggles the reserved space, or `false` |
| `monitor` | a monitor name, `primary` or `focused` |
| `layer` | `top` or `overlay` |
| `clockFormat`, `mediaLingerSeconds` | clock and music behaviour |
| `visualizerColor` | `accent` or `artwork` |
| `textFont`, `glow` | look |
| `calendars`, `calendarLeadMinutes`, `holidays` | calendars, and the public holiday feed (`auto`, a country code or `off`) |
| `timerSound` | sound when a timer ends |
| `handoff`, `handoffDir` | the "Open in terminal" button on Jarvis's card; see below |
| `bluetooth`, `camera`, `calendar`, `notifications`, `inbox`, `osd`, `volume`, `brightness`, `charging`, `trackChange`, `recording`, `mic`, `jarvis` | on or off, one each |

Calendars added from the calendar view are kept in `~/.config/omarchy/dynamic-island/calendars.json`.

## Jarvis (optional)

Jarvis is a voice and quick-ask card that talks to an AI agent through the `cornerstone-jarvis` service. That service
is part of Cornerstone Desktop, which is a separate project and is not in this repository. Without it:

- the orb beside the island stays hidden;
- the Jarvis card, if opened, says to start `cornerstone-jarvis.service`.

The `jarvis` setting turns the Jarvis part off completely.

The card's "Open in terminal" button continues the conversation in a terminal. It appears only when you set `handoff`
to a command, for example your own agent's command with any flags it needs. `handoffDir` sets the folder it starts in,
and defaults to your home folder. The value is run by the shell, so put only a command you trust there.

## Network

Some artwork and listings come from outside your machine. Nothing is sent unless one of these features is used:

- **Music artwork:** iTunes and Deezer search, to find a cover when the player sends none.
- **Video posters:** TVmaze and iTunes, looked up by the title of a playing video that sends no artwork.
- **Public holidays:** a Google public holiday calendar feed, for the country set in `holidays`.
- **Calendars:** any calendar link you add, read as an `.ics` file.

## Scripting

```
omarchy-shell dynamic-island toast "Build finished" "0 errors" "󰄬" green
omarchy-shell dynamic-island activity build '{"title":"Building","progress":0.4}'
omarchy-shell dynamic-island endActivity build "Done"
omarchy-shell dynamic-island timer 25m "Focus"
omarchy-shell dynamic-island stopwatch start|pause|toggle|reset
omarchy-shell dynamic-island calendar
omarchy-shell dynamic-island expand|collapse|toggle
omarchy-shell dynamic-island showPlayer       # bring the app that is playing to the front
omarchy-shell dynamic-island reserveSpace on|off|toggle
omarchy-shell dynamic-island state
omarchy-shell dynamic-island demo <kind>     # every state on demand; "demo off" ends it
```

## Layout of the code

- `Island.qml` wires everything together.
- `core/` settings, look (theme colours and sizes), the HUD queue, the stage (what shows and how big), Omarchy
  integration, IPC and demos.
- `services/` live sources: music, sound, power, backlight, recording, microphone and camera, notifications, timer and
  stopwatch, calendar, Bluetooth, script activities, Cornerstone Dictation, the idle glance, and Jarvis.
- `views/` one file per thing the island shows; `ui/` the parts they share; `chrome/` the window, the island's body,
  its status light and the bubble.
- `lib/` plain JavaScript: layout, formatting, the calendar reader, player choice, settings, shell scripts.

## Tests

```
QT_QPA_PLATFORM=offscreen qmltestrunner -input tests
```

`qmltestrunner` comes from the Qt 6 test tools (on Arch, the `qt6-declarative` package). The suite covers the JavaScript
layer and the surface guard. It runs without a screen.

## Requirements

- Omarchy, with Quickshell (the shell that runs plugins).
- Qt 6 test tools, only to run the tests.
- Optional: Cornerstone Desktop's `cornerstone-jarvis` service, and Cornerstone Dictation.

## Where this came from and why

The idea of a Dynamic Island for Omarchy comes from omarchy-dynamic-island by Arjun010011 (MIT; see `LICENSE`). That
project showed the approach. This version is Cornerstone's own code, with its own layout, services and settings. It adds
the music player with an output picker, the Jarvis card, the dictation states, and a calendar with public holidays.

## Not finished

- It has been run on the author's desktop only. Other monitors, other Omarchy versions and other players have not been
  tried.
- Jarvis and Cornerstone Dictation are not in this repository, so their parts cannot be tried here.
- The tests cover the JavaScript layer. The look and the animations are checked by use on the author's desktop; no test
  covers them.

## Licence

MIT. See `LICENSE`. It carries two copyright lines: the omarchy-dynamic-island contributors (the project this started
from) and Kush Beaver Productionz (this version).
