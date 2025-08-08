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

## Next Steps
- Drag & drop rearrange (client -> server validation)
- Stacking logic & weight enforcement
- Use BDUK specialised grid component once available
