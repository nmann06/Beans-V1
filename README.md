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
| `Sources/Sound.swift` | synthesised barks, whines, crunches |
| `Sources/Settings.swift` | preferences |

Beans only uses the main display (the one with the menu bar).
