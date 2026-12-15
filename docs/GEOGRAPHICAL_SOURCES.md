# Geographical sources

Every outside source used for the Toronto map, with its licence and what it was
used for. Only derived numbers (positions, distances) and our own drawings go
into the repository. No map tiles, imagery or raw extracts are copied in.

Collected 2026-12-06 for the waterfront and island restructuring ([World
geography](WORLD_GEOGRAPHY.md)).

## Used

| Source | Licence | Used for | How |
|---|---|---|---|
| OpenStreetMap via the Overpass API (overpass-api.de) | ODbL 1.0, © OpenStreetMap contributors | Street centrelines (Front, King, Queen, Dundas, Queens Quay, Bremner, Yonge, Bay, York, University, Simcoe, Spadina, Bathurst, Church, Jarvis, Sherbourne, Parliament, Cherry). The Lake Ontario shoreline near Toronto (member ways of the "Lake Ontario" water relation). Toronto Islands outlines (relation 1740345 Centre Island, 11005098 Middle Island, and the islet ways). Ferry docks and routes. Billy Bishop aerodrome (relation 85471) and runways 08/26 and 06/24 | `tools/geo/waterfront_projection.py --fetch` downloads the extracts to a folder outside the repo. The tool projects them into studs. Derived points are in `docs/geo/reference_points.json` (ODbL, attributed), and the drawings are `docs/geo/layout-option-*.svg` |
| OpenStreetMap buildings, building parts and parks via the Overpass API | ODbL 1.0, © OpenStreetMap contributors | Footprints, heights, storeys, materials, roof shapes and names of the buildings between Front St and Queen St, University Ave and Jarvis St, the parks and gardens there, and the street centrelines | `tools/geo/toronto_blocks.py --fetch` downloads them outside the repo. The tool fits them to the in-game blocks. Each `src/server/World/RealBlocks/Data/<Area>.lua` (FinancialDistrict, StLawrence) is a **derived database under the ODbL**: keep its attribution header, and credit OpenStreetMap contributors in the game's credits. Names are kept for reference only and never shown |
| Existing in-repo layout (`TorontoLayout.lua`) | Project's own | Station positions (taken earlier from OSM along Yonge St and scaled by zone), street positions, landmark sites | Read as the mainland's current, authoritative in-game positions |

Main OSM objects referenced:

| Feature | OSM object | Position (lat, lon) |
|---|---|---|
| Union subway station (TTC), the projection origin | node 6997477908 | 43.64453, −79.38038 |
| Jack Layton Ferry Terminal (City of Toronto) | nodes 89162451, 124499329, 388511945 | about 43.6402, −79.3751 |
| Centre Island ferry dock | node 89162403, way 1175136270 | 43.62247, −79.37841 |
| Hanlan's Point ferry dock | node 56794382 | 43.62789, −79.38907 |
| Ward's Island ferry dock | way 251286976 | 43.63142, −79.35782 |
| Ferry routes: Centre Island, Ward's Island, Hanlan's Point | ways 10427160, 13538984, 33910090 | |
| Billy Bishop Toronto City Airport | relation 85471; runways: ways 5687568 (08/26) and 7769081 (06/24) | centre 43.62789, −79.39619 |
| Airport ferry, mainland and island terminals | way 4078842; nodes 21631730, 2268994634 | |
| Mainland harbour shoreline | ways 22952597, 1249107412 (and others east and west) | |

Attribution, wherever derived data or drawings appear: "© OpenStreetMap
contributors, ODbL 1.0 (openstreetmap.org/copyright)". The SVGs carry it. A
public release should also credit OpenStreetMap in the game's credits.

## Still to collect (not used yet)

| Need | Source to use | Licence | Why it matters |
|---|---|---|---|
| Harbour and nearshore lake depths | NOAA NCEI Great Lakes bathymetry (Lake Ontario) | US federal, public domain | Depths are gameplay values until then (`Regions.DEPTH_ZONES`). Canadian Hydrographic Service charts are licensed and must not be copied |
| Official ferry schedule, vessel names and capacities | City of Toronto, Toronto Island Park ferry information pages | Facts only; no text or images copied | Phase 4 timetable (to be compressed for gameplay anyway) |
| Island land use, paths, bridges, cottage areas | City of Toronto Open Data: parks, trails, address points | Open Government Licence – Toronto | Phase 3 island layout |
| Airport layout (terminal, apron) | PortsToronto public airport information, OSM | Facts only / ODbL | Phase 10 only. Phase 3 reserves the footprint |
| Waterfront architecture (Queens Quay Terminal, Harbourfront Centre, Harbour Square) | Photographs taken for the project, Waterfront Toronto public plans for reference | Reference only; nothing copied | Phase 8 |

If a needed source can't be fetched, ask for reference files. Don't invent
geography.
