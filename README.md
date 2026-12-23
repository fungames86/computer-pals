# Computer Pals

Little stick figures that live on your Mac. The Dock app is named **Stick Desk**.

Open Stick Desk. Orange, Red, and Blue start out walking. Turn more friends on in the window. They are one and a half inches tall, drawn in flat color with no black outline.

They walk along the bottom of the screen. If two monitors are side by side, they hop from one to the other. They climb up app windows and stand on top. If you close or move the window they are on, they fall. On a game, they cheer. They fight each other, and they fight windows that are open. They do not talk. Clicks go through them, so you can keep playing.

Drag a stick to hold it. Sometimes a stick grabs your mouse. Click, and that stick lets go.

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

## Whose stuff this is

The drawings in this app are original. The colors match the stick figures from Alan Becker's cartoons. Those characters and that series belong to Alan Becker. This app does not use his pictures, video, or sound.

Minecraft and the Minecraft launcher belong to Mojang. This app is not made by or approved by Mojang. The block the sticks carry is an original square, not a Minecraft texture.
