# CLAUDE.md

## Data rule

Read-only server except `maps_open_in_maps`, which only shows places in the Maps app.

**Tests run against fakes** — `FakeMapService`, data invented for the test (public landmarks, invented addresses). Never the owner's real places, home, searches or location.

**Debugging against the live MapKit service is the owner's call, not yours.** Every live call sends its query to Apple's servers. Ask in chat as an explicit choice they can pick, saying exactly what you will run, what query leaves the Mac, and that nothing is created or changed. A yes covers that run only. Use public landmarks and few requests: MapKit throttles. Never call `maps_open_in_maps` live without asking.

## What this is

A local MCP server (Swift 6, stdio transport) exposing MapKit. **Queries leave the Mac** for Apple's maps servers: say so in the README and declare openWorldHint on every tool that sends a query. No account, no key, no user location.
## Apple frameworks

[MapKit](https://developer.apple.com/documentation/mapkit): `MKLocalSearch`, `MKLocalSearchCompleter`, `MKLocalPointsOfInterestRequest`, `MKMapItemRequest`, `MKGeocodingRequest`, `MKReverseGeocodingRequest`, `MKDirections`, `MKMapSnapshotter`, `MKLookAroundSceneRequest`, `MKLookAroundSnapshotter`, `MKMapItem.openMaps`. [GeoToolbox](https://developer.apple.com/documentation/geotoolbox) `PlaceDescriptor`. No `CLGeocoder` or `MKPlacemark`: both are deprecated since macOS 26.

## Native surface not used

Map views, annotations, overlays and renderers (interface only); `MKLookAroundScene` (no public properties); opening hours and place card content (`MKMapItemDetailViewController` is interface); transit itineraries; the user's location (`MKMapItem.forCurrentLocation` carries none; that is a CoreLocation server); `MKMapSnapshotOptions.mapRect`.

## Commands

```bash
swift build
swift build -c release
swift test
./scripts/pack.sh
```

## Architecture

**Apple silicon only, deliberately**, as `apple-calendar-mcp`: `pack.sh` builds arm64 alone and fails otherwise. Minimum macOS 26.0: gate anything newer behind `#available(macOS 27.0, *)`, as the eleven point of interest categories in `MapKitNames.swift` are; do not use symbols that exist only in the 27.3 SDK, so that Xcode 27.2 can build it.

**App Sandbox and the log folder only.** MapKit's requests go through a system service, so the network entitlement is not needed; `VersionTests` holds `entitlements.plist` to the sandbox and `/Library/Logs/codes.eneko.mcp/`. Add an entitlement only after seeing a tool fail without it in the signed binary.

**`MapService`** is the seam: `SystemMapService` (MainActor, MapKit) in production, `FakeMapService` in tests. `MapTools` validates arguments (`Arguments`), calls the service and renders (`Format`); `ToolCatalog` holds the schemas and descriptions, quoting `Configuration` by interpolation.

**What MapKit answers with an exception or a crash is refused first**: coordinates and spans out of range, a zero span, a `PlaceDescriptor` with no valid address or coordinate (it stops the process from macOS 27), a camera out of range, both `region` and `camera`.

**MapKit does not page.** `ResponseCache` keeps a search, a points-of-interest search, a geocode and a route calculation for `Configuration.responseLifetime`, so `offset` reads the copy. A failed call is not kept.

**Images.** `MKMapSnapshot.image` is an `NSImage` whose representation reports 0×0 pixels; it still draws. `SnapshotEncoding` draws it into a bitmap of the size asked for, refuses a blank result and encodes a JPEG within `Configuration.longestImageBytes`, shrinking when needed.

**Main queue.** MapKit's completion handlers run on the main queue: `main.swift` is top-level async code, which keeps the main queue drained while `SystemMapService` awaits.

**Every call runs under `Deadline`** and is abandoned after `Configuration.callTimeout`; MapKit requests are reads, so repeating one is safe, but MapKit throttles.

**What a call names.** `MapTools` returns a `Reply` with the objects it touched, so no tool can leave them out. A map item looked up by identifier and the two ends of a route given by identifier are named by `Format.object` (name and town, or "an address in <town>", with the identifier; never a street or coordinates). A search text, an address, a coordinate and the places a search returned are never objects: those calls give only a count, because the log would otherwise hold what the person searched for. `LogTests` holds this. The service returns a route's two ends (`Journey`) so results and the log can name them.

**Version.** Three files carry it and must agree: `extension/manifest.json`, `MapsMCPServer.version` and `CFBundleShortVersionString`; `VersionTests` checks them.

## Diagnostics

Logs go to stderr through `Diagnostics`. stdout is the JSON-RPC stream: never `print`. Do not log a query, an address, a coordinate, an identifier or an error's `localizedDescription`; log a fixed event, the tool name, the error's kind and a duration.
