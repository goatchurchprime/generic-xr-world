# GenericXR intercom experiment

Open **IntercomPair.tscn** and press **F6** once. Leave Godot set to run
one instance. The editor runs the VR host with TaliVali. The scene starts
a separate desktop Godot process with XR disabled and automatically joins
the host on 127.0.0.1, UDP 35493. No H or Join click is needed. The editor
debugger controls the host. F8 stops it and the paired desktop exits when
it detects the host has gone. F5 still runs the regular project.

## Desktop communicator

For a solo session run **intercom/PairedDesktop.tscn** with F6. It opens
offline. In either launch the desktop starts as Test-Kun. The player stays
in the world while the communicator fills the window. Press **Esc** in
the VR simulator to release its mouse before switching windows.

- **Plan** looks straight down on your avatar. Scroll to zoom. Its centre
  follows your playspace even when you are alone.
- **Minimize** or **Tab** reveals a third-person view of the same avatar.
  Walk with **WASD**, hold **right mouse** to turn and look, then press
  **Tab** to return to the last app.
- **Call** shows the VR player's intercom camera. Your body and voice stay
  at your own position. Moving the VR camera changes only the picture.
- **Network & voice** uses the network panel, including mic gain and device
  selection. In the pair the launcher owns the loopback connection.
- **Avatar** uses the existing profile controls. Changing your avatar or
  name explicitly updates the shared local profile used by F5. Opening
  the experiment alone does not write a choice.
- **XR & movement** shows the XR settings panel, including Reset RenIK
  and locomotion mode. Scroll down for lower controls. In flight use
  **Q** to descend and **E** to rise.

The plan and the call are local views of the same world. Other players
see your avatar, not your app screen. The VR hand panels remain available.

## Original standalone drone experiment

Use **IntercomDesktop.tscn** for the older head-only player. On that
desktop, drag the plan to pan and use the wheel to zoom at the pointer.
**Centre** returns to the current camera. Cyan shows the intercom and amber
shows the drone. The outlines project the camera view out to one metre.
Drag the Intercom window by its title, resize by the edges or double-click
the picture to enlarge and restore it. **Intercom** brings it back after
closing. **Network** opens the network and voice panel. The local link
owns the connection controls while connected.

For camera controls in the F6 pair see step 3. For a standalone drone
session run the VR host separately and use F6 on IntercomDesktop.tscn.

1. Open IntercomVR.tscn in Godot and press F6. Press **H** in the game to
   host on loopback (UDP 35493). The screen shows the framing even offline.
2. In the same project directory start `godot --xr-mode off res://IntercomDesktop.tscn`
   in a second process. Click **Join local XR**. A new desktop client waits
   for the VR camera heartbeat, then follows it.
3. Point the right-hand ray at the screen, grip and move it. Right-stick
   up/down adjusts distance in walking mode. Release to leave it fixed
   relative to the playspace. In the simulator hold **E** and the right
   mouse button, move the mouse to translate, add **Shift** to rotate and
   use up/down arrows for depth. **Home** resets the screen. **Esc** releases
   the simulator mouse.
4. **Fork drone** starts at the displayed pose. Hold the right mouse button inside the camera view
   to look, use WASD to fly, Q/E for down/up and Shift for speed.
   **Follow** returns to the current camera. In VR the desktop head, lens and nameplate
   appear only during flight.

No public broker or automatic microphone activation is involved. These
scenes require each other. They leave the selected avatar and F5 unchanged.
The public TaliVali model and the desktop head use the regular player scene
and pose transport. The desktop pose carries a transform and flying flag.
During Follow the VR host positions the hidden desktop voice source at its
local intercom camera each frame. This assumes one VR intercom. During flight
the voice travels with the visible drone. Mode changes still use pose playback.
Only camera transforms cross the separate intercom RPC. The desktop renders
its own world using the remote player's interpolated playspace and the most
recent camera offset. It can lag the local preview during movement. Both
views use the same 16:9 framing and 58 degree vertical field of view.

## Tests

Run `godot --headless --xr-mode off --audio-driver Dummy --script tests/communicator.gd`
to exercise the solo scene. For the paired check, start that command with
`-- VR` appended, then a second process with `-- Desktop`. The test checks
movement on the remote peer, camera reception, returning to the active
app and centring. It drives the simulated stick directly.

Run `godot --headless --xr-mode off --audio-driver Dummy --script tests/intercom_pair.gd -- VR`
and within 15 seconds run the same command with **Desktop** in place of **VR**.
Close other local hosts first. The test checks join, flight, screen movement,
remote visibility, spatial voice position and reacquisition. Run
`godot --xr-mode off --audio-driver Dummy --script tests/intercom_nameplate.gd`
with a graphical renderer for the pixel-size test.

Run `godot --xr-mode off --audio-driver Dummy --resolution 1152x648 --script tests/intercom_plan.gd` for plan navigation and camera window checks.
