# apple-maps-mcp

A local MCP server, written in Swift, that gives Claude access to Apple Maps on macOS through [MapKit](https://developer.apple.com/documentation/mapkit) and nothing else. It ships as a Claude desktop extension (`.mcpb`) and runs inside the App Sandbox. Each of its 13 tools is a permission switch in Claude.

## Your queries leave this Mac

MapKit answers from Apple's maps servers. Every tool except `maps_status` sends what it is asked about (search text, addresses, coordinates, map item identifiers) to Apple, and the answer comes back. There is no account and no API key, and the server never reads your location. Ask for what is needed and nothing more.

## Tools

Every name is MapKit's: arguments and results use MapKit property names, enumerations by their Swift case names, coordinates as latitude then longitude in degrees, dates in ISO 8601, distances in metres and times in seconds. Results are JSON. A map item, and each end of a route, is shown by its name and address beside its identifier.

| Tool | Effect | MapKit |
|---|---|---|
| `maps_status` | read | `MKLocalPointsOfInterestRequest.maxRadius` and this server's limits; sends nothing |
| `maps_search` | read | `MKLocalSearch`, `MKLocalSearch.Request` |
| `maps_complete_search` | read | `MKLocalSearchCompleter` |
| `maps_search_points_of_interest` | read | `MKLocalPointsOfInterestRequest` |
| `maps_get_map_item` | read | `MKMapItemRequest` by identifier or by GeoToolbox `PlaceDescriptor` |
| `maps_geocode` | read | `MKGeocodingRequest` |
| `maps_reverse_geocode` | read | `MKReverseGeocodingRequest` |
| `maps_get_directions` | read | `MKDirections.calculate()`, `MKRoute`, `MKRouteStep` |
| `maps_get_route_polyline` | read | `MKRoute.polyline` |
| `maps_get_travel_time` | read | `MKDirections.calculateETA()`, transit included |
| `maps_snapshot_map` | read | `MKMapSnapshotter`, `MKMapCamera`, the three `MKMapConfiguration` classes |
| `maps_snapshot_look_around` | read | `MKLookAroundSceneRequest`, `MKLookAroundSnapshotter` |
| `maps_open_in_maps` | update | `MKMapItem.openMaps(with:launchOptions:completionHandler:)`: opens the Maps app and shows places |

Results are bounded: rows come one page at a time (`limit`, `offset`), and a result that does not hold everything says so in its first lines. MapKit does not page, so a search, a geocode and a route calculation are kept for five minutes and the next page reads from that copy. Images are one JPEG of at most 1568 pixels a side and 1.5 MB. A call not finished after 60 seconds is abandoned with an error.

## What it can reach

The server runs inside the macOS App Sandbox with two entitlements: the sandbox itself, and read and write access to `~/Library/Logs/codes.eneko.mcp/`, where it writes its log. It reads and writes no other file, has no network entitlement (MapKit's requests go through the system's maps service) and sends no Apple event. macOS asks for no permission, because MapKit needs no location, and the server asks for none at launch.

`maps_open_in_maps` is the one tool that does anything outside the server: it opens the Maps app and shows places, visible to whoever is at the Mac.

## Log

Every call is logged to `~/Library/Logs/codes.eneko.mcp/apple-maps-mcp-<date>.jsonl`, one JSON object a line, readable by your account only and kept for 90 days. A line holds the time, the server and its version, the tool, its effect, the kind of object, how many results there were, the outcome, the kind of error and the duration. A map item looked up by identifier, and a route between places given by identifier, are named by name and town beside the identifier, or "an address in <town>" when the place has no name (names cut to 60 characters); a street address and coordinates are never logged. A search text, an address or a coordinate you typed, and the places a search returned, are never logged: only the kind of call and the count.

## What MapKit does not give

Opening hours and other place card content, reviews, transit itineraries (transit gives travel times only), the user's location, and any property of a Look Around scene. Map views, overlays and annotations are interface only and are not exposed.

## Requirements

macOS 26.0 or later on Apple silicon, Xcode 27.2 or later to build. Eleven point of interest categories that MapKit added in macOS 27 (such as `scenicView` and `visitorCenter`) are offered only on macOS 27.

## Build

```bash
swift build
swift test
./scripts/pack.sh
```

The tests run against `FakeMapService` and never reach Apple's servers; the image encoder is tested on drawn bitmaps. `pack.sh` builds for arm64, embeds `Resources/Info.plist`, signs with `Resources/entitlements.plist`, checks that the sandboxed binary still answers `tools/list` and that every tool is described, named and declared, takes the icon of Maps from the Mac when it is installed and uses a drawing of its own when it is not, and writes `dist/apple-maps-mcp.mcpb`. Set `MCPB_SIGN_IDENTITY` to a signing identity; without it the binary is signed ad hoc.

## Known limits

- **Run against the packed, signed and sandboxed server, with invented data:** `initialize`, `tools/list`, a call with a wrong argument, a call without a required argument and `maps_status`. Nothing that reaches Apple's servers was run through this package.
- **Seen answering in a sandboxed binary with no network entitlement, with the same MapKit code:** `maps_search`, `maps_geocode`, `maps_reverse_geocode`, walking directions, a transit `maps_get_travel_time`, `maps_snapshot_map` and `maps_snapshot_look_around`. `maps_complete_search`, `maps_search_points_of_interest`, `maps_get_map_item` and automobile or cycling directions go through the same system service but have not been run.
- **`maps_open_in_maps` has never been run.** It opens the Maps app, and it is implemented from the documented interface.
- `maps_complete_search` returns what the completer holds after it has been quiet for 0.4 seconds; a fragment MapKit never answers ends with a timeout error after 15 seconds.
- MapKit throttles frequent requests (`loadingThrottled`) and publishes no figure.
- A map item identifier can change or stop resolving; several can name one place.
- A route's start and end given by coordinates have no name or address, because MapKit has none for them.

Not affiliated with or endorsed by Apple Inc.
