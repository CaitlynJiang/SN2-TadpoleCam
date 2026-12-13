# Tadpole Cam

**Brightness experiment** · Apply both changed Lua scripts over 0.3.2. Use `tc_ui 0.1 0.03` for separate menu and REC brightness, `tc_ui auto` for dim defaults or `tc_ui 1` for original brightness.

Watch a teammate's Tadpole from a camera on the bow in Subnautica 2.

**Test build 0.3.2** · Windows · UE4SS 4.0.0

Build a base monitor and install a camera in a Tadpole upgrade slot. Each viewer renders one 512 × 288 feed locally. The REC light blinks every three seconds. No video is recorded or transmitted.

The earlier HUD prototype worked for both players at about 200 m. Range depends on what the game loads for each viewer.

## Install

Use the same full build on the host and all guests for co-op tests.

1. Close the game, back up your save and install [UE4SS for Subnautica 2](https://www.nexusmods.com/subnautica2/mods/36?tab=files).
2. Extract `TadpoleCam-0.3.2.zip` into the game folder containing the `Subnautica2` subfolder. The Git source archive lacks the cooked plugin.
3. Check for both `Subnautica2/Mods/TadpoleLink` and `Subnautica2/Binaries/Win64/ue4ss/Mods/TadpoleCam`.

## Start watching

Stand by the monitor and press **Ctrl+M** to browse undocked boats. Press **Ctrl+N** to cycle and **Ctrl+M** to watch. While watching, press **Ctrl+N** to return to the list or **Ctrl+M** to close.

## Camera controls

| Command | What it does |
| --- | --- |
| `tc_status` | Check the selected vehicle, distance and capture count. |
| `tc_interval 67` | Set the capture interval in milliseconds. Default 100, range 50–250. |
| `tc_grain 0` | Turn off film grain. |
| `tc_night_ev 0.5` | Increase exposure at night. |
| `tc_still` | Capture one frame. |
| `tc_light 1` | Use the default lighting and automatic exposure. |
| `tc_light 0` / `tc_light 2` | Try the original lighting or request Lumen indirect lighting. |
| `tc_ev 2` / `tc_ev auto` | Brighten the view or restore automatic exposure in modes 1 and 2. |
| `tc_clear` | Close the view and forget the vehicle selection. |
| `tc_help` | Show all commands. |

Use `auto` to reset interval, grain or night exposure. The diagnostic `tc_on` command bypasses the desk and upgrade checks.

## TODO

- [ ] Retry missing upgrade and docking data before changing the feed.
- [ ] Match boats across clients with a stable ID and refresh names during playback.
- [ ] Detect stale boat data separately from local capture requests.
- [ ] Replace local import paths in the three overlay textures before publishing.

## To test

- [ ] Compare the menu and REC at night. Check that the video stays equally bright.
- [ ] Join late, then dock, undock, rename the boat and remove the camera.
- [ ] Watch different boats on the same desk. Close one view and check the other.
- [ ] Compare turns and creatures at 200 m and 500 m with the driver.
- [ ] Check REC brightness at night and frame time at 100, 67 and 50 ms.

## Development

Run `lua Tests/mock.lua` with Lua 5.4 or 5.5. For a Windows build, place the source files in a dedicated Subnautica 2 ModKit project using custom UE 5.7.4. Set `SN2_ENGINE_DIR` to its Engine folder and `SN2_RETOC` to the retoc 0.1.5 executable if needed.

```sh
python -B run.py stage
python -B mk_tc.py --pack
python -B bundle.py
```

Find the packages in `Dist/`. See [monitor layout](CameraFX/README.md) for texture placement.
