# How Duskshell looks, and why

## The idea
The hour after sunset: one deep, quiet blue from edge to edge, and one thin line of last light. Somebody reads long terminals on it, often in the dark, with one hand. So there is **one dark tone** for everything, what lies on it is only a little lighter, and colour is kept for the text of the server and for what can be pressed.

Version 0.1 had two tones, a blue sky and a plum ground. On a phone in the hand the two halves looked like two apps. Now the light alone says where the text ends and the keys begin.

## The one memorable detail
**The last light stands under your cursor.** The brightest point of the horizon line follows the column in which you type. It also says how the connection is, so no extra lamp or badge is needed:

| Horizon | Meaning |
|---|---|
| light under the cursor | connected |
| light wanders from side to side | connecting, or connecting again |
| no light, only the thin line, plus words | not connected |

The icon and the tile of every server tell the same story: a terminal cursor going down like the sun. While a server is being connected the same light runs around its tile.

With "Reduce motion" the light stays in the middle and does not wander, the ring stands still. The state is always written in words too, never only shown as light.

## Rules
1. **One ground.** Terminal, key row, panel and lists have the same colour. No second tone, no pictures, no glass of our own.
2. **Surfaces are a little lighter, never outlined.** Cards, keys, fields: 1.1 to 1.4 to 1 against the ground. What is chosen or pressed is one step lighter again. No shadows.
3. **Round corners that fit into each other:** card 20, tile 12, key 9, bars and pills completely round.
4. **The accent means "you can press this" or "this is on".** In the row above the keyboard the letters themselves have it, so they need no boxes.
5. **The only gradients** are the light on the horizon and the fading of what scrolls away under a bar.
6. **The text gets the height.** No title bar above a terminal. What it did lies behind the small bars at the top.
7. **Nothing jumps.** The panel takes the place of the keyboard in exactly the same height.

## Colours
| Name | Hex | Where |
|---|---|---|
| Night | `#141C30` | the ground of everything |
| Card | `#1F2942` | cards, groups, fields |
| Key | `#222D47` | a key, a round button |
| Pressed | `#334162` | under the finger, and what is chosen |
| Line | `#2F3B5A` | thin lines, the horizon without light |
| Moon | `#EFE8DD` | text |
| Mist | `#AAB4CD` | quieter text |
| Hint | `#929FBD` | examples in empty fields |
| Glow | `#FFB48C` | the light: cursor, what can be tapped, what is switched on |
| Rose | `#EE8E9E` | outer part of the light |
| Venus | `#93CBDA` | links and advice |
| Marked | `#3C5080` | marked text |
| Warning | `#FF9A98` | errors, deleting |

The tiles of the servers have seven colours of one evening, a new server gets the one that is there least often. The sign on them is always night.

Why not black: with pure black, thin bright letters bleed on an OLED screen in the dark and moving text smears. The blue is dark enough for the night and still a colour by day.

Every pair of text and ground that the app uses reaches at least 4.5 to 1. A test calculates it from the same file from which the app takes its colours (`App/Logic`). For the text of programs the terminal itself lifts colours that would fall below that.

### The sixteen terminal colours
Soft, equally bright, none of them shouting. "Bright black", which many programs use for side remarks, is readable here (5.5 to 1), because that is what most dark themes get wrong.

| | normal | bright |
|---|---|---|
| black | `#2A344E` | `#8592B2` |
| red | `#F58A8E` | `#FFABAA` |
| green | `#9CCB93` | `#B9E2AE` |
| yellow | `#EFC27C` | `#FFDA9E` |
| blue | `#8FB4F2` | `#B4CDFF` |
| magenta | `#D7A0E0` | `#EBC0F1` |
| cyan | `#83CBD0` | `#A9E4E6` |
| white | `#D9D5CC` | `#FFFBF2` |

## Themes
Only the terminal and what surrounds it (row, panel, small bars, horizon, the words about the connection) wear a theme. The lists and forms stay in the evening of the app, also under a light theme.

Dusk is the first one. Three more are ours: Daylight, Green on black, Amber on black. The others belong to their authors, with their exact colours, see [THEMES.md](THEMES.md). The colours of keys, tabs and small grey words are not picked by hand for each theme but mixed from its ground and its text (`Look`), and lifted until they reach 4.5 to 1 on every surface on which they stand. Under a light theme the keyboard, the clock and the battery become the light ones.

## Type
* **Large titles:** the system font in its *expanded* width, semibold. Wide and low, like a landscape. Only for the title of a screen.
* **Everything else that is said in words:** the system font. It follows the size that somebody has chosen on the phone.
* **Everything that a machine reads:** JetBrains Mono, bundled (names of users, addresses, fingerprints, keys, commands, the terminal). The variant without ligatures, because in a terminal every character must stay in its own cell.

## Layout
Left aligned everywhere. A phone is held in one hand: what one presses often lies at the bottom.

Servers. A tap connects, and the terminal comes when it is ready. Until then one stays here:
```
 Servers                    (+)

 [tile] Web                 ...
        root@203.0.113.5
 (tile) Games                      <- a light runs around it
        Connecting...
 [tile] Home                 !     <- a tap says why
        Wrong name or password

 [ --- ] Try it without a server

        ( Servers  Open  Settings )
```

Terminal, typing:
```
            - == -                 <- one small bar for each terminal
 root@web:~# tail -f _


                          (v)      <- only when scrolled up
 ------ light --------------
 esc tab ctrl alt / | ~ - ^C  (::) [hide]
 [ keyboard of the iPhone     ]
```

With suggestions:
```
 root@web:~# screen -x _
 (work) (games)                    <- as wide as their words, at most three
 ------ light --------------
 esc tab ctrl alt / | ~ - ^C  (::) [hide]
```

The panel, where the keyboard was:
```
 ------ light --------------
 ( Keys  Commands  History  Themes ) (keyboard)
 [ Arrange      ]  [ Password     ]
 esc  tab  ctrl alt    /  |  ~  -
 ^C   ^D   ^Z   ^R     <  ^  v  >
 Home PgUp PgDn End    ...            (scrolls)
```

Terminal, reading: the row goes too, only one narrow strip with the name and the button that brings the keyboard back.

## Keys
* The whole height of the row can be hit, not only the drawn letters. In the panel the gaps belong to the keys.
* `ctrl` and `alt` have three clearly different faces: plain, **outlined in light** (for the next key), **filled with light and underlined** (stays on). Shape and not only colour, and VoiceOver says it.
* A key answers when the finger goes down, by colour and a light tap in the hand. The fingers must not wait for the screen.
* The key that pastes appears in the row only while something new lies on the clipboard.

* **Suggestions** are pills on the ground of the keys. What stands on the prompt already is quiet, what the tap adds has the accent. They lie over the last rows and take no room of their own. If the line that is typed stands down there, the whole text moves up by those rows once and then stays, so nothing jumps while they come and go. A program for the whole screen gets the whole height back.

## Movement
Short and quiet, about a third of a second, always the same curve: the chosen tab glides, a card gives way under the finger, the neighbour comes in from its side, the panel lies there when the keyboard slides away. With "Reduce motion" nothing moves, it only changes.

## What was left out
Transparency of our own, an animated start, sounds. Whoever opens a terminal wants to be in the terminal.
