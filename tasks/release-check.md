# Release check, 23 December 2026

Measured on a 24 GB Apple silicon MacBook with a 120 Hz display.

| # | Criterion | Result |
|---|---|---|
| 1 | First launch shows Apple's pinned apps in order | Pass, 10 of 10 |
| 2 | Apple's Dock restored after quit and forced kill | Quit: pass on a real Dock. Forced kill: pass on a throwaway settings domain |
| 3 | Layout switch under 200 ms | Pass, 4 ms |
| 4 | Undo Tidy is exact | Pass |
| 5 | Custom icon within 100 ms, survives restart | Survives restart. Time not measured |
| 6 | Memory total within 5% | Grouping and totals covered by tests. Not compared with Activity Monitor |
| 7 | Under 1% of a core and 150 MB at rest | Pass, 0.72% and 46 MB over 60 s |
| 8 | Under 1% of frames late at the display's rate | 120 per second. Pass, under 0.5% late over 2,900 frames with five widgets. Over 10% late while other work saturated the CPU |
| 9 | No permissions needed | Pass, none requested |
| 10 | Restart keeps unsaved work safe | Logic tested. **Not tried with a real unsaved document** |
| 11 | Theme switch under 200 ms, readable labels | Pass, 22 ms. Contrast covered by tests |
| 12 | Badges match within 3 s | Values matched. Delay not timed |

## Needs a person

- Turn on "Replace Apple's Dock", then quit Tide. Repeat with a force quit.
- Open a full-screen app: Tide should not appear over it.
- Look at the glass in the Clear theme. Automated pictures cannot draw it.
- Drag an app in from Finder, and a file onto Trash.
- Spotify icon with the real app. Only a simulated signal was tried.
- Widgets: the Calendar and Music permission prompts, the Join button on a real event, and controlling a real song. Checked so far with example data only.
- Open at login, after a real restart.
- A real new message making an icon hop, a real song colouring the glow, and an app dozing after real hours. The rules are tested, and the looks were checked with example data.
- The share card's Copy, Save and Share buttons.

Reactions and moods (23 December 2026): a real 1.4 GB test app quitting showed the steam and "1.3 GB freed". 1 of 1,570 frames was late with the glow and rain on. Their cost in the system's drawing process was too small to tell from normal variation.

Art styles and the Dock cat (23 December 2026): checked with pictures of the running Dock. Tide stays under 1% of a core with the cat. While the cat walks, the system's drawing process uses about 11% of a core more (13 to 17% against 2.7%), so walks are short and rests last 18 to 80 seconds. A sitting cat costs nothing measurable. A napping cat could not be measured cleanly, because other work was drawing at the time. 0 of 444 frames were late with the cat out and the pointer sweeping.

Mission Control (23 December 2026): macOS shows Apple's Dock there even while it is set to hide, on top of Tide. Tide now sits one window level higher (checked with a window list during Mission Control), and shrinks Apple's Dock to the smallest size while replacing it. The size restore is tested on a throwaway settings domain. Seen on the real Dock: only Tide shows in Mission Control, and quitting Tide brought back the original size and settings.

Animals (23 December 2026): two elephants and a tiger walked, napped, ran from simulated 🔥 apps and settled on separate spots. 1 of 591 frames was late with all three out and the pointer sweeping. Tide used about 1.3% of a core while they walked and nothing measurable while they rested. The system's own drawing cost was too noisy to compare.
