local open=false
local current
local function d(msg) if inv_cfg.debug then print('[INV:CL] '..msg) end end

RegisterNetEvent('inv:cl:open', function(payload)
  current = payload
  local children = {}
  for y,row in ipairs(payload.grid) do
    for x,cell in ipairs(row) do
      local id = ('cell_%d_%d'):format(x,y)
      if cell then
        table.insert(children, { id=id, type='card', label=cell.item..' x'..cell.qty, width=60, height=60 })
      else
        table.insert(children, { id=id, type='card', label=' ', width=60, height=60, variant='empty' })
      end
    end
  end
  table.insert(children, { id='weight', type='text', value=('무게: %d / %d g'):format(payload.weight, inv_cfg.player_inventory.max_weight) })
  local ui = { id='inventory_frame', type='frame', title='인벤토리', width= (inv_cfg.player_inventory.width*70), height= (inv_cfg.player_inventory.height*70)+60, children=children }
  exports['tc.d-core.interfacebuilder']:build(ui)
  open=true
end)

RegisterNetEvent('inv:cl:update', function(payload)
  current = payload
  -- For now rebuild (future: diff update)
  TriggerEvent('inv:cl:open', payload)
end)

-- simple toggle command via devkits command system later; for now RegisterCommand
RegisterCommand('inv', function()
  if not open then TriggerServerEvent('inv:sv:get') end
end)

-- K key toggle (code 311 is K in FiveM)
CreateThread(function()
  while true do
    Wait(0)
    if IsControlJustReleased(0, 311) then -- K
      if not open then
        TriggerServerEvent('inv:sv:get')
      else
        -- simple close by rebuilding empty? For now just rely on ESC / UI close improvements later
      end
    end
  end
end)

-- rudimentary drag simulation via command (fromX fromY toX toY)
RegisterCommand('inv_move', function(_,args)
  if not current then return end
  local fx,fy,tx,ty = tonumber(args[1]),tonumber(args[2]),tonumber(args[3]),tonumber(args[4])
  if not (fx and fy and tx and ty) then return end
  TriggerServerEvent('inv:sv:move', fx,fy,tx,ty, current.version)
end)
