# tc.f-inventory.grid
Foundational grid inventory.

## Data Model
- inventory_player(unique_id, slot, grid JSON, weight)

## Events
- inv:sv:get (client->server) open inventory
- inv:sv:add_item(item,qty)
- inv:sv:remove_item(item,qty)
- inv:cl:open(payload)
- inv:cl:update(payload)

## Exports
- give_item(source,item,qty)

## UI Icons
- Item definitions may specify `icon` as:
	- Embedded asset under `ui/icons` (e.g., `water.svg`) resolved to `nui://tc.f-inventory.grid/ui/icons/water.svg`.
	- Full URL (`https://...`) or data URI (`data:image/...`).
- Configure defaults in `shared/config.lua` under `inv_cfg.icons`.

## Commands
- inv: open inventory (client; also bound to K)
- inv_pack: grant a pack of all defined items for testing (server command via BDTK if present, otherwise native RegisterCommand)

## Next Steps
- Drag & drop rearrange (client -> server validation)
- Stacking logic & weight enforcement
- Use BDUK specialised grid component once available
