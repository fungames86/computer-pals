# Computer Pals

Little stick figures that live on your Mac. The Dock app is named **Stick Desk**.

Open Stick Desk. Orange, Red, and Blue start out walking. Turn more friends on in the window. They are one and a half inches tall, drawn in flat color with no black outline.

They walk and run along the bottom of the screen. They sit, lie down, and creep. If two monitors are side by side, they hop from one to the other. They climb the sides of the screen and walk upside down on the ceiling. They climb app windows, sit on the edge, and hang from the bottom of a window. If you close or move the window they are on, they fall and bounce. On a game, they cheer. They fight each other, and they pretend to fight windows. They do not move your windows. They do not talk. Clicks go through them, so you can keep playing.

The cast is Orange, Red, Blue, Green, Yellow, Purple, The Chosen One, The Dark Lord, and Victim. Orange, Red, and Blue start out.

Drag a stick to hold it. A quick toss throws them across the desk, and they bounce when they land. Sometimes a stick grabs your mouse. Click, and that stick lets go.

Press **Give a pencil**, or choose it from a stick's menu. That stick starts drawing. They do not draw just because a window is open. The drawings fade after a little while.

If the Minecraft launcher is open, one stick walks over, takes an original block, mines, and builds little cubes. Those cubes are plain brown squares with a green top. They are not Minecraft textures.

Type a search and a stick opens it in the browser with DuckDuckGo. Type an app name and a stick opens it, then stays to play or watch. They also look things up and open apps on their own. A short block list still stops searches that are not okay for kids.

Click a stick to switch who it is, bring a friend, climb a window, give a pencil, or send them away. The red close button hides the window and leaves the sticks out. Quit from the **Sticks** menu at the top of the screen.

## Build

You need Swift on macOS 14 or newer.

```sh
zsh scripts/install.sh
open "$HOME/Applications/Stick Desk.app"
```

Tests:

```sh
swift test --arch arm64
```

Climbing other apps needs Screen Recording permission so the app can read window rectangles. It does not record or save the screen.

## On a phone

The iPhone app is in `phone/`. Open `phone/ComputerPals.xcodeproj` in Xcode and press Run. Pick a simulator, or your iPhone after you choose your Apple team in Signing.

Orange, Red, and Blue start on the bottom of the phone screen. Tap a name at the top to bring that pal in or send them away. Drag a pal to hold them, then let go and they drop. Tap a pal for Give a pencil, Take the pencil, or Send away. Press Draw and your finger makes a solid line they can stand on and cannot walk through. Clear wipes those lines.

Type a search and it opens in the browser with DuckDuckGo. The same short block list still stops searches that are not okay for kids. When a pal gets bored, a card shows up on the phone for them to climb. The phone app does not climb your other apps, borrow the Dock, or look at the screen. The basketball is an original gray ball, drawn in the app.

## Whose stuff this is

The drawings in this app are original. The colors match the stick figures from Alan Becker's cartoons. Those characters and that series belong to Alan Becker. This app does not use his pictures, video, or sound.

The way they live on the desktop — walking, running, sitting, climbing walls, and walking on the ceiling — follows the idea of [Alan Becker's Stickfigures Unofficial](https://github.com/Skittlq/alan-beckers-stickfigures-unofficial), a Windows Shimeji-ee pack. The actions and sprites in that pack are by [Stickwave](https://x.com/StickLaserPhase). This Mac app does not include those sprites or that program. It is its own drawing.

Minecraft and the Minecraft launcher belong to Mojang. This app is not made by or approved by Mojang. The block the sticks carry is an original square, not a Minecraft texture.
