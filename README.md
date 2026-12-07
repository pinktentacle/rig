# rig

Two TB-303s, a TR-808 and a TR-909, on a grid. Four machines, 32
patterns each, one tempo. Made to be easy: every step is a key, every
knob two turns away.

A grid is needed.

![a TB-303's panel while it plays: cutoff and resonance lit, on E2 and E3](screenshots/playing.png)
![the TR-909's panel: a column of bars for each voice, the bass drum's lit](screenshots/drums.png)
![the menu, K3: the bank, rec, new notes, clear notes, undo, length and more](screenshots/menu.png)

## Play

| | |
|---|---|
| K2 | play / stop |
| K3 | the menu (see *The menu*), and back |
| E1 | walks the machine's panel |
| E2, E3 | the two knobs lit |

**The grid's bottom row** is the same everywhere:

| keys | |
|---|---|
| 1 to 4 | the machine shown: 303 A, 303 B, 808, 909. A drum machine's key again: its other voices (the key blinks). On the song's page: back to the machine |
| 5 to 8 | each machine on or muted |
| 9 to 16 | the eight patterns of the machine shown, in its bank: the one playing bright, the one asked for blinking, those with notes half lit |

- tap a pattern: the machine plays it from the next bar (at once when
  stopped), from its first step;
- hold a pattern and tap another: copied there. Into another bank: hold
  it, turn the menu's *bank*, tap.

Above the bottom row, the steps of the machine shown. A step's key acts
when it is let go (see *Motion*: a step held).

**Patterns.** 32 a machine, as on ReBirth: four banks of eight, A1 to D8.
The bank the bottom row shows is the menu's first line; it follows the
pattern playing when that changes. The header shows the machine, its
pattern, the one asked for after `>`, and in brackets the bank shown when
it is another.

A pattern is 1 to 16 steps long (the menu's *length*). Shorter than 16, it
goes round with its own length, over the bar lines, until another pattern
starts (as ReBirth's). The steps past its length stay, dimmed, not played.
Each pattern follows the swing or not (the menu's *swing*).

**The menu** (K3, and K3 again to leave it): E2 picks a line, E3 changes
it. A line that does something does it when E3 is turned. *new notes*,
*clear notes* and the *erase* lines ask for a second turn (*E3 again* on
the screen): a slip loses nothing.

| line | |
|---|---|
| bank | A to D: the patterns the bottom row shows |
| rec | the knobs' motion, and the song (see *Motion*, *The song*) |
| new notes | random notes in the pattern shown; its moves, length and swing stay |
| clear notes | the same, without notes |
| undo | the pattern as it was before the last new notes, clear, copy over it or moves erased |
| length | the pattern shown: 1 to 16 steps |
| swing | it follows the swing, or plays straight |
| erase moves, lit | the moves of the two knobs lit, in the pattern shown (in song mode: in the song) |
| erase moves, all | all of them |
| song page | the song on the grid (see *The song*) |
| tempo, swing amount, level | the rig's |

On the song's page the menu has the song's lines instead of the
pattern's: *copy the loop* (in after itself), *delete the loop*, *erase song
moves*, *empty the song*.

**A 303:** a column per step.
- rows 3 to 7 are the scale's five notes, row 7 the lowest. Tap a note
  once, then again for an octave up, a third time for a rest;
- row 2 slides into the next step;
- row 1 accents.

**A drum machine:** a row per voice, a column per step; row 7 accents the
step. The 808's rows are bd, sd, cp, ch, oh, cb, and, its key tapped
again, lt, mt, ht, rs, cy. The 909's are bd, sd, cp, ch, oh, rd, then lt,
mt, ht, rs, cr.

**Knobs:** the screen shows every knob of the machine, and E1 walks them.
- **303:** its eight knobs in a row, two lit at a time: cutoff and
  resonance, env mod and decay, accent and tuning, waveform and volume.
  In the parameters: the transpose (303 B plays an octave up).
- **808 and 909:** a column per voice, a bar per knob, the voice's level
  first; the last column is the accent and the volume. E1 walks the
  voices' knobs: E2 is always the voice's level (the volume in the last
  column), E3 the knob lit. The 808's conga, claves and maracas switches,
  and its model (light or circuit, see *The sound*), are in the
  parameters.

**Controllers.** They follow the screen: the machine shown and the voice
lit. rig finds each by the name it gives, nothing to set up.
- **arc:** its four rings are the lit voice's knobs, its level first (the
  909's bass drum: level, tune, attack, decay), or the lit half of a 303
  (cutoff, reso, env mod, decay; or accent, tuning, waveform, volume). The
  rings show the values.
- **Midi Fighter Twister:** a column per voice, its level on top, four
  voices a bank (three banks for the 808 and the 909). On a 303, both
  303s at once: A on the left, B on the right. The rings show the values;
  pressing a knob lights it on the screen and on the arc.
- **16n:** faders 1 to 4 are the four machines' volumes; 5 to 16 the
  machine shown, a drum machine's voice levels or a 303's eight knobs. A
  fader takes over once it reaches the knob's value, so nothing jumps.
- **any other MIDI controller:** norns' own PARAMETERS > MAP.

**Motion.** Each pattern keeps its knobs' moves, and plays them back with
its notes.
- **rec:** turn the menu's *rec* on (*rec* shows on the screen), play, and
  turn knobs: their moves are written into the pattern their machine
  plays, from E2 and E3, an arc, a Twister, a 16n or a mapped controller.
  Only where the hand moves: the rest of the loop keeps what it had. Turn
  *rec* off to stop writing. Tempo, swing, the level and the settings in
  the parameters do not move.
- **a step held:** hold a step's key and turn a knob of the machine shown:
  that step alone takes the value, and the knob is back to its own after
  it. Playing or not, rec or not. A line over the steps shows where the
  knobs lit are set so.
- **back:** a knob moved by hand is the hand's while it moves, and the
  pattern's again after.
- **erase:** the menu's *erase moves*: the two knobs lit, or all, steps
  held included (the notes stay). *undo* brings them back.
- A dot over a knob: it moves in this pattern. Copying a pattern copies
  its moves; new notes and clear keep them, and its length and swing.
  They are saved with the patterns.

Six points a step, played from Lua a little ahead of the step: not to the
sample as the notes are.

## The song

A song is a list of bars: in each, which pattern each machine plays, and
whether it is heard. The menu's *song page* puts it on the grid; a
machine's key leaves it, to that machine.

| rows | |
|---|---|
| 1 to 4 | 303 A, 303 B, 808, 909: a column a bar, 16 a page. Lit: heard, brighter for a later bank |
| 5 | the bars of the song; the one playing bright, the loop half lit |
| 7 | the pages: 16 bars each, 256 bars in all |

**Playing it.** Tap a bar (row 5): the song plays from it, at once when
stopped, from the next bar when playing. The header says `song` and the
bar. Play and stop (K2) keep to the song, from the bar it stopped in. A
pattern tapped on the bottom row, rec off, leaves the song: each machine
goes on with the pattern it plays, and a machine the song had silent is
muted. At its end the song starts again, or at its loop.

**Writing it by hand.**
- tap a cell: the machine heard or silent in that bar. Past the song's
  end, the song reaches it (the bars between are its last bar again);
- hold cells: the bottom row shows their machine's patterns (the first
  cell's lit); tap one: they play it. Another bank: the menu's *bank*;
- hold a cell and tap others in its row: they take it;
- hold a bar and tap another (row 5): the loop between them; the same
  again, no loop;
- the menu: *copy the loop* puts its bars in again after it, *delete the
  loop* takes them out, *empty the song* empties it.

**Writing it by playing.** Turn the menu's *rec* on, tap bar 1 of an empty
song: it starts with what plays now, mutes included. Then play: everything
goes in.
- a pattern on the bottom row: from the next bar, until the next change
  already there;
- a mute: heard at once, written from the nearest bar line;
- knobs: the song's own long moves, over the bars, not the pattern's;
- past the song's end, rec on, the song grows.

**Its moves.** In a bar where the song moves a knob, its moves cover the
pattern's moves of that knob; a step's lock still holds. In song mode the
menu's *erase moves* lines erase the song's moves (the knobs lit, or all);
on the song's page, *erase song moves* erases all of them.

E1 turns the song's pages. The song is saved with the patterns. No tempo
changes in a song: the tempo is the rig's.

The scale and the 303s' root are in the parameters too. The patterns are
saved as you edit them, and the knobs when the script stops. At the first
start, a demo is in A1 to A4.

## The sound

- **303s:** TB303, the TB-303's main board, part by part, from
  [Lemus](https://github.com/lemus-dev/lemus)'s model, fitted to a real
  unit.
- **808**, two models, the same knobs:
  - **light**, the one rig starts with: the drum voices of
    [iO-808](https://github.com/vincentriemer/io-808), Vincent Riemer's
    browser TR-808, calibrated to Lemus's 808 (IO808). A busy beat costs
    a few % of CPU.
  - **circuit:** TR808, the TR-808's voicing board run as its circuit
    (Lemus's solver), fitted to a real unit. Closer to the 808, the bass
    drum most of all, but a busy beat costs ten times what the light one
    does.
- **909:** the drum voices of [ER-99](https://github.com/matthewcieplak/er-99),
  Matthew Cieplak's browser TR-909, calibrated to recordings of a real
  909 (ER99). Its hats, crash and ride play ER-99's samples, in
  `samples/`. If recordings of a 909 by Rob Roy are in
  `~/dust/audio/tr909-rr/`, the hats and the ride play those instead.

The sequencer runs in SuperCollider, to the sample, swing included; the
script sends it the patterns.

## Install

rig needs a UGen that SuperCollider does not have, TB303, and TR808 for
the 808's circuit model.

- **norns-js** (0.1.18 or later): open the scripts store (the bag button,
  top right), find it on the *made for norns-js* shelf, press **get**,
  then **restart** when the page asks. TB303 and TR808 are in its server.
- **norns**: in maiden, `;install https://github.com/pinktentacle/rig`,
  then the two UGens compiled for norns, as plugins (their sources are in
  [norns-js's `gear/`](https://github.com/pinktentacle/norns-js/tree/main/gear)),
  then SYSTEM > RESTART once so its engine is loaded.

The script brings its SuperCollider classes in `lib/`: TB303, TR808, IO808
and ER99. Do not install another copy of them alongside: two copies of a
class stop SuperCollider from starting.

## Licence

AGPL-3.0, as Lemus's TB303 and TR808 (`LICENSE`). `lib/ER99.sc` and
`samples/` are GPL-3.0, as ER-99 (`LICENSE.GPL`). `lib/IO808.sc` is MIT, as
iO-808 (`LICENSE.MIT`).
