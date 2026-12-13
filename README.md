# Tadpole Cam

Watch a teammate's Tadpole from a camera on the bow in Subnautica 2.

**Prototype 0.1.1** · UE4SS 4.0.0

The viewer's computer draws a 512 × 288 picture in the corner of the HUD, up to 10 times per second. The driver can play as usual. No video is sent over the network.

Both the host and a guest could watch in a two-player test at distances up to about 200 m. Longer distances are untested. The view depends on which vehicles, terrain and creatures the game loads for the viewer.

## Install

1. Close the game and install [UE4SS for Subnautica 2](https://www.nexusmods.com/subnautica2/mods/36?tab=files) on the viewer's PC.
2. [Download the source ZIP](https://github.com/CaitlynJiang/SN2-TadpoleCam/archive/refs/heads/main.zip) and extract it.
3. Copy the inner `TadpoleCam` folder into `Subnautica2\Binaries\Win64\ue4ss\Mods` under the game install folder.

Check that `Mods\TadpoleCam\Scripts\main.lua` exists.

## Start watching

This version uses console commands. A buildable base monitor and a vehicle upgrade are planned.

1. Stand near a Tadpole, close the PDA and open the UE4SS console with **~** or **F10**.
2. Run `tc_on` and close the console. If several vehicles are available, use `tc_list` and then `tc_on 1` with the number you want.
3. Run `tc_off` before switching saves or leaving the session.

## Camera controls

| Command | What it does |
| --- | --- |
| `tc_status` | Check the selected vehicle, distance and capture count. |
| `tc_still` | Capture one frame. |
| `tc_light 1` | Use the default lighting and automatic exposure. |
| `tc_light 0` / `tc_light 2` | Try the original lighting or request Lumen indirect lighting. |
| `tc_ev 2` / `tc_ev auto` | Brighten the view or restore automatic exposure in modes 1 and 2. |
| `tc_clear` | Close the view and forget the vehicle selection. |
| `tc_help` | Show all commands. |

## Run the tests

Run `lua Tests/mock.lua` from the repository root with Lua 5.4 or 5.5. The tests simulate vehicle selection, lighting changes, lost targets and camera cleanup. Check image quality and frame rate in the game.
