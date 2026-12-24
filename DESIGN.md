# How Duskshell looks, and why

## The idea
The hour after sunset has two halves. Above the horizon the sky is a deep, cool blue and still has light in it. Below it the ground is dark and warm. Between them lies one thin line of last light.

A terminal on a phone has the same two halves: what you **read** (above) and what you **press** (below). So the app is built like that evening:

* **Sky**, cool blue: the text of the server, the list of servers. Nothing else lives here.
* **Ground**, warm dark plum: everything for the fingers. Key row, mini keyboard, buttons at the bottom.
* **Horizon**, a line two points high between the two. It is the only place with a colour gradient in the whole app.

## The one memorable detail
**The last light stands under your cursor.** The brightest point of the horizon line follows the column in which you type. It also says how the connection is, so no extra lamp or badge is needed:

| Horizon | Meaning |
|---|---|
| light under the cursor | connected |
| light wanders from side to side | connecting, or connecting again |
| no light, only the grey line, plus words | not connected |

The keyboard sinks below the horizon when it is hidden, and only the line and a narrow strip with the button remain. The icon tells the same story: a terminal cursor going down like the sun.

With "Reduce motion" the light stays in the middle and does not wander. The state is always written in words too, never only shown as light.

Everything around this detail stays quiet: no shadows, no cards, no second gradient.

## Colours
| Name | Hex | Where |
|---|---|---|
| Sky | `#141C30` | terminal, lists |
| Lift | `#1E2840` | fields and groups on the sky |
| Ground | `#271E2C` | everything below the horizon |
| Key | `#3D3045` | a key |
| Pressed | `#5B4965` | a key under the finger, the unlit line |
| Moon | `#EFE8DD` | text |
| Mist | `#AAB4CD` | quieter text on the sky |
| Hint | `#8E9BB9` | examples in empty fields |
| Heather | `#C3B2C6` | quieter text on the ground |
| Glow | `#FFB48C` | the light: cursor, what can be tapped, what is switched on |
| Rose | `#EE8E9E` | outer part of the light |
| Venus | `#93CBDA` | links and advice |
| Marked | `#3C5080` | marked text |
| Warning | `#FF9A98` | errors, deleting |

Why two dark tones of different warmth and not one: the eye finds the keys without borders and shadows, and the dark keyboard of the iPhone, which takes on the colour behind it, sits on the plum as if it belonged there.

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

## Type
* **Large titles:** the system font in its *expanded* width, semibold. Wide and low, like a landscape. Only for the title of a screen.
* **Everything else that is said in words:** the system font. It follows the size that somebody has chosen on the phone and has proper Cyrillic.
* **Everything that a machine reads:** JetBrains Mono, bundled (names of users, addresses, fingerprints, keys, the terminal). The variant without ligatures, because in a terminal every character must stay in its own cell.

Scale outside of the terminal: large title, headline, body, footnote. Four steps, no more.

## Layout
Left aligned everywhere. A phone is held in one hand: what one presses often lies at the bottom.

Servers:
```
 (gear)                     +
 Servers                         <- wide title
 Web server             open     <- one tap connects
 root@203.0.113.5
 ---------------------------
 Database                ...
 ina@db.example.org:2222
 ---------------------------

 ========= horizon =========
 Try it without a server         <- ground: what one can do here
 Practice on the phone
```

Terminal, typing:
```
 <     Web server         ...
 root@web:~# tail -f _

                          (v)    <- only when scrolled up
 ====== light ==============
 esc tab ctrl alt ^ v < > |  [mini] [hide]
 [ keyboard of the iPhone     ]
```

Terminal, reading. The title goes too, only one narrow strip stays:
```
 root@web:~# tail -f log
 ...
 ...
 ====== light ==============
 Web server             [show]
```

Mini keyboard, lower than the iPhone keyboard. Every combination says in a word what it does:
```
 esc tab ctrl alt ^ v < > |  [abc] [hide]
 ^C stop   ^D log out  ^Z pause  ^R search  ^L clear
 ^A start  ^E end      ^W word   ^U line    ^K rest
 Home  End  PgUp  PgDn  Ins  Del
 { } [ ] < > $ & * ; : ' " \ ...     (swipe)
 F1 F2 F3 F4 F5 F6 F7 F8 ...         (swipe)
```

## Keys
* The whole height of the row can be hit, not only the drawn key.
* `ctrl` and `alt` have three clearly different faces: plain, **outlined in light** (for the next key), **filled with light and underlined** (stays on). Shape and not only colour, and VoiceOver says it.
* A key answers when the finger goes down, by colour and a light tap in the hand. The fingers must not wait for the screen.

## What was left out
A theme shop, transparency, animated start, sounds, badges, a tab bar. Whoever opens a terminal wants to be in the terminal.
