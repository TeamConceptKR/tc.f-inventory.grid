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
  local def = (_G.inv_item_defs and _G.inv_item_defs[cell.item])
  if def and def.weight then total = total + (def.weight * (cell.qty or 1)) end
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

-- Resolve unique_id for a source with graceful fallback to devkits user
local function resolve_uid_for_src(src)
  local player = get_player(src)
  if player and player.meta and player.meta.unique_id then
    return player.meta.unique_id, player
  end
  local ok, user = pcall(function()
    return exports['tc.d-core.developmentkits']:get_user(src)
  end)
  if ok and user and user.unique_id then
    return user.unique_id, nil
  end
  return nil, nil
end

RegisterNetEvent('inv:sv:get', function()
  local src=source
  log('debug','inv:sv:get received from '..tostring(src))
  local player=get_player(src)
  local uid=nil
  if player and player.meta and player.meta.unique_id then
    uid = player.meta.unique_id
  else
    -- Fallback: pull from bdtk (user layer) so first open isn't blocked
    local user = exports['tc.d-core.developmentkits']:get_user(src)
    if user and user.unique_id then
      uid = user.unique_id
      log('warn','player object missing, using user unique_id fallback '..tostring(uid))
    else
      log('warn','player object & user unique_id both missing for '..tostring(src))
      return
    end
  end
  log('debug','loading inventory uid='..tostring(uid))
  local grid, weight, version = load_inventory(uid)
  log('debug','inventory loaded version='..version..' weight='..weight)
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

-- 개발/테스트용: 현재 아이템 정의 목록을 순회하여 한 번에 지급하는 명령어
-- BDTK 커맨드 브리지를 우선 사용, 없으면 RegisterCommand 폴백
local function grant_item_pack(src)
  local uid, _player = resolve_uid_for_src(src)
  if not uid then
    TriggerClientEvent('bduk:notify', src, { type='error', message='대상 식별 실패: 플레이어/유저 ID 없음' })
    log('warn','inv_pack aborted: no uid for src '..tostring(src))
    return
  end
  local grid, weight, version = load_inventory(uid)
  local added = 0
  for item, def in pairs(inv_item_defs or {}) do
    local ok = place_item(grid, item, math.min(def.stack or 1, 3))
    if ok then added = added + 1 end
  end
  weight = calc_weight(grid)
  if inv_cfg.enforce_weight and weight > inv_cfg.player_inventory.max_weight then
    -- 저장은 하지 않고 안내
    TriggerClientEvent('bduk:notify', src, { type='error', message='무게 초과로 일부 아이템 지급 불가' })
  end
  version = save_inventory(uid,grid,weight,version)
  TriggerClientEvent('inv:cl:update', src, { grid=grid, weight=weight, version=version })
  TriggerClientEvent('bduk:notify', src, { type='info', message=('아이템 팩 지급: %d종'):format(added) })
end

-- Try register via devkits (if available)
CreateThread(function()
  local ok, err = pcall(function()
    local d = exports['tc.d-core.developmentkits']
    if d and d.register_command then
      d:register_command('inv_pack', function(src,_args)
        grant_item_pack(src)
      end, { help='현재 아이템 정의 묶음 지급(개발용)' })
      log('debug','devkits command inv_pack registered')
      return
    end
  end)
  if not ok then log('warn','devkits command register failed: '..tostring(err)) end
  -- Fallback
  RegisterCommand('inv_pack', function(src)
    if src and src ~= 0 then grant_item_pack(src) end
  end)
end)

-- use one item at cell (x,y)
RegisterNetEvent('inv:sv:use', function(item, x, y)
  local src=source; local player=get_player(src); if not player then return end
  local uid=player.meta.unique_id
  local grid, weight, version = load_inventory(uid)
  x = tonumber(x); y = tonumber(y)
  local cell = (y and grid[y]) and grid[y][x]
  if not cell or cell.item ~= item then TriggerClientEvent('bduk:notify', src, { type='error', message='해당 칸에 아이템이 없음' }); return end
  -- demo: 사용은 1개 소모
  local ok, err = remove_item(grid, item, 1)
  if not ok then TriggerClientEvent('bduk:notify', src, { type='error', message='사용 실패: '..tostring(err) }); return end
  weight = calc_weight(grid)
  version = save_inventory(uid,grid,weight,version)
  TriggerClientEvent('bduk:notify', src, { type='success', message='아이템 사용됨: '..item })
  TriggerClientEvent('inv:cl:update', src, { grid=grid, weight=weight, version=version })
end)

-- drop one item at cell (x,y)
RegisterNetEvent('inv:sv:drop', function(item, x, y)
  local src=source; local player=get_player(src); if not player then return end
  local uid=player.meta.unique_id
  local grid, weight, version = load_inventory(uid)
  x = tonumber(x); y = tonumber(y)
  local cell = (y and grid[y]) and grid[y][x]
  if not cell or cell.item ~= item then TriggerClientEvent('bduk:notify', src, { type='error', message='해당 칸에 아이템이 없음' }); return end
  local ok, err = remove_item(grid, item, 1)
  if not ok then TriggerClientEvent('bduk:notify', src, { type='error', message='버리기 실패: '..tostring(err) }); return end
  weight = calc_weight(grid)
  version = save_inventory(uid,grid,weight,version)
  TriggerClientEvent('bduk:notify', src, { type='warn', message='아이템 버림: '..item })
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
