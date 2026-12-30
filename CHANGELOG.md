# Changelog

Newest entries at the top. Every push to `main` adds one - see [CONTRIBUTING.md](CONTRIBUTING.md).

## 2026-12-30

**Wine picker: 7 wines from Heunisch & Erben added to the taste profile**

- The wine picker and the Trip Assistant now know all 76 logged wines.
- Added: Wachau Riesling and Austrian St. Laurent, both 5 stars. Grüner Veltliner now has three 5-star bottles.
- Added to the avoid list: Gelber Muskateller and one Grüner Veltliner (Wess Ried Kögl), both 2 stars.

**Copy on a trip place copies the place**

Elisa: "the "copy" function is broken on both for the map entries".

- The copy button on a place's detail screen copied Notion's Provider / Venue field plus the city, never the name: a hotel copied as just "Vienna", a train as "ÖBB, Salzburg". It now copies the name and street address (the city when there is no address), as the website does.
- It shows a green check for two seconds after a copy. Before, nothing changed on screen. The confirmation number's copy button does the same and has a larger touch area.

**Wine picker: up to 5 photos in one pick**

Elisa: "do i have the optiont o upload multiple phos at once for the picker", then "Add multi-photo first".

- Choose several photos at once from the library, or keep adding with "Take another" and "Add from library". Each photo has an x to remove it.
- The picker compares every wine across all the photos and gives one top pick, and says which photo it is in.
- "Log one I tried" lists the wines from every photo. A wine in two photos is listed once.
- Photos are made smaller when needed so the request stays under the server's 4.5 MB limit. This also covers a single very detailed photo, which could go over it before.

**Wine picker: taste profile refreshed from all 69 logged wines**

- The wine picker and the Trip Assistant now know the 8 wines logged since the last refresh.
- Added: Morey-Saint-Denis, Montagny and Austrian Grüner Veltliner. Côtes du Rhône moves up after a 5-star bottle.
- Added to the avoid list: Coteaux du Giennois red, after a 1-star bottle.

**Trip screen: the Up next card is gone**

Elisa: "i dont like the up next in either app", then "Remove Up next".

- Today's day on the trip screen no longer opens with the gold "Up next" card. The day starts with Still needs booking, Sleeping, then the day list, as every other day does.
- The place it showed is still in the day list at its time.
- The Travel widget is unchanged: it still shows the next stop in gold. The trip list still labels the next trip "UP NEXT".

## 2026-12-29

**Trip screen: look up a place that is not on the trip, and hide places already visited**

Elisa: "the app should not get any of those other ones except for maps link look up", and "for both i want to be able to filter out already visited".

- **Look-up.** Typing in the trip search shows a "Look up off this trip" button under the field. Submitting a pasted Google or Apple Maps link looks it up directly. The travel map server finds the place; the app has no look-up code of its own.
- **Just to look.** The place shows on the trip's map as a white pin with an amber border and a question mark, framed with the day's Reserved, Confirmed and Assigned places. Nothing is saved. A bar under the map says "Not saved", with Save and Remove.
- **Save.** Opens the usual add form with the name filled in: type, city when the trip has more than one, and this day or no day. The server writes the place with its pin. If the server saves it without the day, the screen says "Saved as Shortlisted, not on the day".
- **Visited check box** in the Filter panel, on by default. Off hides every visited place from the lists and the map. It shows only when the trip has a visited place. Reset turns it back on.
- The map is shorter while there is text in the search field, so the look-up and the keyboard fit.
- Around Town: no change. The bordered pin is an option only the trip screen uses.
- The Travel widget is unchanged.
- Checked on a simulator test copy with writes off and a stand-in look-up answer. No real look-up or save was made, and it was not run on a phone.

## 2026-12-28

### Trip screen: a failed Assign or Shortlist says so under the map

- When moving a place to the day or back to Shortlisted does not save, the message now sits under the locked map, beside the Visited one. It was written above the day list, out of sight when the place tapped was far down.
- With no connection it reads "Not saved, no connection: <place>".
- An Assigned place with no time reads "Any time" in the time column, as the Travel widget writes it.
- Around Town: no change.
- Checked on an iPhone 18 Pro simulator with a test copy that writes nothing to Notion: the message after a blocked Assign, the Filter panel open, Shortlisted switched on from the Filter box, the Assign buttons, and a pin tapped on Elisa's Map. Not checked: "Any time" on screen (no such place today), a real save.

### Trip screen: the day is listed the way the Travel widget lists it

- One list in time order under the locked map, in place of the Reserved, Confirmed and Assigned sections. It uses the widget's own order, so a "daytime" place sits before the evening.
- Reserved is larger and bold, Confirmed larger and regular, Assigned smaller and dimmer. A line above the list names the three, each beside its pin colour.
- Assigned places that share a time word (Lunch, Morning) carry the word once, with "possibilities" under it. Each place is still its own row: a tap opens it on the map, and it keeps its Visited box.
- The Shortlist and Assign buttons are a small arrow with the word under it, the size of the Visited box, so a place name fits on one line.
- "Nothing reserved today." is no longer written.
- The map's opening frame and its reset button leave out flight pins when the day or trip has other places. All used to open on the Atlantic; it now opens on Salzburg and Vienna.
- Around Town: no change.
- Checked on an iPhone 18 Pro simulator with a test copy that writes nothing to Notion: today and Dec 31, row taps, pinch zoom then a row tap, the reset button, Shortlisted on and off, All. Not checked: the Filter panel open, a real Visited save, the widget's shortlisted line.

### Trip screen: Shortlisted no longer hides the day's places

- The map frames Reserved, Confirmed and Assigned. Switching Shortlisted on draws those pins on the same view and no longer zooms out to far shortlisted places, which had piled the day's pins under the yellow ones.
- Where pins overlap, Reserved, Confirmed and Assigned are drawn above Shortlisted.
- The round reset button on the map frames the same three lists.
- The widget's shortlisted line opens the map with Shortlisted switched on beside the other three, not alone.
- A day with only shortlisted places still frames those.
- Around Town: no change. The draw-above rule is an option only the trip screen passes.
- Checked on an iPhone 18 Pro simulator with a test copy that writes nothing to Notion. The widget line was not opened on screen.

### Trip screen: Visited ticks, a locked map, and a tap that bursts the bubble

- **Visited.** Every place row on a day (not flights, trains, ferries or rental cars) has a Visited box. Ticking it greys the row, adds "visited Dec 28" and turns the pin grey with a tick. The row stays on screen, greyed. Unticking puts it back. The place's detail sheet has the same button.
- **Where it is kept.** Notion date field `Visited On` on Trip Items: the day of the tick in the trip's time zone, or the open day if it has already come. Nothing else is written, so a tick never moves a place between Reserved, Confirmed, Assigned and Shortlisted. The app reads the field back before the tick counts. A save that fails is taken back and named in red under the map.
- **Locked map.** The map stays under the day strip and only the lists scroll. Reserved and Confirmed are the first lists under it. 260 points high on a day, 340 on All, 200 while the Filter panel is open.
- **Tap a row.** The pin is lifted out of its bubble where it stands, at the zoom she has, and its name opens. Picking another row, or letting go, puts it back in its bubble. The map moves only when the place is off it.
- **Link to Maps.** Every pin's name bubble has a map button on its left that opens the place in Apple Maps. The (i) on the right still opens the details.
- **Name bubble.** The second line is capped at two lines and 210 points, and a trip's bubble stays inside the map.
- **Around Town too** (`TripMKMap` is the one map): its rows lift a pin out of a bubble the same way, its name bubbles get the Maps button and the two-line second line, and a greyed place's bubble is no longer see-through.
- Not done: the website (`elisa-travel-map`) and the Travel widget do not read `Visited On`. `/notion-trip-recap` does not read it yet. `TripDayPlanner` and `walkTimes` are unchanged, so their twins need no edit.
- Checked on an iPhone 18 Pro simulator with a test copy that writes nothing to Notion.

## 2026-12-27

### Trip screen: plain check boxes, Show shortlisted button

Elisa, 2026-12-27: "this is still too much. it should only be toggleable by check boxes if i try to filter. uotherwise it should default to showing all except shortlisted. there could be a button that says show shortlisted".

- By default the trip screen shows only two words above the map: Show shortlisted and Filter. No chips.
- Filter opens a panel of plain check boxes under Show, Type and City. Reset puts the defaults back.
- Show shortlisted does not count as a filter, so the Filter button stays plain.

### Travel: four levels, Reserved, Confirmed, Assigned, Shortlisted

Elisa, 2026-12-27: "ok no clearly this cant be right. markets are confirmed. i guess the levels musts be reserved (reservation made and confirmed) confirmed (have to go that day, slotted in for that day) (assigned, could work for that day) and shortlisted which is just not assigned at all to a day". This replaces the three names in the entry below.

- Reserved is status Confirmed with Reservation Made ticked. Confirmed is status Confirmed with it unticked (going that day, nothing to book, such as the markets). Assigned and Shortlisted are unchanged. No Notion change.
- Widget: key line RESERVED (bold), CONFIRMED (regular), ASSIGNED (dim). A Confirmed row is as large as a Reserved one, in regular weight. Assigned names are dimmer than before, so the three read apart. A Confirmed item with no time says "Any time".
- Trip screen: four switches. Above the map, a Confirmed heading under Reserved. Dots and map pins use the level colour; Confirmed is teal.
- The one-tap move is unchanged: Shortlisted and Assigned only, never Confirmed, never Reservation Made.
- Trip screen opens with Reserved, Confirmed and Assigned on; Shortlisted shows only when she turns it on. Elisa, 2026-12-27: "only make the reserved confirmed assigned shortlisted visible by toggle. otherwise default to only show reserved confirmed and assigned".
- All the switches (levels, types, cities) sit behind one Filter button, each with a tick for on; Reset puts the defaults back. Elisa, 2026-12-27: "like unless i try to filter i dont see all these but if i click a button like "filterE" i can check mark". The widget's shortlisted line still opens the map on Shortlisted only, with the filters showing.
- Short descriptions no longer stop at an abbreviation: "St. Peter Stiftskulinarium" was cut to "St".

### Travel: her three lists, Reserved, Assigned, Shortlisted

Elisa, 2026-12-27: "keep track of things that are reserved, keep track of things that would most likely make sense on a given day but are not reserved (assigned) and keep track of all things not assigned but i want to keep as options throughout the trip (shortlisted)", and "assigned means likely on a day but no reservation". Then "Build all five".

- Same three names in the widget and the trip screen. Reserved is status Confirmed. Assigned is Assigned and Reservation Pending on the day; a pending one says "requested". Shortlisted is Shortlisted and Researching with no day. Status badges, pin callouts and the same-spot list use the names too.
- Widget: one list in time order, Reserved and Assigned together. Elisa, 2026-12-27: "if something is assigned it should go in correspoding with the time of day like if its assigned to morning and then somethin g reserved at 6:30 it shoulo before dteh 6:30". Reserved rows stay larger and bold; a small RESERVED / ASSIGNED key on top, each word drawn like its rows. This replaces "confirmed on top, possibilities below". Then a line such as "27 shortlisted in Salzburg". A tap on that line opens the trip on today with the map showing only the shortlisted places. Which items show did not change.
- Widget: an item whose time says Daytime now sits after the afternoon and before the evening, so above a 6:30pm dinner. Elisa, 2026-12-27: "i want you if you put "daytime" to go above the 6:30pm". Items with no time at all stay at the end. Widget only; the trip screen order and the map twin are unchanged.
- Trip screen: "Confirmed only" is replaced by three switches, Reserved, Assigned, Shortlisted, with a tick on each one that is on. They filter the map and the day's lists together. Below the map, Assigned and Shortlisted each have their own heading (was one "Not confirmed" or "Nearby, not scheduled" list).
- On a picked day, Shortlisted is nearest first, with "about N min walk from" the nearest Reserved place (a restaurant, activity or other stop; a train or flight is not one), or from the hotel when there is none. Straight line from the pins, 80 metres a minute, so an estimate. Places with no pin go last, marked "no pin". Same rule as the travel map.
- One tap moves a place: Assign (Shortlisted to Assigned on the picked day) or Shortlist (Assigned back, both date fields cleared). The app reads the item back from Notion before it counts as done, and says so if it did not land. It never sets Confirmed or Reservation Made, and a requested item does not move.

### Widget boops send from the widget itself

Elisa, 2026-12-27: "the boops are not working for miracles or sunzzari on the widgets only".

- A boop tapped on the dinosaur widget did nothing on a real phone. The tap asked iOS to start the app in the background and send it from there, and on a phone that did not happen. It did work in the simulator.
- The widget now sends the boop and the push itself. The app's own boop buttons use the same code (`Shared/BoopSender.swift`), so there is one copy of the send.
- The widget reads who you are from the shared folder. After this update, open Sunzzari once; until then a tile answers "Open Sunzzari first".
- `Constants.swift`, `Secrets.swift` and `AppIdentity.swift` now also build into the widget. A widget tap gives the boop 10 seconds and the push 8.

### Home Screen widget: travel only

Elisa, 2026-12-27: "make a travel only widget for sunzzari app and make it openable to the last state it was used at", then "make sure when i clicke the widget it takes me to the travel map for today".

- New Large widget, "Travel". On a trip it shows the trip, the day and city, the next thing with a clock time, what follows today, and tonight's hotel. Between trips it counts the days to the next one.
- A tap during a trip opens that trip on today's day and scrolls to the map. Between trips a tap opens the travel screen last used: the trip and the day picked there, or the trip list.
- The app writes a small list of trips and days to the shared folder each time it loads them, and when it comes to the front. The widget holds no key and works offline. It changes by itself as each planned time passes and at midnight in the trip's time zone.
- The day's order and "next up" come from the same planner as the trip screen (`TripDayPlanner`, `TripTime`), run in the app. The widget only compares times.
- Opening a trip any other way still starts on All.
- Fix after the first build (113): the jump to today is taken only by the trip screen in front. Before, a copy of the trip left open under the Home tab could take it, and the tap then landed on All. The 30 second limit on the jump is gone, so a slow connection cannot skip it.
- Elisa, 2026-12-27: "dont forget to display confirmed and possibility", then "it should show the days itinerary from sstart to finish including confirmed bookings and all the things we have bookemarked as possibilities for that day", then of a one-list version "that is too clutered. on top you should show the onfirmed things. and below you should slow the possibliities / suggested activities to fill the time". The widget now shows the whole day in two parts, replacing the Next up card: on top the confirmed items in time order with tonight's hotel (passed ones dimmed, the next one's time in gold); below, under POSSIBILITIES, everything else placed on that day, one line per time word ("Morning: Cafe Tomaselli, Getreidegasse walk"). The lettering below shrinks to fit a long day.
- Elisa, 2026-12-27: "for every restaurant and activity you need a little blurb about what it is. very short". Each restaurant and activity in the widget carries the same short description the trip screen shows under its name (first clause of the item's note). The code for it moved from the trip screen to `TripItem.terseNote`, so both use one copy. A day too long for one line per possibility drops the blurbs before it drops a name.
- Elisa, 2026-12-27: "you should always remember i have iphone 18 pro". On that screen (402 x 874 points, Large widget about 349 x 364) a day with 12 possibilities lost its blurbs. Spacing tightened and one more fit step added, so each possibility keeps its blurb there.
- The widget's data now refreshes on its own when the app opens or comes to the front. Before, it waited behind the boop, thought and story checks, and in the simulator it did not run until the trip was opened.
- Tap tested in the simulator on a copy that cannot write or send pushes: app closed, trip open on another day, app on another tab. All three land on today with the map in view.
- Lives in the existing widget extension, so no new id is needed in Apple's developer account.

## 2026-12-25

### Home Screen widget: our dinosaurs by time of day

Elisa, 2026-12-24: "can you make cathy a widget that uses our dinosaur images and animates them based on the time of day".

- New Large widget, "Our dinosaurs". It shows one drawing with a live clock and a greeting, and changes 7 times a day: morning, midday, afternoon, coming home, dinner, evening, night. Weekdays and weekends show different drawings.
- At each change the scene moves for about 2 seconds (steam, candlelight, stars, snow). A tap adds hearts. iOS does not allow constant motion.
- Which drawing shows when is set in Notion, in the Sunzzari Dinosaurs gallery: Time of Day, Widget Days, Widget Motion. The app reads the gallery each time it starts and hands the list to the widget, so a change in Notion shows after the app is next opened.
- The widget holds no key and no drawings. It downloads the next few pictures and keeps them, so it also works offline.
- Extra large size on iPhones with iOS 27: the drawing with the 6 home page boops under it. A tap sends the boop from the app in the background, and the tile shows "Sent", "Try again" or "Open Sunzzari first".
- A tall drawing can be cut higher up: `top 0.1` in Widget Motion starts the square a tenth of the way down.
- Needs iOS 18. The app itself still runs on 17.6.
- Release needs the App Group `group.com.sunzzari.Sunzzari` and the id `com.sunzzari.Sunzzari.DinoWidget` in Apple's developer account, or the cloud build fails at Archive.

## 2026-11-30

### Every new restaurant gets an address and a pin

Elisa, 2026-10-07: "anytime a restaurnt is added to the guide location, address, lattitude should ALWAYS be added"; 2026-10-08: "Block the add".

- Add Restaurant now saves through the travel map server, the same gate the website and the Claude and Gemini add skills use. Save stays off until there is a Name, a Location and an Address.
- If the address does not pin, a new "Map link" field takes a pasted Google or Apple Maps link and the pin is read from it.
- The Home "Restaurants to try" + opens the full form on LA with Bookmarked on, instead of saving a name with no address.
- The Restaurants screen shows how many restaurants need an address and how many wait on review.
- Location picker gains the 10 options added in Notion since (Tuscany through Mexico City).

## 2026-11-22

### Recipe Bookmarks card reads Elisa's own recipe app again

Elisa: "if ive bookmarked it, to show on sunzzari app" (2026-11-20), then "Yes, build it" (2026-11-22).

- The recipe app now runs on Elisa's Mac instead of Cathy's server. The Mac sends her bookmarked recipes once a day to the Elisa Health server, and the card now reads that list (`https://elisa-health-backend.vercel.app/api/recipe-bookmarks`) instead of Cathy's old address.
- Tapping a bookmark opens that recipe at https://recipes.elisafazzari.com, which is served from her Mac, so it opens only while the Mac is awake.
- The card needs the new bookmarks key pasted once on each phone (Connect recipe bookmarks). The old key from Cathy's server no longer works.

## 2026-11-15

### Cloud builds pass Apple's upload check with HealthKit

- Builds 106-108 failed after the Health import landed. 106-107: HealthKit was off for the app ID in Apple's developer account (Elisa turned it on 2026-11-15). 108: signed and exported fine, then failed "Preparing build for App Store Connect". Added the second Health permission text Apple expects (`NSHealthUpdateUsageDescription`); it says the app never writes to Health, which is true.

### Health import: no overlapping days, Apple Health wins

Elisa: "make sure in this initial import you dont duplicate periods that are already in the notion (from elisa or cathy)", then "by duplications make sure its no days should be overlapping. the app data takes precedence over the notion data. if any days collide, the app data wins".

- Each Notion entry covers its start day plus 4 more (the same 5 days the calendar draws). Each Health period covers its first to last logged day.
- If a Notion entry shares any day with a Health period for the same person, the Notion entry is moved to the Health start date (its notes are kept). Any other Notion entries overlapping that same period are moved to Notion's trash, where they can be restored for 30 days.
- Health periods that overlap nothing are added; Notion entries that overlap nothing are left alone.
- The import reads Notion live every time; if Notion cannot be reached it changes nothing.
- The 5-day period length now lives in one place (`CyclePrediction.periodLengthDays`) for both the calendar and the import.

### Cycle pulls periods from Apple Health, including Cathy's from My Cycle

Elisa: "can you set up the sunzzari app to pull elisas period data from apple health", then "can you have cathys period info pull from my cycle app? also on elisas phone".

- A new "Apple Health + My Cycle" row on the Cycle screen (Elisa's phone only, never Cathy's) asks once for read access to Health's period data, then checks every time Cycle opens. Period starts from the last 12 months that are not already logged (within 10 days) are added to the shared Notion Cycle Tracker, so Cathy's phone sees them too. Entries logged by the My Cycle app are saved as Cathy's; all other Health entries are Elisa's. If Health has nothing, or nothing from My Cycle, the row says so and lists which apps it did find. Read-only: Sunzzari never writes to Apple Health.

## 2026-11-12

### Wine picker learns the Muscadet and the 5-star Barbaresco

Elisa: "/wine-picker-sync", then "barbaresco is 5/5". Re-derived from all 61 bottles.

- **Whites**: Loire Muscadet Sevre et Maine sur lie added (5-star, Vignobles Lacheteau).
- **Nebbiolo**: Bruno Rocca Barbaresco now rated 5-star, so Nebbiolo and Xinomavro lead
  the structured Old World lane. Burgundy holds 10 of her 15 five-star reds.
- The Trip Assistant's wine line carries the same lanes. Avoid list unchanged.

## 2026-10-29

### Wine picker learns the 11 bottles logged since June

Elisa: "run /wine-picker-sync". Re-derived from all 60 bottles in the Wine Collection.

- **Burgundy reds widened**: Pommard and Chambolle-Musigny join the village list (both
  5-star). Burgundy now holds 10 of her 14 five-star reds.
- **New Old World lanes**: Barbaresco under Nebbiolo, and Rioja Tempranillo.
- **California**: Sonoma Pinot (Three Sticks) added.
- **Whites**: Ladoix 1er Cru and Santenay added to white Burgundy.
- **Sparkling**: French Crémant and dry Lambrusco added as everyday bubbles.
- The Trip Assistant's wine line carries the same lanes. Avoid list unchanged.

## 2026-10-26

### Home: map opens where you are, LA-only restaurants, Travel at the bottom, no gaps

Elisa: "i dont understand why it says "LA to Vienna" on elisas map. it shoiuld default to
show the map of the city im in. also for restaurants, that should show bookmarked
restaurans IN LA ONLY ... TRAVEL WISHLIST SHOULDBE AT THE BOTTOM. AND I DONT LIKE HOW there
is weird black space".

- **Elisa's Map opens on the area you are standing in** (LA, SF Bay, or a travel area),
  centered on you from the first frame. Outside every area, or with no location yet, it
  opens on LA as before. Once you pick an area yourself it stays put, and Reset returns to
  the area you are in.
- **The Home banner no longer says "LA TO VIENNA"**: it reads "Our places" and "Opens on
  the city you're in".
- **Restaurants card shows LA places only.** Bookmarked restaurants elsewhere (Demel in
  Vienna, La Renommee in Paris) are untouched in Notion and still on the map; they just
  are not on this card. Locations like "LA / OC" count as LA.
- **Travel wishlist moved to the bottom**, full width.
- **No more black gaps between cards.** The checklists sit in two columns that end level,
  instead of a grid whose rows left empty space under the shorter card.

## 2026-10-25

### Home: Recipe Bookmarks card, from Cathy's recipe app

Elisa: "i want you to be able to display my bookmarked recipes from the recipe app"; "i
dont need to see images in the sunzzari app".

- **New card beside Home Cooking** lists the recipes bookmarked in the recipe app, titles
  only, sorted by title. Tapping one opens that recipe in the recipe app.
- **Connect once per phone:** tap "Connect recipe bookmarks", paste the bookmarks key,
  tap Connect. The key is checked against the recipe app before it is saved, and it lives
  in that phone's Keychain, never in the app itself, so changing the key needs no new build.
- **If the key is changed** in the recipe app, the card says so and offers to paste the new
  one. The "..." menu on the card replaces or removes the key.
- Read-only: bookmarking still happens in the recipe app. Reads
  `GET /api/integrations/bookmarks`.
### Elisa's Map: every place on one map, opens on LA

Elisa: "maybe around town should be changed to "Elisa's Map" but default filter to LA. then
i can pan to wherever. but hong kong restaurants should not come up for if im in LA. it should
be harder to expalnd my search but it should be possible".

- **Renamed** on Home, Hub and the map title. The screen reads the world answer from the travel
  map server (`/api/around-town/live?world=1`, falling back to `/api/around-town/world`, both
  with the app's key), so travel places (Paris, Vienna, Hong Kong...) are on it too.
- **Opens on LA.** An area menu (LA, SF Bay, each travel area with its count, Everywhere)
  replaces the LA / SF Bay chips. `AroundTownItem.Region` is now the server's area id.
- **Search stays in the area:** "5 matches in LA · 6 elsewhere · Search everywhere". The
  search sends the app's key (`world=1&area=`).
- **Show places in X** appears when the map comes to rest over another area with places
  (`TripMKMap.onRegionSettled`, optional; trips pass nothing). Near me ignores the area.
- Seen in the iPhone 17 Simulator against the live server: opens on LA (290 on the map), the
  menu, Hong Kong with all 4 Master Low Key pins, Show places in LA, dim sum 5 in LA then 11
  everywhere.

### Hub: Around Town is back, Restaurants and Activities are gone

Elisa: "make sure to add around town to hub. it got eliminated from that. also you can
eliminate restaurants and actiities because those are encapsulated on around town".

- **Hub has four cards:** Travel, Gallery, Wine, Around Town. Around Town is also still
  on the home page above the Boops.
- **Restaurants and Activities cards removed** from the Hub. Their screens still exist and
  still open from the home page's restaurant and activity lists.

### Maps: tapping a place keeps your zoom

Elisa: "we've just made a bunch of streamlined changes to the zooming/bubbles on the travel
app but they didnt get ported to sunzzari", then "Port only the tap-keeps-your-zoom fix to
the phone for now." The website's rule from 2026-10-21 ("when i click on an entry it zooms
very close and i dont always want that"), now on the phone.

- **A tap on a list entry keeps the zoom.** It went to street level every time. Now the
  map only moves if the place is out of view, and from far out it goes to city level,
  never street level (the website's zoom 12). A chain with several branches is still
  framed with all of them.
- **Out of view means what she can see.** A pin under Around Town's search results is
  out of view, and a moved map puts the pin in the open part below the list.
- **A far place jumps, a near one glides.** A long glide (LA to SF) was still flying
  when the pin opened, which stopped the map halfway out.
- **A place inside a bubble still opens.** If keeping the zoom leaves it in a bubble,
  the map zooms in a step at a time until it stands alone (never closer than the old
  street-level zoom).
- In the shared map (`TripMKMap` bridge), so Around Town and the trip day view both get
  it. Seen in the iPhone 17 Simulator on Around Town; the trip day view was not opened.

## 2026-10-11

### Around Town: on the home page, a cleaner search, three pin colours

Elisa: "the search feature is looking very bad. Look how clunky it is with the legend
still overlaying everything ... I don't want things coming up in SF if I'm just searching
for things in LA", then "i should be able to filter my search like been there? and turn
off bad", "make hide bad the default. make want to try as a special colored pin. also
havent tried vs tried", "move the around town to the home page. above the boops" and
"instead of want to try put bookmarked".

- **Around Town opens from the home page.** A row above the Boops opens the map. Its
  tile is gone from the Hub, which now has five cards. The Restaurants screen still
  links to the map.
- **The legend no longer sits on the search.** It is hidden while the search box is in
  use or a search is showing, and the two round map buttons stay at the bottom instead
  of riding up over the matches with the keyboard. Not seen with the on-screen keyboard
  up: the Simulator typed with the Mac keyboard.
- **The filter chips sit directly under the search bar.** They were below the results,
  where the legend covered them. With LA or SF Bay on, the header reads "5 matches in
  LA" with a tappable "2 more elsewhere", and a search whose matches are all in the
  other area says so instead of reading as nothing found. The "N on the map" line is
  hidden during a search, since the match list covers it.
- **Two new chips.** "Been There" shows only places we have been to; it and "Haven't
  Tried" switch each other off. "Hide Bad" leaves out places rated Bad and is ON by
  default, so a search for a Bad place by name finds nothing until it is switched off.
- **Three pin colours.** Gold is Bookmarked, blue is Haven't Tried, grey is Tried. The
  rating colours no longer colour a pin; the rating is still in the list row and the
  place's sheet. Gold and blue come from the travel map server (`colorFor`), grey is
  applied here so a Been There tick greys the pin at once. A place ticked both
  Bookmarked and Been There shows as Tried. Activities follow the same three colours.
- **"Want to Try" is now "Bookmarked"** on the legend, the chip, a place's sheet and
  the add and edit forms (activities said "Want to Do?"). The Notion column keeps its
  name, Thinking About.
- Trip maps are unchanged. `TripMKMap` is not touched; whether trip pins take the three
  colours is undecided (her words: "lets decide that later").
- The same chips, colours and names went live on the travel map website the same day
  (`elisa-travel-map` `c3a7fd7`, `a9898c5`).

## 2026-10-07

### Around Town: rating colours that show, chains with every branch in view

Elisa: "when something has multiple locations, it's not showing all the locations on the
map. It's just showing one of them. for example mian" and "there is a color legend that's
always on the map, but the colors don't actually show on the bubble, so it's completely
pointless."

- **Pins show their rating colour.** Every rated place is one we have been to, and
  been-there grey was covering all four rating colours: most of the map was grey. Grey now
  means "been there, not rated", and the legend says so.
- **A bubble takes the colour most of its places have**, instead of always amber. Trips
  keep amber (`bubblesTakePinColor` on `TripMKMap` is opt-in).
- **A chain shows all its branches.** A search frames every match across the whole area,
  Orange County included, and tapping a chain in the list frames all of its pins instead
  of jumping to one. Mian's three (Costa Mesa, San Gabriel, West Adams) are in view
  together. Browsing with no search keeps the LA-proper frame.
- **An area search leaves off branches outside the area**: "cafe in san gabriel valley"
  no longer draws a matching chain's Santa Monica branch. The server names the pins to
  hide; the app just skips them.
- The rest of this round is on the travel map server and needs no app build: a place with
  a blank Location in Notion is no longer dropped (why "jian bing" could not find Yu Ji
  Stone Mill Chinese Crepes), a row with an address and no pin is pinned automatically,
  "Chinese" also covers Taiwanese, and results come back best-rated first.

## 2026-10-06

### Maps: single pins instead of bubbles, search matches in a list, and the dot no longer hides pins

Elisa: "i searched jian bing and nothing acame up. also, the bubbles are over-clustering.
i want to see individual entries where I can, but now I just see bubbles. Bubble should
only be used in the case where there are too many bubbles to display. Also, if there are
multiple hits for a search term, all of the items should be highlighted on the map, and a
list should be shown."

- **Her own location dot was hiding the pins around her.** The dot's view is 80 points
  wide to hold the heading cone, and MapKit dropped every pin and bubble under that
  square. On the full LA map that removed the three biggest bubbles (278 of 387 places)
  whenever location was on. The dot no longer collides with anything. Trips had the same
  fault and get the same fix.
- **Bubbles only when crowded.** MapKit merged two pins the moment they touched. Now,
  with 40 pins or fewer in view, every pin is drawn on its own; past that, bubbles come
  back. Places at the same address still share one bubble, and a tap lists them. This is
  `TripMKMap`, the app's one map, so trips and Around Town both change.
- **A list of matches under the search bar.** Every match is listed (about three rows,
  then it scrolls). A match with no pin comes first and says "No pin yet - tap to find
  it", which is why "jian bing" looked like it found nothing: it was found, had no pin,
  and showed only as a count. Tapping a pinned match points the map at it.
- **Matches are framed together below the list**, not under it. The map takes a new
  opt-in `topCover` so a fit keeps pins clear of whatever the screen puts on top. Trips
  pass nothing and frame as before.
- The lists of a bubble's members, of places with no pin, and of search matches now
  share one row view.
- "jianbing" typed as one word finds Jian Bing too; that fix is on the travel map server.

## 2026-10-05

### Around Town: a search bar that takes a name or a question

Elisa: "i want a search feature. either keyword search or claude ai search like 'jian
bing in rowland heights' or chinese food near me. and i want to be able to search by
name". Around Town on the phone had chips and no search at all.

- **A search bar above the chips.** Type a name ("bestia") or a question ("chinese food
  near me", "cafe in san gabriel valley", "tacos i haven't been to"). The map narrows to
  the matches and re-frames on them; a line under the bar says how the question was read.
- **It is a keyword search, not Claude, so it costs nothing per search.** It finds our own
  saved places by the words written on them: name, neighborhood, address, Good For, Top
  Dishes, Comments.
- **The travel map server reads the question** (`/api/around-town/search`), the same code
  the website's search box runs, so the phone and the website cannot answer differently.
  `AroundTownService.search` asks; there is no Swift copy of the matching.
- **Near me**: a new chip, also switched on by typing "near me". Within 5 miles, nearest
  first; if nothing is that close, the 5 nearest, and it says so. Worked out on the phone:
  the question is sent to the server, the location never is. Only the pins that are
  near are drawn, so a chain with one branch close by does not also show its branch
  across town.
- **No signal:** the bar falls back to matching names and says so.
- **One search bar in the app.** The "Ask Claude..." bar on My Restaurants moved into
  `Views/Shared/AskSearchBar.swift` and both screens use it. My Restaurants looks and
  behaves as before, and still asks Claude.
- `TripMKMap` is untouched, so trips are unaffected.

## 2026-10-02

### Around Town: Edit a restaurant from its pin, and saves no longer look lost

Elisa: "can i toggle want to try on the app? or add my reviews on the app?" Want to Try
was already on the pin sheet; reviews could only be edited from the Restaurants list.

- **"Edit" on a restaurant's pin sheet.** It opens the same edit screen the Restaurants
  list uses (been there, want to try, preference, review, top dishes, address, good
  for), not a second copy. Activities have no edit screen, so they get no button.
- **The form opens from Notion's row as it is that second.** It saves every field, so
  starting from the map's copy could have written an old review back over a newer one.
  New `NotionService.fetchRestaurant(id:)` reads the one row; the list and this read
  share one parser.
- **Around Town now reads a live copy from the server.** The cached copy it was reading
  was found 64 minutes old, so a "Want to Try" or a review saved on the phone could
  have looked unsaved when the map was reopened. `AroundTownService.fetchPlaces` asks
  `/api/around-town/live` first and falls back to the cached route.
- **Needs the travel map server change pushed first** (same day). Until then the app
  quietly uses the cached route, as before.
- Checked in the simulator: Edit opens the form with the place's real review; Cancel
  returns to the map. A save was not tested, to keep test edits out of the real list.

### Around Town: "Haven't Tried" is one chip, not a switch

Elisa: "whats the point of the "around town" button on the round town page?" then "make
the havent tried a single chip".

- **The "Around Town | Haven't Tried" switch at the top of the map is gone.** Its
  "Around Town" half only meant "show everything" and repeated the page title.
- **"Haven't Tried" is now an on/off chip** at the end of the filter row, after "Want to
  Try", the same as the website. On hides the places we have been to; off shows
  everything. "Clear" turns it off with the other filters.
- The filter bar is one row shorter, so the map gets that space back.
- Checked in the simulator: 387 places on the map with it off, 150 with it on, back to
  387 when tapped again.
- Only the Around Town screen changed. Trip maps and `TripMKMap` are untouched.

### Wine Picker: log the one you tried

Elisa: "is there also a flow to add a wine bsaed on the picker? like "sleect the one i
tried" from the menu adn then add it with all the necessary data fields".

- **"Log one I tried" on the pick screen.** It reads every wine in the photo and lists
  them (name, producer, vintage, region, type, price). Tap one and the usual New Wine
  form opens with name, type, producer, vintage, region and cost already filled in.
  Rating, where it was bought and notes are left for her. Nothing is saved until she
  taps Save Wine; a saved wine shows "Added" in the list.
- **One extra paid read, only when the button is tapped.** The list is kept for that
  photo, so going back and forth does not pay twice.
- **Only what the photo shows.** The reader is told to leave producer, vintage and price
  blank when they are not visible. A line it cannot make sense of is skipped, not
  guessed at.
- **One Add Wine form, not two.** `AddWineView` gained an optional `prefill`; the picker
  opens that same form. Add Wine from the Wine hub is unchanged.
- **Tested live on a 31-wine list:** all 31 came back with the right producer, vintage,
  region, type and price, in roughly 10 to 20 seconds. Wines with no vintage on the list
  kept a blank vintage.
- **Known limit:** the backend function has a time cap, so a much longer list (untested
  past 31 wines) may time out with the usual "taking longer than usual" message. The
  answer format was kept to one short line per wine to leave as much room as possible.
- **The pick no longer shows stray `**` symbols.** The sommelier marks bold and italic
  with asterisks and the app was printing them as-is. They now draw as bold and italic.

### Wine Picker takes a typed note

Elisa: "add a feature to my wine feature in the app that lets me type notes. for
example (" i want a white" or "red" or wines by the galss only")".

- **A notes box on the photo screen**, above "Pick for us": "Anything specific?
  (optional)". Whatever is typed there is sent with the photo as a requirement that
  comes ahead of the usual taste profile, so "a white" gets a white. If nothing in the
  photo fits the note, the sommelier is told to say so instead of picking something
  else. Left blank, the picker behaves exactly as before.
- **The note stays put across "Try Another"**, so the second page of the same wine list
  needs no retyping. Closing the Wine Picker clears it.
- **The note rides in the request, not in the taste profile.** `winePickerSystemPrompt`
  is untouched and still owned by `/wine-picker-sync`.
- **Fixed on the same screen:** a wide (landscape) photo stretched the whole column past
  both screen edges, so the button ran edge to edge and left-aligned text was cut off.
  The photo now stays inside the margins.

### Locations come from the travel map server, the same as the website

Elisa: "the overall goal is to make the locations on my app and web app functional
(these two things should be synced in terms of function)" and "the same data is used
for both and the same features should be used for both". The app no longer decides
where a place is. It asks the travel map server and draws the answer.

- **Around Town loads `/api/around-town`** (new `AroundTownService`): places, saved
  pins, chain branches, colours and areas, computed by the same code that draws the
  website. The last answer is kept on disk, so the map still opens offline. The app's
  own Around Town Notion reading, its region word lists and its geocoding loop are
  deleted (`PlaceGeocoder.swift` is gone).
- **Trip maps load `/api/trips/<id>/pins`**: one request per trip instead of one per
  item, cached on disk for offline. Trip content is still read from Notion as before.
- **No Google lookup.** The Google Places address search a cloud session added earlier
  today (never merged) is removed. `AddressLookupField` now calls the server's free
  lookup (OpenStreetMap and the US Census), and tapping a match sets the address and
  its pin. The Open Now filter's existing Google call is unchanged.
- **Restaurant edit screen kept** (Elisa's call): tap a restaurant to edit Been There,
  Want to Try, Preference, Review / Comments, Top Dishes, Address, Neighborhood,
  Location and Good For; swipe right to mark Been There. Address and pin save through
  the server (`/api/places/<id>`), everything else straight to Notion.
- **Adding a restaurant or activity saves its pin** the same way, right after the row
  is created.
- **A "+" on Around Town** opens the app's existing Add Restaurant / Add Activity
  forms (no new form), the same job as "+ Add place" on the website. The map reloads
  when the form closes.
- **"Find it"** on any Around Town place with no map location: look it up, tap the
  match, save, and the pin appears.
- **Every branch of a chain gets its own pin** (her request), on Around Town and on
  trips, through `TripMKMap`, still the app's only map. A tap on a branch opens the place.
- **"LA proper" fit** (paused 2026-09-15, now in): fitting on LA no longer zooms out to
  San Diego or Orange County. Which frame a pin belongs to is the server's call.
- The app signs in to the server's lookup and save with the Notion key it already
  carries (Elisa, 2026-10-01: "use the notion key"). No new app secret, no new server
  setting and no Xcode Cloud change.

## 2026-09-14

### Around Town moved onto the trip map

- **Around Town now renders on `TripMKMap`, and two maps were deleted.**
  `RestaurantMapView` (718 lines) and most of the old `AroundTownMapView`
  are gone. `AroundTownItem` grew an `asTripItem` conversion, so the one
  remaining map draws both surfaces. `TripMKMap` gained an opt-in `styleFor`
  hook for Around Town's pin colours; trip rendering is unchanged. A fix to
  the map now reaches both screens instead of one.
- **A fit never spans LA and the Bay.** `TripMapView` gained an opt-in
  `fitScopeIds`. Left undefined it fits everything, which stays right for a
  trip whose items are all in one place. Around Town scopes the fit to a
  single area: the explicit LA / SF Bay chip if one is set, otherwise
  whichever area holds more of the pins on screen. Pins outside that area
  stay on the map and stay tappable, they just never stretch the frame.
- **The pin-style lookup was quadratic.** `AroundTownMapView` was scanning
  the whole item list for every annotation it drew. Replaced with a
  dictionary built once.

## 2026-09-08

- **Opening a trip opens the map, every time. Today is a filter on it.**
  `TripTodayView` was rebuilt around the map rather than sitting beside it.
- **Tapping an event points at the map instead of opening a sheet.** Selecting
  a day's event now moves and highlights the pin, so the map stays the thing
  you are looking at.
- **Every geocode is anchored to the trip's country, and cached results are
  re-fetched.** `TravelService` was resolving place names without a country
  hint, which put pins on the wrong continent for ambiguous names. Existing
  bad cache entries are refreshed rather than trusted.

## 2026-09-07

- **One map on iOS, not two. `TripDetailView` retired.** `TripDetailView`
  (497 lines), `TripBottomSheetView`, `TripFilterBar`, `TripSidebarView` and
  `TripSortPicker` all deleted, about 1,300 lines removed. Their jobs moved
  into `TripTodayView` and the shared map.
- **Assistant highlighting restored, two more duplicate surfaces dropped.**
  `ItineraryWebView`'s duplicate rendering path removed.

## 2026-09-06

- **New Trip Today screen, for using a trip rather than planning one.**
  `TripTodayView` plus `TripDayPlanner` and `TripTime`, roughly 1,200 lines.
  Shows what is happening now and next, in the trip's own timezone.
- **The day page was rebuilt around what is actually settled**, so
  unconfirmed items stop reading as plans.
- **Opens where she left off.** New `TravelResume` remembers the last trip
  and day. The assistant is now reachable from the day screen, and the app
  stopped over-claiming that something was booked when it wasn't.
- **Finished days dim in the trip's timezone**, and the offline itinerary
  message came back.
- **Day map, last-minute add, and clusters that can actually be opened.**
  New `QuickAddItemSheet` for adding something on the day. Tapping a cluster
  now expands it instead of doing nothing.
- **Trip items prefer their Address when geocoding**, falling back to the
  name only when there is no address.

## 2026-08-24

- **Around Town and the restaurant map got real geocoding.** New
  `PlaceGeocoder`, region refinement, and working callouts, replacing
  approximate placement.
- **Fixed the stacked-bubble dead end**, wrong pin colours, and rows that
  were being dropped from the map silently rather than surfaced.
- **Travel wishlist: Home entry point and a full list screen.** New
  `TravelWishlistView`, wired into the Home checklists.

## 2026-08-19

- **Fixed Xcode Cloud by generating `Secrets.GooglePlaces` in
  `ci_post_clone.sh`.** Every cloud build had been failing at Archive with
  "Type 'Secrets' has no member 'GooglePlaces'" since the Open Now filter
  shipped, so builds 70 to 75 never reached TestFlight and both testers lost
  access to the app for about three months. Local builds passed the whole
  time, which is why it went unnoticed. Any new `Secrets` member must be
  added in three places: the local `Secrets.swift`, `ci_scripts/ci_post_clone.sh`,
  and `Sunzzari/Config/Secrets.template`.
- **Fixed Home tap targets, wired the period row, fixed the chip picker.**

## 2026-08-18

- **Home checklists.** New `HomeChecklistSection` and `HomeListsModel`, about
  630 lines, plus fixes to Hub card tap targets.

## 2026-07-09

- **Travel fixes:** the offline itinerary cache, the Near Me location flow,
  stale geocodes, and error states that previously showed nothing.
  `TripTypeLegend` removed.

## 2026-06-24

- **Stories: permanent header entry point**, falling back to the archive when
  nothing is live.

## 2026-06-21

- **Thinking About toggle** added to the restaurant and activity add forms.

## 2026-06-19

- **Around Town home map (LA + SF Bay)** with Thinking About / Done intent.
  First version of `AroundTownMapView`.

## 2026-06-12

- **The broken Day/newsletter view was replaced with a live itinerary viewer.**
- **Wine picker: graceful timeout and human error messages** instead of a
  hang with no explanation.

## 2026-06-10

- **Wine picker taste profile rebuilt Burgundy-forward**, from a re-evaluation
  of the Notion wine database.

## 2026-05-19

- **Open Now filter on the restaurant map**, via the Google Places API. New
  `PlacesService`. (This is the change whose secret broke Xcode Cloud - see
  2026-08-19.)
- **Fixed Clear All not cancelling an in-progress Open Now fetch.**

## 2026-05-18

- **Google Maps-style heading cone** on the trip and restaurant maps.

## 2026-05-17

- **AI Trip Assistant added to the travel map.** New `TripAssistantSheet`,
  `TripAssistantResponse`, and assistant support in `AnthropicService`.
- **Assistant results persist**, with source badges, a selected state, AI pin
  highlighting, and a date-filter bypass so a result is never hidden by the
  current filter.
- **Clusters burst open when an assistant result is selected.**
- **The bottom sheet hides while the assistant is open**, and items with no
  location are handled instead of silently skipped.
- **The chip filter bar was replaced with a compact dropdown filter sheet.**
- **Fixed a zoom crash**, wired up the info button, and put notes in the
  callout.
- **Fixed type legend overflow, sparkles visibility, and keyboard dismissal.**

## 2026-05-13 (later)

### Stories follow-ups

- **Embedded IG-style camera.** Tapping the Stories tab now opens
  directly into a fullscreen in-app camera (live preview, shutter,
  flip, library thumbnail) instead of the old system camera flashed
  behind an "Add a photo" intermediate screen. The intermediate
  picker is gone.
- **No more zoom-crop in compose.** Photos render with `scaledToFit`
  + blurred backdrop, so the entire frame is visible while composing
  and the baked upload matches what you see.

## 2026-05-13

### Stories overhaul

- **New Today header story ring (IG-style).** When the partner has active
  stories, a colored avatar ring appears in the Today page header next to the
  inbox bell. Solid accent ring when there are unseen stories, faded grey once
  everything has been watched. Tap opens the fullscreen story tray.
- **Stories tab is now a pure compose launcher.** Tapping the Stories tab
  always opens the new-story flow directly; viewing partner stories happens
  from the Today header. Returns to Today after post or cancel.
- **Stories Archive moved to More.** New "Stories Archive" row in the More
  tab navigates to all past archived stories. The old in-tab archive button
  is gone.
- **Instagram-style compose (full rewrite).** Fullscreen photo, tap the photo
  to write a caption inline with keyboard, drag the caption pill to position,
  floating "Aa" button to re-edit. Location field removed.
- **Camera defaults to flash off.** `cameraFlashMode = .off` on capture.
- **No more flash-of-compose-step before camera.** The picker placeholder
  stays hidden behind the camera slide-up; reveals only if the camera was
  cancelled or unavailable.
- **Replay screen no longer blacks out the last frame.** Replaced the
  full-screen dim and giant Replay circle with a small glass-blur Replay pill
  + minimal Close. The final story photo stays fully visible behind.
- **Notifications now count UNSEEN stories instead of total daily count.**
  New `SeenStoriesStore` tracks viewed story IDs locally. Inbox titles read
  "Elisa posted 3 stories" only for stories you haven't watched yet, and
  auto-mark the entry read when the bucket is fully viewed.

### Build / project

- **Restricted supported platforms to iOS only** (`iphoneos`,
  `iphonesimulator`). Previously included `macosx`, `xros`, and `xrsimulator`,
  which made Xcode previews fail with a UIKit-not-found error in
  AnthropicService and Mac App provisioning errors. Previews now build.
- `SDKROOT` pinned to `iphoneos`, `TARGETED_DEVICE_FAMILY` reduced to `1,2`
  (iPhone + iPad), `XROS_DEPLOYMENT_TARGET` removed.
