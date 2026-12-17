# shingle

![the opening](screenshots/opening.png)

The sea on a beach of pebbles, seen in section: you stand on the crest
of the bank, the waves come in from the left, break, and their water
runs up the stones, stops, and comes back down, rolling the pebbles with
it in that long grating roar that belongs to shingle beaches. Every
collision of two pebbles is a grain of sound, and how many there are, how
high and how loud, comes from the water's flow and the stones' size.
Change the waves, the tide, the stones (gravel hisses, cobbles knock);
throw a stone into the sea, skim one, call a big wave; walk along the
shore and hear the shingle under your feet.

## Install

- **norns-js**: open the scripts store (the bag button, top right), find it on the *made for
  norns-js* shelf, press **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/shingle`,
  then SYSTEM > RESTART once so its engine is loaded.

## Play

| | |
|---|---|
| E1 | the tide, low to high |
| E2 | the waves, from calm to a storm |
| E3 | the stones, from gravel to cobbles |
| K2 | throw a stone into the sea |
| K1 + K2 | skim one (you go down to the water's edge) |
| K3 | a big wave |
| K1 + K3 | where you stand: on the crest, at the water's edge |
| K1 + E1 | page: the beach, the bay |

The first page is the beach in section. The sea is on the left, the bank of
stones rises on the right, and the small figure on the crest is you.

![the swash running up a beach of pebbles, and a stone thrown](screenshots/beach.png)

The stones also shape the bank: gravel lies gentle and cobbles stand steep, as
in the picture, where the stones are cobbles. Here you have gone down to the
water's edge to skim a stone.

![a steep bank of cobbles: you have gone down to the water's edge to skim a stone](screenshots/cobbles.png)

**The bay** shows the shore from above, the swell's crests coming in, the
swash running up the stones all along. There E2 turns the swell's
direction, E3 its period, and holding K2 or K3 walks you along the shore,
left or right, on the stones.

In the picture, the sea is at the top and the stones at the bottom. Each line
coming down from the top is a wave crest, and here the swell comes in at an
angle, so each wave reaches the shore from one end to the other. The speckled
band along the shore is the swash running up the stones. The oval is you,
seen from above. The small line at the top right shows the swell's direction.

![the bay from above: the swell comes in at an angle, so each wave breaks along the shore from one end to the other](screenshots/bay.png)

## How it plays

**The waves** come in sets, as swell does, bigger and smaller in turn
(*they come in sets* in the parameters); each breaks at the foot of the
stones and its bore runs up the face. How far it runs comes from Hunt's
formula: the wave's height times the surf similarity number (the slope
of the beach over the steepness of the wave), capped as steep gravel
beaches cap it. The water slows as it climbs, stops, and runs back down,
faster and faster, but less of it each moment, because on a beach of
stones much of it drains into the beach; the coarser the stones, the
quicker. When a new wave runs up into the last one's backwash, the two
meet in a burst of turbulence.

**The stones.** Where the water moves fast enough to lift a stone of a
given size, stones of that size roll: Shields' criterion, the shear of
the flow on the bed against the stone's weight in water, made easier
downhill and harder uphill by the slope, and only where the water covers
the stone. Each stone rolling knocks into another about once every
diameter it travels. So small stones move in every swash, big ones only
in the strongest backwash, and the sound follows: fine gravel sizzles
almost all the time, cobbles knock now and then, hard. The beach's slope
follows the stones too, as real beaches do: gravel lies gentle, cobbles
stand steep, and when you change the stones the bank slowly reshapes.

**The sound of a collision.** Two stones in contact for the time Hertz's
theory gives (proportional to their radius), radiating only above the
frequency where they stop being small beside the wavelength (also as one
over the radius): a click a couple of cycles long around 140 / d hertz,
d in metres, about 2 kHz for a pebble of 7 cm and 14 kHz for a
centimetre of gravel, much as measurements of the noise of moving
gravel find. The engine plays up to 2400 collisions a second one by one,
each with its own size, strength and place; the rest, often tens of
thousands a second in a backwash, are played as the noise they add up to,
in their band and with their power. Flint rings now and then where
granite only clacks (*the stones*).

**Around them**: the waves breaking (the thump of the lip, the crash, the
cloud of bubbles they drive under), the foam of the uprush (bubbles
bursting, a hiss), the gurgle of air coming out of the stones as the
water sinks into them, and the rest of the shore further off. You hear
three stretches of the beach, to your left, before you and to your
right; when the swell comes in at an angle each wave breaks along the
shore from one end to the other, and the roar travels across.

**Stones thrown into the sea** go in with a splash and the bubble the
cavity pinches off, which rings at Minnaert's frequency for its size and
rises as it goes up. **Skimmed**, a stone touches the water again and
again, losing speed each time, the touches closer and closer, until it
goes in.

**Grid** (optional; 64, 128 or 256): all its rows but the last two are the
beach in section, the sea on the left: the water, the foam, the stones
moving. Press the sea and a stone lands there; press the stones and you
step there. The row under it chooses the stones, from gravel to cobbles;
its last two keys skim a stone and call a big wave. The bottom row
chooses the waves, from calm to storm; its last two keys lower and raise
the tide.

**MIDI**: every key throws a stone into the sea, the lower the bigger
(its bubble rings lower), the harder the further. CC 1 the waves, CC 2
the stones, CC 3 the tide, the sustain pedal a big wave.

## Parameters

- **the sea**: the waves, their period, the swell's direction, the tide,
  whether they come in sets
- **the beach**: the stones, mixed or sorted, granite or flint, where you
  stand
- **the sound**: the stones, the waves breaking, the foam, level
- **midi**: device, channel

## Licence

MIT. The engine and the images (drawn by `tools/shingle/scene.py`) are
this script's own.
