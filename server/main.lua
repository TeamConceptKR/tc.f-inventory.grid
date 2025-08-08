local function log(level,msg) if inv_cfg.debug then print(('[INV:%s] %s'):format(level,msg)) end end

-- DB ensure
CreateThread(function()
  MySQL.query([[CREATE TABLE IF NOT EXISTS inventory_player (
    id INT AUTO_INCREMENT PRIMARY KEY,
    unique_id VARCHAR(16) NOT NULL,
    slot TINYINT NOT NULL DEFAULT 1,
    grid JSON NOT NULL,
    weight INT NOT NULL DEFAULT 0,
    version INT NOT NULL DEFAULT 1,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY unique_inv (unique_id, slot)
  )]])
end)

local function default_grid()
  local grid = {}
  for y=1, inv_cfg.player_inventory.height do
    grid[y] = {}
    for x=1, inv_cfg.player_inventory.width do
      grid[y][x] = false -- empty cell marker
    end
  end
  return grid
end

local function load_inventory(unique_id)
  local r = MySQL.query.await('SELECT grid, weight, version FROM inventory_player WHERE unique_id=? AND slot=1',{unique_id})
  if r and r[1] then
    local ok, decoded = pcall(json.decode, r[1].grid)
    if ok and decoded then return decoded, r[1].weight, r[1].version end
  end
  return default_grid(), 0, 1
end

local function save_inventory(unique_id, grid, weight, prev_version)
  local new_version = (prev_version or 0) + 1
  MySQL.prepare('INSERT INTO inventory_player (unique_id,slot,grid,weight,version) VALUES (?,?,?,?,?) ON DUPLICATE KEY UPDATE grid=VALUES(grid), weight=VALUES(weight), version=VALUES(version)', {unique_id,1,json.encode(grid),weight,new_version})
  return new_version
end

-- weight calc
local function calc_weight(grid)
  local total=0
  for y,row in pairs(grid) do
    for x, cell in pairs(row) do
      if cell and cell.item then
        local def = inv_cfg.item_defs[cell.item]
        if def then total = total + (def.weight * (cell.qty or 1)) end
      end
    end
  end
  return total
end

local function get_item_def(item)
  if not _G.inv_item_defs then return nil end
  return _G.inv_item_defs[item]
end

local function place_item(grid, item, qty)
  local def = get_item_def(item); if not def then return false,'invalid_item' end
  qty = qty or 1
  -- simple first-fit scan; no rotation yet
  for y=1, inv_cfg.player_inventory.height do
    for x=1, inv_cfg.player_inventory.width do
      if not grid[y][x] then
        grid[y][x] = { item=item, qty=qty }
        return true
      end
    end
  end
  return false,'no_space'
end

local function remove_item(grid, item, qty)
  qty = qty or 1
  for y,row in ipairs(grid) do
    for x,cell in ipairs(row) do
      if cell and cell.item==item then
        if cell.qty > qty then cell.qty = cell.qty - qty return true
        elseif cell.qty == qty then row[x]=false return true
        else return false,'not_enough' end
      end
    end
  end
  return false,'not_found'
end

-- RPC style events
local function get_player(src)
  local sys = rawget(_G,'bdsc')
  if not sys or type(sys.get_player) ~= 'function' then return nil end
  return sys.get_player(src)
end

RegisterNetEvent('inv:sv:get', function()
  local src=source; local player=get_player(src); if not player then return end
  local uid=player.meta.unique_id
  local grid, weight, version = load_inventory(uid)
  TriggerClientEvent('inv:cl:open', src, { grid=grid, weight=weight, version=version })
end)

RegisterNetEvent('inv:sv:add_item', function(item, qty)
  local src=source; local player=get_player(src); if not player then return end
  local uid=player.meta.unique_id
  local grid, weight, version = load_inventory(uid)
  local ok, err = place_item(grid,item,qty)
  if not ok then TriggerClientEvent('bduk:notify', src, { type='error', message='아이템 추가 실패: '..err }) return end
  weight = calc_weight(grid)
  if inv_cfg.enforce_weight and weight > inv_cfg.player_inventory.max_weight then
    TriggerClientEvent('bduk:notify', src, { type='error', message='무게 초과' })
    return
  end
  version = save_inventory(uid,grid,weight,version)
  TriggerClientEvent('inv:cl:update', src, { grid=grid, weight=weight, version=version })
end)

RegisterNetEvent('inv:sv:remove_item', function(item, qty)
  local src=source; local player=get_player(src); if not player then return end
  local uid=player.meta.unique_id
  local grid, weight, version = load_inventory(uid)
  local ok, err = remove_item(grid,item,qty)
  if not ok then TriggerClientEvent('bduk:notify', src, { type='error', message='삭제 실패: '..err }) return end
  weight = calc_weight(grid)
  version = save_inventory(uid,grid,weight,version)
  TriggerClientEvent('inv:cl:update', src, { grid=grid, weight=weight, version=version })
end)

AddEventHandler('bdsc:sv:player_loaded', function(player)
  if not player or not player.meta then return end
  local grid, weight = load_inventory(player.meta.unique_id)
  -- future: send summary
end)

exports('give_item', function(src,item,qty)
  local player = get_player(src); if not player then return false,'no_player' end
  local uid=player.meta.unique_id
  local grid, weight, version = load_inventory(uid)
  local ok, err = place_item(grid,item,qty)
  if not ok then return false,err end
  weight = calc_weight(grid)
  if inv_cfg.enforce_weight and weight > inv_cfg.player_inventory.max_weight then return false,'over_weight' end
  version = save_inventory(uid,grid,weight,version)
  TriggerClientEvent('inv:cl:update', src, { grid=grid, weight=weight, version=version })
  return true
end)

-- drag & move (simple swap)
RegisterNetEvent('inv:sv:move', function(fromX,fromY,toX,toY, clientVersion)
  local src=source; local player=get_player(src); if not player then return end
  local uid=player.meta.unique_id
  local grid, weight, version = load_inventory(uid)
  if clientVersion ~= version then
    TriggerClientEvent('bduk:notify', src, { type='warn', message='인벤토리 갱신됨 재시도' })
    TriggerClientEvent('inv:cl:update', src, { grid=grid, weight=weight, version=version })
    return
  end
  local fromRow = grid[fromY] and grid[fromY][fromX]
  if not fromRow then return end
  grid[fromY][fromX], grid[toY][toX] = grid[toY][toX], grid[fromY][fromX]
  weight = calc_weight(grid)
  version = save_inventory(uid,grid,weight,version)
  TriggerClientEvent('inv:cl:update', src, { grid=grid, weight=weight, version=version })
end)
