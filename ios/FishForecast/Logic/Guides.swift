import Foundation

/// The explanations behind the info buttons. The text follows `GUIDES` and `SKI_GUIDES` in
/// `docs/index.html`, reworded where the page talks about a pointer and the app is touched.
struct Guide: Sendable, Identifiable {
    enum Key: String, Sendable, Identifiable {
        case page, score, height, tide, energy, period, wind, table
        case snow, depth, temp, cloud, freeze
        var id: String { rawValue }
    }

    let key: Key
    let title: String
    let tag: String
    /// Numbered steps: a short instruction and what it does.
    var steps: [(String, String)] = []
    var read: [String] = []
    var tips: [String] = []
    let watch: String

    var id: String { key.rawValue }
}

enum Guides {
    static func guide(_ key: Guide.Key, place: Place?, data: Dataset) -> Guide {
        let world = data.world, minScore = Num.short(data.minScore), run = data.minWindowHours
        switch (key, world) {
        case (.page, .surf):
            return Guide(key: key, title: tr("How Fish Forecast works"),
                         tag: tr("Tells you when your spots are worth the trip, and why."),
                         steps: [
                            (tr("Star the spots you surf."), tr("They become My spots: the headline is about them and they stay at the top.")),
                            (tr("Read the headline."), tr("It names the next window at your spots, or says there is none. In the list, an orange dot marks a spot with a window coming up.")),
                            (tr("Choose when."), tr("Today, 3 days, 5 days, 7 days, Weekend, Week or 2 weeks ranks every list for that stretch: the best window in it, else the best hour.")),
                            (tr("Open a spot and pick a day."), tr("The card says in plain words what that day looks like. Under it: what to take, with the next best a swipe away, and the live camera when there is one.")),
                            (tr("Check what is behind the score."), tr("Wave height, period and wind over the whole forecast, as a table or as charts.")),
                            (tr("Put a spot in your calendar."), tr("Tap the calendar button at the top of a spot and choose the score to start from. Its windows then show up as events and update by themselves.")),
                         ],
                         watch: tr("It is a forecast, not a promise. Look at a webcam before you leave."))
        case (.page, .ski):
            return Guide(key: key, title: tr("How the ski side works"),
                         tag: tr("Tells you which days your resorts are worth the drive, and why."),
                         steps: [
                            (tr("Star the resorts you ride."), tr("They become My resorts: the headline is about them and they stay at the top.")),
                            (tr("Read the headline."), tr("It names the next good stretch on the lifts at your resorts, or says there is none. A pink dot in the list marks a resort with one coming up.")),
                            (tr("Choose when."), tr("Today, 3 days, 5 days, 7 days, Weekend, Week or 2 weeks ranks every list for that stretch.")),
                            (tr("Open a resort and pick a day."), tr("The card says in plain words what that day looks like: new snow, sun, wind and cold. Under it: what to take, and the live camera when there is one.")),
                            (tr("Check what is behind the score."), tr("New snow, snow on the ground, temperature, cloud, wind and the freezing level, hour by hour.")),
                            (tr("Put a resort in your calendar."), tr("Tap the calendar button at the top of a resort and choose the score to start from. Its good days then show up as events.")),
                         ],
                         watch: tr("The snow numbers come from a weather model, not from the resort. Check its own snow report and which lifts run before you drive."))
        case (.score, .surf):
            return Guide(key: key, title: tr("Score"), tag: tr("How good the surf should be, hour by hour, from 0 to 10."),
                         read: [
                            tr("Each hump is one day of daylight: the higher the line, the better the surf. Nights are left out."),
                            tr("The darker stretch left of the now line is the last three days, scored with the same rules. Compare it with a day you were in the water."),
                            tr("Tap any chart, or hold and slide along it: the value for that hour appears beside each title, and the map follows. A small map stays at the top for that once the big one has scrolled away."),
                            tr("Orange is the part above the dashed line (\(minScore)). \(run) or more such hours in a row become a calendar event."),
                            tr("The dark stripes are the hours without daylight. The thin vertical line is now."),
                            tr("Drag the charts sideways, or tap a day at the top, to move through the two weeks."),
                         ],
                         tips: [
                            tr("Pick a day: the card describes it, and the table lists every hour of it."),
                            tr("Windows more than three days out move around. Check again the evening before."),
                         ],
                         watch: tr("The score reads weather models, not the beach. Sandbanks are not in it, and the tide counts only where a spot names the tide it works at. An hour with a thunderstorm is never recommended."))
        case (.score, .ski):
            return Guide(key: key, title: tr("Score"), tag: tr("How good the skiing should be, hour by hour, from 0 to 10."),
                         read: [
                            tr("Only lift hours get a score, 09:00 to 16:00. The dark stripes are when the lifts are closed."),
                            tr("New snow counts most: 10 cm or more in a day makes a powder day. Then sun, a deep base, little wind, and dry cold between about −12 and −2 °C."),
                            tr("Fog, rain on the snow, gusts that stop the lifts, and a model that sees almost no snow all hold the score down. An hour with a thunderstorm is never recommended."),
                            tr("The score knows nothing of avalanche danger: fresh snow off the piste means reading the avalanche bulletin first."),
                            tr("Pink is the part above the dashed line (\(minScore)). \(run) or more such hours in a row become a calendar event."),
                            tr("Drag the charts sideways, or tap a day at the top, to move through the two weeks."),
                         ],
                         tips: [tr("A sunny day after a night of snow is the one to aim for.")],
                         watch: tr("The score cannot see grooming, crowds or which lifts are open."))
        case (.height, _):
            var limits = ""
            if let profile = place?.surf?.profile {
                limits = tr("Below the dashed line (\(Num.one(profile.flat)) m) this spot is flat. Its best size is \(Num.one(profile.bestLow)) to \(Num.one(profile.bestHigh)) m.")
                if let tooBig = profile.tooBig { limits += " " + tr("Above \(Num.one(tooBig)) m it is out of control.") }
            }
            return Guide(key: key, title: tr("Wave height"), tag: tr("How big the waves are: out at sea, and where they break."),
                         read: [
                            tr("The filled shape is what breaks at the beach. It turns orange where a calendar window sits: that is when to go."),
                            tr("The line is the height a few kilometres out to sea: the middle of five wave models."),
                            tr("The pale shape around that line is not a second forecast. It is the range between the lowest and the highest of those models. Where it is thin the models agree; where it is wide they disagree and the forecast is less certain."),
                         ] + (limits.isEmpty ? [] : [limits]),
                         tips: [
                            tr("The beach gets less than the sea where the coast is in the way: a headland, an island or a harbour wall shelters it from some directions."),
                            tr("Long-period swell breaks bigger than it looks out at sea, short-period wind chop smaller. A swell and the wind chop on top of it are counted apart."),
                         ],
                         watch: tr("The size at the beach is worked out from the coastline and the wave period. Sandbanks and tide are not in it."))
        case (.tide, _):
            // what the tide does to the score here: at a spot that names its tide, the points; elsewhere, nothing
            var counts = tr("The tide counts in the score only where a spot names the tide it works at. This one does not, so here it is shown and not scored.")
            if let info = place?.surf, info.tideBand != nil, let table = info.rules?.tide {
                counts = ScoreStory.Tide.likes(info.tidePref ?? "")
                if info.tideFlow == "rising" { counts += " " + tr("It likes the water coming in.") }
                if info.tideFlow == "falling" { counts += " " + tr("It likes the water going out.") }
                counts += " " + tr("An hour at that tide scores \(Num.short(table.inside)) more; one far from it up to \(Num.short(abs(table.outside))) less.")
            }
            return Guide(key: key, title: tr("Tide"), tag: tr("How high the sea stands, hour by hour."),
                         read: [
                            tr("The top of each wave in the line is high water, the bottom is low water. Zero is the average sea level."),
                            tr("Line going up: the tide is coming in. Line going down: it is going out."),
                            counts,
                         ],
                         tips: [tr("Many beach breaks work best around mid tide; some only work near high or low. Compare the tide here with the days you scored.")],
                         watch: tr("This is sea level from a model a few kilometres out, not a tide table for the harbour."))
        case (.energy, _):
            return Guide(key: key, title: tr("Wave energy"), tag: tr("Height and period folded into one number: the push a wave carries."),
                         read: [
                            tr("It grows with the square of the height and with the period, so a 1 m wave every 12 s carries twice the push of a 1 m wave every 6 s."),
                            tr("Under about 5 kW per metre the waves are weak. From 15 up there is plenty of push. Above 40 it is powerful and heavy."),
                         ],
                         tips: [tr("Two days with the same height can feel completely different. This chart is the quickest way to see which one has the power.")],
                         watch: tr("It is the energy out at sea. How much of it reaches your beach depends on the direction and the shelter, which the score already takes into account."))
        case (.period, _):
            let profile = place?.surf?.profile ?? SurfProfile()
            return Guide(key: key, title: tr("Wave period"), tag: tr("Seconds between one wave and the next (peak period)."),
                         read: [
                            tr("Longer period means the waves have travelled further and carry more push."),
                            tr("Under \(Num.short(profile.chopPeriod)) s it is wind chop. From the dashed line up (\(Num.short(profile.swellPeriod)) s) it is real swell."),
                         ],
                         tips: [tr("When the period climbs while the wind drops, that is the session to aim for.")],
                         watch: tr("It is the period of whichever makes most of the surf here, the swell or the wind chop. When the two are about as big, the number jumps between them."))
        case (.wind, .surf):
            return Guide(key: key, title: tr("Wind"), tag: tr("Speed and direction at the beach, compared with the way the beach faces."),
                         read: [
                            tr("In the chart, the thick line is wind speed in knots. The thin line is gusts."),
                            tr("On the map, the solid dark arrow is the swell and the dashed coloured one is the wind. Each comes from where it is drawn and points at the spot, with its numbers beside it, for the hour you picked."),
                            tr("Small arrows show where the wind is blowing to. Green is offshore or nearly calm: clean wave faces. Grey is cross-shore. Coral is onshore: bumpy."),
                            // the wave map, in the page's words
                            tr("The white streaks on the map follow that hour's swell on its way to the shore. They turn towards the shore as the water gets shallow and wrap around a breakwater or a headland. Where less of the swell arrives they are fewer and fainter, and behind a wall there are none."),
                            tr("The sea floor under them is a European chart with a depth about every hundred metres: headlands and shoals are in it, sandbanks and reefs are too small for it. The score reckons with the same sea floor."),
                            tr("A stroke sideways moves the map, two fingers move it any way and pinch it nearer or further, and two taps bring it closer. The buttons in its corner switch between map and satellite and bring you back to the place."),
                         ],
                         tips: [tr("Under 5 kn any direction works. Offshore is good up to about 20 kn. Onshore above 12 kn ruins most days.")],
                         watch: tr("Wind is the least certain part of a forecast. A shift of two hours moves a window."))
        case (.wind, .ski):
            return Guide(key: key, title: tr("Wind"), tag: tr("Wind speed and gusts at the resort."),
                         read: [
                            tr("In the chart, the thick line is the average wind in km/h, the thin line the gusts."),
                            tr("On the map, the arrow comes from where the wind blows from and points at the resort."),
                            tr("A stroke sideways moves the map, two fingers move it any way and pinch it nearer or further, and two taps bring it closer. The buttons in its corner switch between map and satellite and bring you back to the place."),
                            tr("Small arrows show where it blows to: blue is light, grey a breeze, coral strong."),
                            tr("Gusts above about 70 km/h stop the upper lifts; above 90 most lifts stop."),
                         ],
                         tips: [tr("On a windy day stay low, among the trees.")],
                         watch: tr("On a ridge the wind can be twice what the model gives for the area."))
        case (.table, .surf):
            return Guide(key: key, title: tr("Forecast table"), tag: tr("Every daylight hour as one column, the way a Windguru table reads."),
                         read: [
                            tr("One column is one hour. Nights are left out. Scroll sideways for other days, or tap a day at the top."),
                            tr("Score is the 0 to 10 rating: grey is flat, green rideable, pale green good, orange means go. An orange line under the hour marks a calendar window."),
                            tr("Surf is what breaks at the beach; Sea is the height a few kilometres out. Surf, period and energy get stronger in colour the bigger they are. Wind is green when offshore or calm, grey when cross-shore, coral when onshore."),
                            tr("Tap a column to put that hour on the map. A tap on the map brings up its notes."),
                         ],
                         tips: [tr("Look for a column where the score, the period and a green wind line up.")],
                         watch: tr("Faded columns are behind us. The last three days are a look back with today's rules, not what was forecast then."))
        case (.table, .ski):
            return Guide(key: key, title: tr("Forecast table"), tag: tr("Every lift hour as one column."),
                         read: [
                            tr("One column is one hour, 09:00 to 16:00. Scroll sideways for other days, or tap a day at the top."),
                            tr("Score: grey is poor, blue decent, ice-white good, pink means go. A pink line under the hour marks a calendar event."),
                            tr("Snow is what falls in that hour (three hours further out); 24 h is the total over the last day; Base is the snow on the ground."),
                            tr("Wind is blue when light, grey for a breeze, coral when strong. The last row is the freezing level in metres."),
                         ],
                         tips: [tr("Look for a column with new snow in the 24 h row, a sun, and blue wind.")],
                         watch: tr("Faded columns are behind us. The last three days are a look back with today's rules."))
        case (.snow, _):
            return Guide(key: key, title: tr("New snow"), tag: tr("How much snow falls at the resort, hour by hour."),
                         read: [
                            tr("Each bar is the snow that falls in that hour, in centimetres. Further out in the forecast one bar stands for three hours."),
                            tr("It is worked out for two thirds of the way up the lifts: the weather model gives the precipitation, and the temperature up there decides whether it is snow or rain."),
                            tr("Tap an hour, then the map: its notes give the total over the last 24 hours."),
                         ],
                         tips: [tr("10 cm or more overnight and then sun: that is a powder day.")],
                         watch: tr("Snow amounts are the least certain part of a forecast, more so beyond three days. Wind also moves snow off ridges into gullies."))
        case (.depth, _):
            return Guide(key: key, title: tr("Snow on the ground"), tag: tr("How deep the snow is, as far as the weather model can tell."),
                         read: [
                            tr("The weather model tracks the snow on the ground, but its mountains are smoothed out and sit lower than the ski area. Where the snow that fell up here over the last week adds up to more, that is used instead."),
                            tr("Under 10 cm the score is held down: there is hardly any natural snow."),
                         ],
                         tips: [tr("Use it to see the trend: is the base building up or melting away?")],
                         watch: tr("This is not the resort's snow report. Runs on machine-made snow can be open while this shows next to nothing."))
        case (.temp, _):
            let elevation = place?.ski?.elevation
            return Guide(key: key, title: tr("Temperature"),
                         tag: elevation.map { tr("How cold it is two thirds of the way up the lifts, at \($0) m.") }
                            ?? tr("How cold it is two thirds of the way up the lifts."),
                         read: [
                            tr("The thick line is the air temperature, the thin line how cold it feels with the wind."),
                            tr("Dashed line: 0 °C. Above it the snow turns soft and heavy; well below it stays dry."),
                            tr("It is about 6.5 °C warmer for every kilometre lower: the card gives the temperature at the bottom lift too."),
                         ],
                         tips: [tr("Between −12 and −2 °C the snow is at its best. Below −20 with wind, cover your face.")],
                         watch: tr("Valleys can be colder than the slopes on clear, calm mornings."))
        case (.cloud, _):
            return Guide(key: key, title: tr("Cloud"), tag: tr("How much of the sky is covered."),
                         read: [
                            tr("0 % is a clear blue sky, 100 % all grey."),
                            tr("Under grey skies the light is flat and the bumps are hard to see. Fog is worse and lowers the score."),
                         ],
                         tips: [tr("Sun after snow makes the best days.")],
                         watch: tr("Low cloud can fill the valley while the top is in the sun, or the other way round."))
        case (.freeze, _):
            let info = place?.ski
            return Guide(key: key, title: tr("Freezing level"), tag: tr("The height where the air is at 0 °C."),
                         read: [
                            tr("Below the line the air is warmer than 0 °C, above it colder."),
                            info.map { tr("The dashed lines are the bottom and the top lift (\($0.base) and \($0.top) m).") }
                                ?? tr("The dashed lines are the bottom and the top lift."),
                            tr("When it rains or snows, snow reaches about 300 m below this line; lower down it rains."),
                         ],
                         tips: [tr("A freezing level above the top lift means rain on the whole mountain.")],
                         watch: tr("In a clear, calm high it can be warmer up top than in the valley."))
        }
    }
}
