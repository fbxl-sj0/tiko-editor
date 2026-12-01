<!-- Project: Tiko Editor. File: LOCAL_CHANGES.md. Purpose: Record application-owned omaGUI changes. -->

Tiko keeps a separate 9-point Cascadia Mono pack for its keyword-list controls.
The backend reserves font ID 43 for the pack and keeps the existing external
font range at IDs 11 through 42. Font loading, availability, cleanup, TextBox
bounds, and the application build scripts include the new slot and asset.

`LOCAL_CHANGES.patch` records the runtime changes against the synchronized
omaGUI source. Tiko's saved font preference IDs remain independent of backend
font slots.

<!-- end of LOCAL_CHANGES.md -->
