# Design

The window should look at home on a desktop and leave the attention to the
covers. Its name, icon, accent and drawings are its own: no logo, font, icon or
picture of Apple is used.

## Tokens

They are all in `quickshell/sillage/Theme.qml`, and the parts are in `ui/`.

| What | Values |
| --- | --- |
| Accent | `#ff5533` dark, `#e0431f` light |
| Ground and sidebar | `#18181a` and `#212124` dark, `#ffffff` and `#f5f5f7` light |
| Text sizes | 11, 13, 15, 20, 28, 34 |
| Radii | 6 for small covers, 10, 16, and the pill |
| Spacing | multiples of 4 |
| Motion | 150 and 250 ms, easing out |
| Font | the system's own |

## Rules

- The accent is for icons, what plays, the focus and the progress. It never
  colours a text, because small text would fall under a contrast of 4.5 to 1.
- One main button per page. It is black or white, not the accent.
- An empty page says what is missing and offers at most one thing to do.
- Every control is reached with the keyboard and shows its focus.
- `SILLAGE_MOTION=0` stops the transitions.

## Why each effect is there

| Effect | Reason |
| --- | --- |
| Shadow under the large cover and the player | they sit above the page, which scrolls under the player |
| Blurred cover behind the song | it ties the page to the album; a 62 % black veil keeps the text readable |
| Fade above the player | a row is never cut in the middle of a word |
| Faint stripe on every other row | the eye goes from a title to its length on a wide window |
| Bars on the playing row | they find the song in a long list, and stop when it is paused |
| Distant lyrics lines dimmed | the line being sung is found at a glance |

`demo/run.sh` shows the window without an account, and `demo/capture.sh`
rebuilds the pictures. The variables at the top of that script show other
states: another size, French, signed out.
