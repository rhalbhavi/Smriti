# Caregiver Circle Map

The caregiver Dashboard includes a Circle Map card. The card is not routed from regular-user navigation. It filters members by their accepted caregiver connection, current Circle, and `share_location` consent. The location list and markers use the existing `circle_locations` records, and the card listens for permitted Supabase Realtime changes.

## Offline map data

The renderer uses `flutter_map` with the MIT-licensed `flutter_map_mbtiles` raster provider. On Android, iOS, Linux, macOS, and Windows, the card looks for a regional `.mbtiles` file in the app support directory under `offline_maps/`. The first file in that directory is used. There is no network tile fallback. The attribution shown on the map is `© OpenStreetMap contributors`; only install packages whose source and distribution terms support that attribution. Do not bulk-download from the public OpenStreetMap tile servers.

The repository does not include regional map data. Web rendering and offline-region download/update/delete management are not implemented. To add a region, provision an authorised OSM-derived raster MBTiles package into that directory through a trusted distribution process. Check the source licence, coverage, zoom levels, size, and attribution before distribution.

## Sharing behavior

Location sharing remains an explicit, user-started one-shot action in My Circle. The client refuses to send a report unless the account has an active caregiver connection with `share_location` enabled. Each row stores coordinates, reported accuracy, device timestamp, and server timestamp. Realtime only refreshes the caregiver view; it does not make the recipient device report continuously or in the background. Location reads continue to be protected by the existing caregiver RLS policy.

Apply `supabase/migrations/202612250001_circle_location_metadata.sql` after the caregiver connection migration to add location metadata and publish the table for Realtime when the Supabase publication is available.
