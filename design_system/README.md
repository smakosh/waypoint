# Night routes

Waypoint borrows the visual language of a flight map. A point marks a choice, a line marks a route, and a break in that line means the route needs attention. The globe is an illustration, never a claim about the Mac’s position.

Leave the sky around each mark quiet. The meticulously drawn arcs can sweep across a whole page, but they must become still behind type. Line weight and the alignment of every endpoint matter more than the number of paths on the map.

Daylight uses pale blue and deep teal. At night the same geometry turns midnight blue, with mint light at the point of connection. Amber belongs to a warning. A label always carries the meaning even if the reader cannot distinguish the colors.

The menu bar glyph, the icon and the route panel should read as the same instrument at different scales. Use rounded type for the destination and monospaced numerals for addresses. Give fine labels and the smallest marks the same painstaking attention as the headline.

## Working sizes

The popover is 380 × 536 points, with 16-point gutters and a 4-point spacing grid. Use the system typeface, native symbols and semantic text colors. See `Style` in [Panel.swift](../Sources/Panel.swift).

Run `make test` to capture Aqua and Dark Aqua panels using only test data. Use these snapshots for public artwork. The globe uses public-domain [Natural Earth](https://www.naturalearthdata.com/about/terms-of-use/) land outlines.
