# GenericXR intercom experiment

Open **IntercomPair.tscn** and press **F6** once. Leave Godot set to run
one instance. The editor runs the VR host with TaliVali. The scene starts
a separate desktop Godot process with XR disabled and automatically joins
the host on 127.0.0.1, UDP 35493. No H or Join click is needed. The editor
debugger controls the host. F8 stops it and the paired desktop exits when
it detects the host has gone. F5 still runs the regular project.

## Four-player test

Run **IntercomFour.tscn** with **F6** and one editor instance. Close the
pair first because the launchers use the same loopback port. All four
players open Call. P1 is the VR host and P2–P4 are desktop windows.
P1 and P3 use TaliVali with cameras on. P2 and P4 use Test-Kun with
cameras off. Seat names and startup choices apply only to this run.
The host assigns three starting positions in join order, 2 m either side
of the usual first spot. The sequence repeats after three joins and does
not track vacated positions. F8 stops the host and closes the desktops.

## Shared first-person communicator

For a solo session run **intercom/PairedDesktop.tscn** with F6. It opens
offline. In solo and pair modes the desktop starts as Test-Kun. The player stays
in the world while the communicator fills the window. Press **Esc** in
the VR simulator to release its mouse before switching windows.

- **Plan** looks straight down on your avatar. Scroll to zoom. Its centre
  follows your playspace by default. Select a player in Call and return
  to Plan to keep their camera in the corner. Drag its Camera title bar to move it. **Follow** tracks their
  position on the map without moving you. Press **Following ✓** to stop. Select your own tile and press **Follow** to return to yourself.
  Changing or closing the camera inset leaves the map target alone.
  When the followed player disconnects, the map stays in free view.
- **To tablet** or **Tab** returns to your own eyes with the same app
  open on the tablet. Press **Tab** again to maximize on desktop.
  The VR host starts in first person on the **Call** page.
- Use the right trigger on **Hide tablet** on your left wrist. Press
  **Show tablet** to bring it back in front of you. The left menu or
  B/Y button also toggles it. **Home** recalls it directly.
  Grip the tablet with the right ray to move it. Release to leave it
  fixed relative to the playspace. The right stick adjusts depth.
- In the simulator use **WASD** to walk and the mouse to look. Hold **E**
  to move the right controller, adding **Shift** to aim. With **E** held,
  left click triggers and right click grips.
- **Call** shows one tile per player, including your own preview. Select
  a tile to enlarge it. Choose another thumbnail to switch speakers, or
  select the enlarged tile again for the grid. The green border pulses
  when speech plays through that picture on the communicator. **Jump to** on the enlarged remote tile or its Plan inset
  moves your avatar next to that player using the existing jump action.
- **Speakerphone tone** changes what you hear locally as you drag it.
  0% is flat, 25% is the original setting on every launch, and 100% cuts
  more bass and treble for a small-speaker sound. This applies to Call,
  the Plan inset and maximized desktop Plan. The sound comes from the
  lower bezel on a physical tablet. Stowing it or approaching the speaker
  returns the voice to the avatar with no EQ.
- The grid and side thumbnails target 10 updates per second per picture.
  Each client renders at most one thumbnail per frame, so rates drop if
  too many are visible. The selected picture runs at full frame rate.
  Plan reuses that picture and suspends the rest.
- **Hide view** stops rendering that picture for you alone. **Show view**
  restores it. This also works for your self-preview. Outgoing camera sharing and
  poses continue. Hiding a picture on Call returns that voice to the avatar.
- In solo and pair modes the desktop camera starts off and the VR host camera starts on. Hiding
  the tablet or changing pages leaves the camera setting alone. Use the
  camera button in Call to stop sharing the camera pose. After 1.5 seconds
  without an update, peers replace the view with your name. A network
  interruption can do the same. Both peers need this version for expiry.
  The camera is rendered from avatar poses locally. Turning it off leaves
  your avatar visible in the world and your microphone setting unchanged.
- **Network & voice** uses the network panel, including mic gain and device
  selection. In the pair the launcher owns the loopback connection.
- **Avatar** uses the existing profile controls. Changing your avatar or
  name explicitly updates the shared local profile used by F5. Opening
  the experiment alone does not write a choice.
- **XR & movement** shows the XR settings panel, including Reset RenIK
  and locomotion mode. Scroll down for lower controls.

The tablet and maximized view share one display. Switching apps disables
rendering of the previous app's viewport. Maximizing also disables the
first-person 3D pass. Tracking, voice, simulation and networking continue.
Peers see your avatar. Tablet contents are local.

## Original standalone drone experiment

Use **IntercomDesktop.tscn** for the older head-only player. On that
desktop, drag the plan to pan and use the wheel to zoom at the pointer.
**Centre** returns to the current camera. Cyan shows the intercom and amber
shows the drone. The outlines project the camera view out to one metre.
Drag the Intercom window by its title, resize by the edges or double-click
the picture to enlarge and restore it. **Intercom** brings it back after
closing. **Network** opens the network and voice panel. The local link
owns the connection controls while connected.

For a standalone drone session run the VR host separately and use F6 on
IntercomDesktop.tscn.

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
movement on the remote peer, camera defaults, hiding during a call,
expiry, tile promotion, Plan follow, jumping and returning to the active app. It drives the simulated stick directly.

Run `godot --headless --xr-mode off --audio-driver Dummy --script tests/intercom_pair.gd -- VR`
and within 15 seconds run the same command with **Desktop** in place of **VR**.
Close other local hosts first. The test checks join, flight, screen movement,
remote visibility, spatial voice position and reacquisition. Run
`godot --xr-mode off --audio-driver Dummy --script tests/intercom_nameplate.gd`
with a graphical renderer for the pixel-size test.

Run `godot --xr-mode off --audio-driver Dummy --resolution 1152x648 --script tests/intercom_plan.gd` for plan navigation and camera window checks.

### Tablet mouse controls

On the physical tablet, open Plan and tap **Ctrl** or **Shift** (or both)
to modify the next gesture. **Right**, **Double**, **Pan** (middle drag),
**Zoom +** and **Zoom −** (one wheel tick) are mutually exclusive. Point at
the intended target and squeeze the trigger. The highlighted buttons clear
after release. **Esc** clears an armed choice or sends Escape to the plan.
Stowing the tablet or leaving Plan clears the controls. The maximized
desktop keeps normal keyboard and mouse input. The embedded app decides
which gestures it uses. GenericXR's example overhead accepts wheel zoom.
