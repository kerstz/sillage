# Design

The window should look at home on a desktop and leave the attention to the
covers. Its name, icon and drawings are its own: no logo, font, icon or picture
of Apple or of Cider is used. The dark ground, accent, radii and pace of motion
are matched to [Cider](https://cider.sh), as a style reference.

## Brand

| Part | File | Note |
| --- | --- | --- |
| Icon | `assets/icon.svg`, `icon.png` | a S that opens into two trails, as the wake of a boat: *sillage* in French |
| Wordmark | `assets/wordmark-dark.svg`, `-light.svg` | Inter SemiBold saved as shapes, so that it looks the same everywhere |
| Card for shared links | `assets/social.svg`, `social.png` | 1280 by 640; icon, name, one line; no screenshot, so it does not age |

The icon keeps the dark ground of the window, so that it is not taken for the
icon of another music player. Its hairline edge keeps it visible on a dark page.
Keep a quarter of its width free around it.

## Tokens

They are all in `quickshell/sillage/Theme.qml`, and the parts are in `ui/`.

| What | Values |
| --- | --- |
| Accent | `#fa2d48`, in both themes |
| Ground, sidebar, raised | `#121212`, `#1a1a1a`, `#242424` dark; `#ffffff`, `#f5f5f7`, `#ffffff` light |
| Text sizes | 11, 13, 15, 20, 28, 34 |
| Radii | 10 for covers, rows and fields; 16 for panels; the pill |
| Spacing | multiples of 4 |
| Motion | 150 ms, easing out |
| Font | the system's own; no font is shipped |

The accent has a contrast of 4.9 to 1 on the dark ground and 3.8 to 1 on white:
enough for icons and lines, not for small text on white.

## Rules

- The accent is for icons, what plays, the focus and the progress. It never
  colours a text.
- One main button per page. It is black or white, not the accent.
- An empty page says what is missing and offers at most one thing to do.
- Every control is reached with the keyboard and shows its focus.
- `SILLAGE_MOTION=0` stops the transitions.
- Words are separated by a comma or by space, never by a middle dot. No spaced
  capitals, no coloured side borders, no gradient borders, no dots before a
  label, no text that appears out of a blur.

## Why each effect is there

| Effect | Reason |
| --- | --- |
| Shadow under the large cover and the player | they sit above the page, which scrolls under the player |
| Blurred cover behind the song | it ties the page to the album; a 62 % black veil keeps the text readable |
| Fade above the player | a row is never cut in the middle of a word |
| Faint stripe on every other row | the eye goes from a title to its length on a wide window |
| Bars on the playing row | they find the song in a long list, and stop when it is paused |
| Distant lyrics lines dimmed | the line being sung is found at a glance |

## Pictures

`demo/run.sh` shows the window without an account.
`scripts/regenerer-visuels.sh` rebuilds everything in `assets/`, with a
stand-in engine and invented data, on a virtual screen. `brand` or `shots` as
first argument does one half. The variables at the top of `demo/capture.sh`
show other states: another size, French, signed out.

## Still to do

- Retake the screenshots after the next change of the window's layout.
- Upload `assets/social.png` as the social preview in the repository settings.
  GitHub offers no command for it.
- Look at the blur and the motion on a Wayland session with a graphics card.
