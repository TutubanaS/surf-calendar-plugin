/* What to take, for every kind of day. Edit this file: the forecast page and the overview in design/index.html
   both read it, nothing else needs to change. design/index.html has sliders to try any day against it.

   HOW A DAY IS JUDGED
   The page works out a few numbers for the hours you would be out (GEAR.facts lists them). Every item says, for
   the numbers it cares about, where it is at its best and where it stops working:

       fit: {size: [0.6, 1.1, 2.0, 2.8]}
                    |    |    |    '-- from here up it does not work at all
                    |    |    '------- at its best up to here
                    |    '------------ at its best from here
                    '----------------- from here down it does not work at all

   Between "does not work" and "at its best" the item counts for a part (half-way is one half). null leaves a
   side open: [null, null, 8, 20] is "best up to 8, useless from 20". The parts of all the numbers an item
   names are multiplied, the items of a group are ranked by the result, and the first is the day's pick. When
   two are equally good, the one listed first wins, so list the more demanding choice first.

   A tap on a tile shows the whole ranking. For every item that is not the pick the page gives the reason that
   costs it most, taken from "why": {size: [said when the number is too low, said when it is too high]}. A pick
   that scores under one half is shown as "at a stretch", with that reason instead of its text.

   An item with "level" instead of "fit" always scores that much: "Leave the board at home" wins when nothing
   else reaches it. A group marked optional shows nothing unless its best item reaches one half, and a group with
   unless: 'Board' shows nothing on a day when the Board group's pick is its "level" item.

   "art" picks the little drawing (design/gear-view.js draws it):
     surfboard  {board: [length 0..1, width 0..1, 'pin' | 'round' | 'squash' | 'swallow']}
     skis       {skis: width 0..1}          snowboard  {snowboard: 'twin' | 'directional' | 'powder'}
     an icon    {icon: 'suit' | 'shorts' | 'wax' | 'leash' | 'sun' | 'ear' | 'smile' | 'none' | 'goggles' | 'jacket'}

   What a pick says about the day: "day" is a list of [when, sentence], and the first whose numbers hold is told, before the
   item's own text. when: {onshore: [14, null]} means 14 or more, {size: [null, 0.3]} under 0.3; {} always holds. {wind} in a
   sentence stands for that number (one to a sentence: the app translates it by its pattern). "Leave the board at home"
   tells the first two that hold: a reader who is told to stay ashore wants to know why. A group can have a "day" of its own
   for whatever is picked in it.

   "shine" is one day an item was made for, in the same numbers: the stage beside the ranking (design/ride.js) shows it
   on that day, and "shines" is the sentence said there. On those numbers the item has to come out first (tests/gear_check.mjs).

   These are rules of thumb for an average surfer or skier who has done it for a few years. They were reasoned
   out, not measured: change them where your own days say otherwise. */
window.GEAR = {
  // Every number the ranking can use: [what it is called, unit, a scale of words (or null), how the pop-up says it].
  // In the last one % stands for the number, or for the word from the scale: "waves chest high", "12 s apart".
  facts: {
    // What breaks at the beach, with the swell's direction and period already in it: the forecast's "Surf m", put on one
    // scale for every coast (metres at sea of an 8-second swell; the page converts the ocean coasts, whose own scale is
    // 12 seconds). The scale reads: below 0.3 m "ankle high", below 0.6 m "knee high", and so on.
    size: ['waves at the beach', 'm', [[0.3, 'ankle high'], [0.6, 'knee high'], [1.0, 'waist high'], [1.4, 'chest high'], [1.9, 'head high'], [2.8, 'overhead'], [null, 'well overhead']], 'waves %'],
    period: ['time between waves', 's', null, '% apart'],
    // How hard the waves push a board along: see derive below. In metres, like the size it comes from.
    push: ['push', 'm', [[0.4, 'next to no'], [0.8, 'weak'], [1.3, 'fair'], [2.0, 'solid'], [null, 'heavy']], '% push'],
    onshore: ['wind from the sea', 'kn', null, '% from the sea'],        // the part of the wind that blows onto the beach: it crumbles the faces
    cross: ['wind along the beach', 'kn', null, '% along the beach'],    // the part along the beach: chop and drift
    offshore: ['wind from the land', 'kn', null, '% from the land'],     // the part from the land: clean faces, but hard work when strong
    wind: ['wind', 'kn', null, 'wind %'],                                // all of it: a big board is a sail
    water: ['water', '°C', null, 'water %'], air: ['air', '°C', null, 'air %'], sun: ['sun', ''],
    felt: ['how cold it feels in the water', '°C', null, 'feels like %'],
    fresh: ['new snow', 'cm', null, '% of new snow'], depth: ['snow on the ground', 'cm', null, '% on the ground'], temp: ['temperature up top', '°C', null, '% up top'],
    feels: ['coldest it feels', '°C', null, 'feels like %'], gust: ['gusts', 'km/h', null, 'gusts of %'], rain: ['rain', 'mm', null, '% of rain'],
    bright: ['light', '%', [[25, 'flat'], [50, 'dull'], [75, 'fair'], [null, 'bright']], '% light']
  },
  // Numbers worked out from the others before anything is ranked.
  derive(f) {
    // How cold a session feels decides the wetsuit, and the water is only most of it. Air warmer than the water
    // helps a little and colder air costs a little (a fifth of the difference, at most 2 degrees). Wind on a wet
    // suit costs up to 2.5 degrees: nothing below 8 kn, all of it from 28 kn, and less the milder the air is
    // (nothing at 18 degrees or more). Sun is worth half a degree.
    // Push: a wave drives a board with its size and with its speed, and waves that come far apart are the fast,
    // thick ones. So the size is turned down for short-period wind waves, in step with the period under 8 seconds
    // (6 s: three quarters, never less than 0.6), and turned up for long-period swell, by the square root of the
    // period over 8 seconds (12 s: a fifth more, never more than 1.3). 1.2 m every 6 s pushes like 0.9 m, the same
    // 1.2 m every 12 s like 1.5 m. That is why an ocean coast rides a size bigger than it reads.
    if (f.size != null) {
      const t = f.period, k = t == null ? 1 : t < 8 ? Math.max(0.6, t / 8) : Math.min(1.3, Math.sqrt(t / 8));
      f.push = Math.round(f.size * k * 100) / 100;
    }
    if (f.water != null) {
      const air = f.air == null ? f.water : f.air, wind = f.wind || 0;
      const chill = Math.min(2.5, Math.max(0, (wind - 8) / 8)) * Math.min(1, Math.max(0, (18 - air) / 10));
      f.felt = Math.round((f.water + 0.2 * Math.max(-10, Math.min(10, air - f.water)) - chill + 0.5 * (f.sun || 0)) * 10) / 10;
    }
    return f;
  },
  surf: {
    title: 'What to take',
    groups: [
      // "push" decides how much board you need to get going (little push: width, foam, length), "size" how much
      // board you can still handle out there, and the wind whether there is a face left to ride.
      {label: 'Board', show: ['size', 'period', 'push', 'onshore', 'cross', 'offshore'], items: [
        {name: 'Gun', text: 'Long, narrow and heavy, for the few who know what they are doing out there. Everyone else: binoculars.',
          day: [
            [{}, 'Well overhead with long lines: the day it was made for.']], art: {board: [1, 0.3, 'pin']},
          shine: {size: 4.4, period: 15, offshore: 6},
          shines: 'Shines when it is twice your height, long and clean: the length gets you in early and holds the line down the face.',
          fit: {size: [2.8, 3.6, null, null], period: [8, 11, null, null], onshore: [null, null, 12, 26]},
          why: {size: ['Far too much board: nothing out there needs it.', null], period: ['Big, but short and stormy: a gun wants long, clean lines.', null], onshore: [null, 'Too torn up by the wind for a board this stiff.']}},
        {name: 'Step-up', text: 'A little longer and narrower than your everyday board: it gets in early and holds in steep faces.',
          day: [
            [{}, 'Overhead with {period} s between the waves: the extra length gets you in early.']], art: {board: [0.82, 0.36, 'pin']},
          shine: {size: 2.7, period: 13, offshore: 6},
          shines: 'Shines in clean waves well over your head: it gets in early, and the narrow tail holds where a shortboard lets go.',
          fit: {size: [1.8, 2.4, 3.4, 4.4], period: [6, 9.5, null, null], onshore: [null, null, 10, 24]},
          why: {size: ['Too long and stiff for waves this size.', 'Not enough board once it is this big.'], period: ['Size without power: extra length buys nothing in waves this close together.', null], onshore: [null, 'The wind has broken the faces up: nothing to draw a line on.']}},
        {name: 'Shortboard', text: 'Your everyday board. It wants some size, some push and a face to turn on.',
          day: [
            [{size: [1.9, null]}, 'Overhead with real push: your everyday board has all it needs.'],
            [{onshore: [null, 8], cross: [null, 12]}, 'Enough push and clean faces: room to turn.'],
            [{}, 'Enough push to keep it going, though the wind puts bumps in the faces.']], art: {board: [0.66, 0.42, 'squash']},
          shine: {size: 1.7, period: 11, offshore: 5},
          shines: 'Shines from about head high, with push and a clean, open face: that is what its sharp turns need.',
          fit: {push: [0.8, 1.3, null, null], size: [null, null, 2.3, 3.0], onshore: [null, null, 6, 22], cross: [null, null, 10, 22], offshore: [null, null, 22, 38]},
          why: {push: ['Not enough push to get it going: you would sink and watch.', null], size: [null, 'Too little board for this size.'],
            onshore: [null, 'Wind from the sea has crumbled the faces: a shortboard needs a wall to work with.'], cross: [null, 'Wind along the beach is tearing the faces up.'], offshore: [null, 'The wind from the land is strong enough to blow you back off the wave.']}},
        {name: 'Fish', text: 'Short, wide and flat, with two fins: fast through soft sections, at its best in small clean waves.',
          day: [
            [{onshore: [null, 8], cross: [null, 12], size: [null, 0.9]}, 'Small, clean waves: just enough push for its speed.'],
            [{onshore: [null, 8], cross: [null, 12]}, 'Clean waves with some push: it runs down the line.'],
            [{}, 'Soft waves with some bumps: its width carries you over them.']], art: {board: [0.56, 0.6, 'swallow']},
          shine: {size: 1, period: 10, offshore: 3},
          shines: 'Shines in small, clean waves with a little push: flat and wide, it flies down the line where a shortboard sinks.',
          fit: {push: [0.5, 0.7, 1.4, 2.1], onshore: [null, null, 6, 16], cross: [null, null, 10, 22], offshore: [null, null, 18, 32]},
          why: {push: ['Too little push, even for a fish: go longer.', 'These waves have real push: a fish gets skittish, a board with more rail holds.'], onshore: [null, 'Two fins slide around in this much chop.'],
            cross: [null, 'Too bumpy: two fins slide around in chop.'], offshore: [null, 'A gale from the land gets under a wide, flat board.']}},
        {name: 'Groveller', text: 'A short board made for poor waves: wide, thick and flat, so it keeps moving through the mush.',
          day: [
            [{onshore: [8, null]}, '{onshore} kn from the sea makes the waves crumble: its width keeps you moving.'],
            [{cross: [12, null]}, 'The wind along the beach makes it bumpy: its width keeps you moving.'],
            [{}, 'Short, weak waves: its width keeps you moving where a shortboard stops.']], art: {board: [0.56, 0.66, 'squash']},
          shine: {size: 0.9, period: 7, onshore: 11},
          shines: 'Shines in weak, messy, waist-high waves: wide and thick, it keeps its speed where other short boards stop.',
          fit: {push: [0.5, 0.7, 1.2, 2.0], size: [null, null, 1.5, 2.2], onshore: [null, null, 15, 28], wind: [null, null, 20, 32]},
          why: {push: ['Barely any push: nothing to drive even this. Go longer.', 'These waves have real push: its flat, wide shape turns from help into handicap.'], size: [null, 'Too short and wide to hold in waves this big.'],
            onshore: [null, 'Too blown out, even for the board built for blown-out days.'], wind: [null, 'Too much wind to hold any board still.']}},
        {name: 'Longboard', text: 'Nine feet of glide: small waves are what it is for.',
          day: [
            [{size: [null, 0.6]}, 'Small waves: length is what gets you going.'],
            [{push: [null, 0.8]}, 'Little push in these waves: the length does the work.'],
            [{}, 'Clean and not too big: a day for long, easy rides.']], art: {board: [1, 0.56, 'round']},
          shine: {size: 0.6, period: 9, offshore: 2},
          shines: 'Shines in small, clean, gentle waves: it catches them early, and there is time to walk to the nose.',
          fit: {push: [0.12, 0.3, null, null], size: [null, null, 1.0, 1.7], onshore: [null, null, 10, 22], wind: [null, null, 12, 24]},
          why: {push: ['Nothing to ride, even on a log.', null], size: [null, 'A lot of board to steer, and to get under, at this size.'], onshore: [null, 'Chop slaps a long nose around: more work than glide.'], wind: [null, 'Too windy: nine feet of board is nine feet of sail.']}},
        {name: 'Mid-length', text: 'Seven to eight feet of easy paddling: it catches the soft ones and forgives the messy ones.',
          day: [
            [{onshore: [8, null]}, '{onshore} kn from the sea makes it messy: the extra length gets you in early.'],
            [{cross: [12, null]}, 'The wind along the beach makes it messy: the extra length gets you in early.'],
            [{push: [null, 0.8]}, 'Little push in these waves: the extra length makes up for it.'],
            [{}, 'An easy day: it catches plenty and asks little.']], art: {board: [0.8, 0.56, 'round']},
          shine: {size: 0.7, period: 7, onshore: 12},
          shines: 'Shines in soft, messy waves around waist high: it paddles in early and glides over the chop.',
          fit: {push: [0.3, 0.45, null, null], size: [null, null, 1.2, 2.0], onshore: [null, null, 14, 28], wind: [null, null, 16, 30]},
          why: {push: ['Even this will struggle: go longer.', null], size: [null, 'A lot of foam to control, and to get under, at this size.'], onshore: [null, 'Too blown out to enjoy on anything.'], wind: [null, 'This much wind grabs a big board and does not let go.']}},
        {name: 'SUP, or a swim', text: 'Flat and calm. Paddle for the view.',
          day: [
            [{}, 'No waves and little wind: flat water to paddle on.']], art: {board: [1, 0.72, 'round']},
          shine: {size: 0.05, period: 5, cross: 3},
          shines: 'Shines when there are no waves and hardly any wind: a flat sea is all it asks for.',
          fit: {size: [null, null, 0.25, 0.5], wind: [null, null, 8, 18]},
          why: {size: [null, 'There are waves to surf today: leave the paddle at home.'], wind: [null, 'Too windy to paddle around on flat water.']}},
        {name: 'Leave the board at home', level: 0.3, text: 'Nothing in the quiver suits today. Coffee, and a look at the days ahead.',
          day: [
            [{size: [null, 0.3]}, 'There are no waves to ride: ankle high at most.'],
            [{size: [null, 0.3], wind: [8, null]}, 'And {wind} kn of wind is too much to paddle around on flat water.'],
            [{onshore: [12, null]}, 'The wind blows {onshore} kn from the sea and breaks the waves up before you can ride them.'],
            [{offshore: [22, null]}, 'The wind from the land is {offshore} kn: it holds you at the top of the wave, and you paddle against it all the way back.'],
            [{cross: [14, null]}, 'The wind blows {cross} kn along the beach: bumps everywhere, and you drift the whole time.'],
            [{size: [1.9, null]}, 'The waves are overhead, so getting out through the white water is hard work.'],
            [{size: [1.4, null], period: [null, 7.5]}, 'With {period} s between the waves there is hardly a quiet moment to paddle out.'],
            [{push: [null, 0.5]}, 'The waves have too little push to carry you.'],
            [{size: [1.4, null]}, 'The waves are too big for your easy boards and too rough for the fast ones.']], art: {icon: 'none'}}
      ]},
      // The felt temperature (see derive above) against the usual ranges of each thickness.
      {label: 'Wetsuit', needs: ['felt'], show: ['water', 'air', 'wind', 'felt'],
        fallback: {name: 'Check the water first', text: 'We have no water temperature for this day.', art: {icon: 'suit'}},
        day: [
          [{water: [null, null], wind: [16, null], air: [null, 14]}, 'The water is {water} °C, and the wind makes it feel colder.'],
          [{water: [null, null], sun: [1, null]}, 'The water is {water} °C, with the sun on your back.'],
          [{water: [null, null]}, 'The water is {water} °C.']],
        items: [
        {name: 'Boardshorts', say: 'boardshorts', text: 'Warm water. A rash vest saves your chest and your shoulders.', art: {icon: 'shorts'},
          fit: {felt: [21.5, 24, null, null]}, why: {felt: ['Too cold for bare skin: you would last ten minutes.', null]}},
        {name: 'Shorty or 2 mm top', say: 'a shorty or a 2 mm top', text: 'Just enough rubber to stay out for the second hour.', art: {icon: 'suit'},
          fit: {felt: [18.5, 21, 24, 26.5]}, why: {felt: ['Too thin: fine for a quick dip, not for a session.', 'Too warm: you would cook in it.']}},
        {name: '3/2 wetsuit', say: 'a 3/2 wetsuit', text: 'The summer suit.', art: {icon: 'suit'},
          fit: {felt: [14.5, 17, 21, 23.5]}, why: {felt: ['Too thin for today: the cold is in within half an hour.', 'Too warm: you will overheat paddling.']}},
        {name: '4/3 wetsuit', say: 'a 4/3 wetsuit', text: 'The spring and autumn suit. Boots if your feet complain early.', art: {icon: 'suit'},
          fit: {felt: [11, 13.5, 17, 19.5]}, why: {felt: ['Not enough for today: a short, shivery session.', 'Too much rubber: hot and stiff for nothing.']}},
        {name: '5/4 with boots', say: 'a 5/4 with boots, and a hood and gloves if you feel the cold', text: 'The winter suit. Add a hood and gloves when the wind bites.', art: {icon: 'suit'},
          fit: {felt: [5.5, 8.5, 13.5, 15.5]}, why: {felt: ['Just short of enough: the ice-cream headaches end it early.', 'Too thick: heavy to paddle in and far too warm.']}},
        {name: '6/5 hooded', say: 'a hooded 6/5 with thick boots and gloves', text: 'Hood, thick boots and gloves. No skin, no regrets.', art: {icon: 'suit'},
          fit: {felt: [null, null, 8, 11]}, why: {felt: [null, 'Far too warm, and paddling in it is hard work.']}}
      ]},
      // The makers' usual water ranges; they overlap on purpose.
      {label: 'Wax', needs: ['water'], show: ['water'],
        fallback: {name: 'Wax for your own water', text: 'We have no water temperature for this day.', art: {icon: 'wax'}},
        items: [
        {name: 'Cold-water wax', text: 'The soft one. Warm-water wax turns to glass in this.', art: {icon: 'wax'},
          fit: {water: [null, null, 14.5, 17]}, why: {water: [null, 'Too soft: it melts off the deck.']}},
        {name: 'Cool-water wax', text: 'Over a hard base coat.', art: {icon: 'wax'},
          fit: {water: [12, 14.5, 19.5, 22]}, why: {water: ['Turns hard and slick in water this cold.', 'Too soft: it smears off in water this warm.']}},
        {name: 'Warm-water wax', text: 'Over a hard base coat.', art: {icon: 'wax'},
          fit: {water: [17, 19.5, 24, 26.5]}, why: {water: ['Goes hard and slippery in colder water.', 'Melts and smears in water this warm.']}},
        {name: 'Tropical wax', text: 'Anything softer melts off the deck.', art: {icon: 'wax'},
          fit: {water: [21.5, 24, null, null]}, why: {water: ['Too hard in this water: no grip at all.', null]}}
      ]},
      {label: 'Also', optional: true, unless: 'Board', show: ['size', 'onshore', 'felt', 'wind', 'air'], items: [
        {name: 'A thicker leash', text: 'And a look at it before you paddle out.', art: {icon: 'leash'},
          fit: {size: [1.6, 2.2, null, null], onshore: [null, null, 14, 24]}, why: {size: ['Not needed at this size.', null], onshore: [null, 'Nobody should be out in that.']}},
        {name: 'Low expectations', text: 'It is blown out. Bring a sense of humour.', art: {icon: 'smile'},
          fit: {onshore: [14, 19, null, null]}, why: {onshore: ['Not needed: it is not blown out.', null]}},
        {name: 'Earplugs', text: 'Cold wind and cold water are how surfer\'s ear starts.', art: {icon: 'ear'},
          fit: {felt: [null, null, 10, 13], wind: [8, 14, null, null]}, why: {felt: [null, 'Not needed when it is this mild.'], wind: ['Not needed without a cold wind.', null]}},
        {name: 'Sunscreen', text: 'The water reflects more than you think.', art: {icon: 'sun'},
          fit: {sun: [0.2, 1, null, null], air: [14, 19, null, null]}, why: {sun: ['Not much sun to hide from.', null], air: ['Not much sun to hide from.', null]}}
      ]}
    ]
  },
  ski: {
    title: 'What to take',
    groups: [
      // New snow asks for width, firm snow for edges, slush for something in between.
      {label: 'Skis', show: ['fresh', 'depth', 'temp', 'gust', 'rain'], items: [
        {name: 'Powder skis', text: '105 mm or wider underfoot, so you float instead of dig.',
          day: [
            [{}, '{fresh} cm of new snow: enough to float on.']], art: {skis: 1},
          shine: {fresh: 40, depth: 140, temp: -7, gust: 15, rain: 0},
          shines: 'They shine in 25 cm of new snow or more: wide enough to float on it instead of digging in.',
          fit: {fresh: [10, 25, null, null], rain: [null, null, 0.5, 8], gust: [null, null, 45, 120]},
          why: {fresh: ['Too wide for today: hard work on firm snow, with nothing to float on.', null], rain: [null, 'Rain has turned the new snow heavy: width will not save it.'], gust: [null, 'The wind has packed and scoured the new snow: less to float in than the numbers say.']}},
        {name: 'All-mountain skis', text: '90 to 100 mm: fun in new snow and in slush, still fine on the groomed runs.',
          day: [
            [{fresh: [3, null]}, '{fresh} cm of new snow with firm runs beside it: a pair for both.'],
            [{temp: [1, null]}, 'Hardly any new snow, and soft runs: the width rides over the slush.'],
            [{}, 'Hardly any new snow and a mixed day: a pair that does everything.']], art: {skis: 0.7},
          shine: {fresh: 9, depth: 110, temp: -4, gust: 15, rain: 0},
          shines: 'They shine on a mixed day: some new snow on top, a firm run under it, and a bit of everything on the way down.',
          fit: {fresh: [-10, 5, 25, 120]},
          why: {fresh: ['No new snow: you carry width you will not use.', 'You will wish for wider skis in this much new snow.']}},
        {name: 'Piste carvers', text: 'Narrow skis and sharp edges, for firm groomed runs.',
          day: [
            [{}, 'Hardly any new snow and firm runs: a day for edges.']], art: {skis: 0.3},
          shine: {fresh: 0, depth: 100, temp: -6, gust: 10, rain: 0},
          shines: 'They shine on cold, firm, freshly groomed runs: set the edge and they turn by themselves.',
          fit: {fresh: [null, null, 3, 15], temp: [null, null, 0, 7], depth: [10, 30, null, null]},
          why: {fresh: [null, 'Narrow skis sink and fight in this much new snow.'], temp: [null, 'Slush grabs a narrow ski: something wider rides over it.'], depth: ['Thin cover: do not risk the good edges.', null]}},
        {name: 'Rock skis', text: 'Thin cover. Take the pair you do not mind scratching.',
          day: [
            [{}, 'Only {depth} cm on the ground: stones may show through.']], art: {skis: 0.4},
          shine: {fresh: 0, depth: 10, temp: -3, gust: 10, rain: 0},
          shines: 'They shine when the snow is thin: the stones get the old pair, and the good one stays at home.',
          fit: {depth: [null, null, 15, 35]}, why: {depth: [null, 'There is enough snow: take your good pair.']}}
      ]},
      {label: 'Snowboard', show: ['fresh', 'depth', 'temp', 'gust', 'rain'], items: [
        {name: 'Powder board', text: 'Long nose, short tail, bindings set back.',
          day: [
            [{}, '{fresh} cm of new snow: enough to float on.']], art: {snowboard: 'powder'},
          shine: {fresh: 40, depth: 140, temp: -7, gust: 15, rain: 0},
          shines: 'Shines in deep new snow: the long nose floats up and the short tail sinks in, so it steers almost by itself.',
          fit: {fresh: [10, 25, null, null], rain: [null, null, 0.5, 8], gust: [null, null, 45, 120]},
          why: {fresh: ['A powder shape feels vague and slow on firm snow.', null], rain: [null, 'Rain has turned the new snow heavy.'], gust: [null, 'The wind has packed and scoured the new snow.']}},
        {name: 'Directional all-mountain', text: 'Floats in the fresh, carves on the way back.',
          day: [
            [{fresh: [3, null]}, '{fresh} cm of new snow with firm runs beside it: a board for both.'],
            [{}, 'Hardly any new snow and a mixed day: a board that does everything.']], art: {snowboard: 'directional'},
          shine: {fresh: 9, depth: 110, temp: -4, gust: 15, rain: 0},
          shines: 'Shines on a mixed day: it floats through what fell overnight and carves the groomed run back to the lift.',
          fit: {fresh: [-10, 5, 25, 120]},
          why: {fresh: ['No new snow to speak of: you do not need the float.', 'More float than this would be welcome today.']}},
        {name: 'Stiff carver', text: 'Firm snow: sharp edges and a board that holds a line.',
          day: [
            [{}, 'Hardly any new snow and firm runs: a day for edges.']], art: {snowboard: 'directional'},
          shine: {fresh: 0, depth: 100, temp: -6, gust: 10, rain: 0},
          shines: 'Shines on cold, firm, groomed snow: the long edge bites, and you can lay it right over.',
          fit: {fresh: [null, null, 3, 12], temp: [null, null, 0, 6], depth: [10, 30, null, null]},
          why: {fresh: [null, 'Too much new snow for a board that wants a hard edge.'], temp: [null, 'Too soft: a stiff board ploughs in slush.'], depth: ['Thin cover: do not risk the good base.', null]}},
        {name: 'Soft twin', text: 'Slush is playtime: butters, side hits, easy landings.',
          day: [
            [{}, 'Soft snow: easy landings and slow, playful turns.']], art: {snowboard: 'twin'},
          shine: {fresh: 0, depth: 90, temp: 5, gust: 10, rain: 0},
          shines: 'Shines in soft spring snow: it bends easily, so butters, side hits and landings all come easy.',
          fit: {temp: [-3, 3, null, null], fresh: [null, null, 5, 20]},
          why: {temp: ['Too cold and firm: a soft board chatters on hard snow.', null], fresh: [null, 'It sinks at the nose in this much new snow.']}},
        {name: 'Rock board', text: 'Thin cover: the one with the scratches already in it.',
          day: [
            [{}, 'Only {depth} cm on the ground: stones may show through.']], art: {snowboard: 'twin'},
          shine: {fresh: 0, depth: 10, temp: -3, gust: 10, rain: 0},
          shines: 'Shines when the snow is thin: a few more scratches do it no harm.',
          fit: {depth: [null, null, 15, 35]}, why: {depth: [null, 'There is enough snow for your good board.']}}
      ]},
      // "light" is the share of clear sky, cut down to a fifth in fog or steady snowfall.
      {label: 'Goggles', show: ['bright'], items: [
        {name: 'Dark lens', text: 'Category 3, and sunscreen: snow doubles the sun.', art: {icon: 'goggles'},
          fit: {bright: [35, 65, null, null]}, why: {bright: ['Too dark without sun: the bumps disappear.', null]}},
        {name: 'All-round lens', text: 'Category 2, for a sky that cannot make up its mind.', art: {icon: 'goggles'},
          fit: {bright: [10, 30, 65, 90]}, why: {bright: ['Still too dark in this light.', 'Too bright for it: you will squint all day.']}},
        {name: 'Low-light lens', text: 'Yellow or pink, category 1: it puts the bumps back into flat light.', art: {icon: 'goggles'},
          fit: {bright: [null, null, 25, 50]}, why: {bright: [null, 'Too bright for it: you will squint all day.']}}
      ]},
      // The coldest it feels during lift hours, wind included.
      {label: 'Layers', show: ['feels', 'temp', 'rain'], day: [
          [{feels: [null, null]}, 'It feels like {feels} °C on the lifts.']],
        items: [
        {name: 'Your most waterproof shell', text: 'Rain. Spare gloves in the pack.', art: {icon: 'jacket'},
          fit: {rain: [0.5, 2, null, null]}, why: {rain: ['It is dry: anything that breathes beats it.', null]}},
        {name: 'Everything you own', text: 'Thick mid-layer, face mask, mittens. Warm up every few runs.', art: {icon: 'jacket'},
          fit: {feels: [null, null, -18, -12]}, why: {feels: [null, 'Too much: you sweat on the first run and freeze on the lift.']}},
        {name: 'Base, fleece, shell', text: 'Warm gloves and a neck warmer for the lifts.', art: {icon: 'jacket'},
          fit: {feels: [-24, -18, -8, -3]}, why: {feels: ['Not enough for this cold.', 'Too warm for today: the fleece ends up in the pack.']}},
        {name: 'Base, light mid-layer, shell', text: 'The normal winter day.', art: {icon: 'jacket'},
          fit: {feels: [-13, -8, -1, 4]}, why: {feels: ['Too thin for this cold.', 'One layer too many today.']}},
        {name: 'Shell over a base layer', text: 'Mild: open the vents, and a thin pair of gloves will do.', art: {icon: 'jacket'},
          fit: {feels: [-6, -1, null, null]}, why: {feels: ['Too little for today\'s cold.', null]}}
      ]}
    ]
  }
};
