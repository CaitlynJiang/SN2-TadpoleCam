# Monitor overlays

Keep TCFeed bound to the live render target. The WBP canvas is 1024 × 768. TCFeed starts at (32, 114) with size 960 × 540. All coordinates below use top-left anchors, zero alignment, white tint and Image brushes. Use the slot sizes below, including for the two higher-resolution sources.

| Texture | Offset inside TCFeed | Position on TCPanel | Slot size | PNG size |
| --- | --- | --- | --- | --- |
| T_TC_Monitor_Lens | 0, 0 | 32, 114 | 960 × 540 | 960 × 540 |
| T_TC_Monitor_REC | 428, 13 | 460, 127 | 128 × 80 | 256 × 160 |
| T_TC_Monitor_RecordingLight | 415, 17 | 447, 131 | 72 × 72 | 144 × 144 |

Draw in table order above the feed. The lens includes the arcs, vignette and curved scan lines. Keep the recording mark steady. The light includes its glow. Show these only during live view, with hit testing disabled. Collapse them when returning to the list or releasing the feed.

The red dot pulses every three seconds. `TadpoleScreen.lua` samples elapsed time at each capture. The light fades out from 0.45 to 0.55 seconds and fades back in from 2.90 to 3.00 seconds.

The PNG files match the three editable textures in `Plugins/TadpoleLink/Content`. Use UI compression, sRGB, no mipmaps and Never Stream when reimporting.
