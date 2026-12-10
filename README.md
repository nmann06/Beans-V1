# Beans: a weenie dog for your Mac desktop

Beans is a dapple dachshund who lives on your desktop. It walks around, naps, gets
the zoomies (and gets longer the faster it runs), digs holes in your wallpaper,
brings you chewed-up notes and every so often runs off with your cursor and buries it.

## What it does

- **Wanders, sniffs, sits and naps.** It naps more late at night and begs around lunch and dinner.
- **Long-dog physics:** the back end lags behind the front, so a running dog stretches
  out and a dog you pick up dangles very long.
- **Zoomies:** fast laps around the screen, then a sit-down with its tongue out.
- **Digging:** dirt flies and a hole is left behind for a while. It also leaves paw prints.
- **Gifts:** it runs off the edge of the screen and drags a sticky note (with a bite out
  of it) back in, walking backwards. Drag notes anywhere and close them with the ×.
- **Cursor theft** (Cheeky and Gremlin only): it grabs the cursor, runs off with it and
  buries it for a couple of seconds. Click it to make it let go. It never does this
  while you're holding a mouse button down.
- **Belly rubs:** click it and it rolls over and kicks. Hover over it for hearts.
- **Pick it up:** drag it. Let go and it shakes itself off.
- **Fetch:** menu > Play Fetch. Drag the ball and flick it. It brings it back to your cursor.
- **Treats:** menu > Give a Treat. A treat drops from the menu bar and it runs over to eat it.
- **Focus timer:** menu > Focus Timer. It drags a little timer box in, to wherever you last
  left it (bottom right, above the Dock, the first time). Turn the knob clockwise to set it:
  one full turn is an hour, and you can keep turning for more (up to 9:59). Let go and it
  starts; the knob slowly turns back to zero. On timers over an hour, it comes over and
  presses the button on the side of the box with its nose each time the hour goes down.
  Grab the knob to pause or change it, drag the box anywhere, close it with the ×.
  While it runs, it lies down on top of the box (and rides along if you move it), and it
  won't steal your cursor or bring notes.
  **Timer Style** in the menu picks **Cute** (a peach box with floppy ears and a paw-print
  knob) or **Bomb** (a stick of dynamite on a breadboard that beeps through the last ten
  seconds and then explodes).
- **Eyesight reminders:** menu > Eyesight Reminders. Every 20 minutes on the clock it brings
  you a note saying "20 seconds eyesight": look at something far away for 20 seconds.
- **Outfits:** hot dog bun, holiday sweater, raincoat, party hat, bandana.
- **Coats:** dapple, red, black & tan. **Sizes:** small, medium, large.

Everything is in the little dog icon in the menu bar, including Quit
("Send Beans Home").

## Your own notes and pictures

The menu's **Open Gifts Folder** opens `~/Pictures/Weenie Gifts`:

- `notes.txt`: one note per line; they come up more often than the built-in ones.
  Write `\n` for a line break inside a note.
- Any pictures you drop in (png, jpg, heic, gif) get brought as polaroids now and then.

## Installing the built app

1. Unzip `Beans.zip` and drag **Beans.app** into **Applications**.
2. The app isn't signed with an Apple developer certificate, so macOS blocks it the
   first time. Open it once, then:
   - **macOS 15 Sequoia and newer:** System Settings > Privacy & Security, scroll down,
     click **Open Anyway** next to "Beans was blocked", then confirm.
   - **macOS 14 and older:** right-click Beans.app > **Open** > **Open**.
   - Or in Terminal: `xattr -dr com.apple.quarantine /Applications/Beans.app`
3. Optional: menu > **Open at Login** (macOS 13+).

No permissions are needed. Beans moves the cursor with a plain system call, which
doesn't require Accessibility access.

## Building from source

On any Mac with the Xcode Command Line Tools (`xcode-select --install`):

```
./build.sh
```

This makes `build/Beans.app` (universal: Apple Silicon and Intel, macOS 11+) and
`build/Beans.zip`. The source is plain Swift and AppKit with no dependencies, and all
drawing and sounds are generated in code.

| File | What's in it |
| --- | --- |
| `Sources/main.swift` | app start-up, menu bar menu |
| `Sources/World.swift` | the overlay window, behaviour, physics, mouse handling |
| `Sources/DogArt.swift` | drawing the dog, outfits, icons |
| `Sources/Gifts.swift` | the notes and polaroids it brings |
| `Sources/FocusTimer.swift` | the focus timer box |
| `Sources/Sound.swift` | synthesised barks, whines, crunches |
| `Sources/Settings.swift` | preferences |

Beans only uses the main display (the one with the menu bar).
