local open=false
local current
local function d(msg) if inv_cfg.debug then print('[INV:CL] '..msg) end end

RegisterNetEvent('inv:cl:open', function(payload)
  current = payload
  d('inv:cl:open payload received (version='..tostring(payload.version)..')')
  local w = inv_cfg.player_inventory.width
  local h = inv_cfg.player_inventory.height
  local cell_size = inv_cfg.ui and inv_cfg.ui.cell_size or 56
    local gap = 5
    local grid_w = (w * cell_size) + (gap * (w - 1))
  local weight = payload.weight or 0
  local max_weight = inv_cfg.player_inventory.max_weight
  local pct = math.min(100, math.floor((weight / max_weight) * 100))

    -- Register BDUK callback handlers (once per open; harmless to re-register with same key)
    if rawget(_G, 'bduk') and type(bduk.register_function) == 'function' then
      bduk.register_function('inv_close', function()
        d('NUI requested close')
        TriggerEvent('inv:cl:close')
        return true
      end)
      bduk.register_function('inv_move', function(data)
        if not current then return false end
        local fx,fy,tx,ty = tonumber(data.fromX), tonumber(data.fromY), tonumber(data.toX), tonumber(data.toY)
        if not (fx and fy and tx and ty) then return false end
        TriggerServerEvent('inv:sv:move', fx,fy,tx,ty, current.version)
        return true
      end)
      bduk.register_function('inv_use', function(data)
        if not data or not data.item then return false end
        TriggerServerEvent('inv:sv:use', data.item, tonumber(data.x), tonumber(data.y))
        return true
      end)
      bduk.register_function('inv_drop', function(data)
        if not data or not data.item then return false end
        TriggerServerEvent('inv:sv:drop', data.item, tonumber(data.x), tonumber(data.y))
        return true
      end)
    end

  local grid_html = {}
  -- wrapper: 화면 우측 중단 정렬 (향후 다른 패널과 병치 가능)
    table.insert(grid_html, ([[<div id="inv_wrapper" style="position:fixed;right:3.2%%;top:50%%;transform:translateY(-50%%);background:rgba(18,19,22,0.88);padding:14px 16px 16px;border:1px solid rgba(255,255,255,0.08);min-width:%dpx;width:auto;box-shadow:0 4px 18px -4px rgba(0,0,0,.55);font-family:Inter,Segoe UI,Arial,sans-serif;">]]):format(grid_w + 32))
  -- header
  table.insert(grid_html, '<div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">'
    ..'<div style="display:flex;flex-direction:column;gap:2px;">'
      ..'<span style="color:#FFFFFF;font-weight:600;font-size:14px;letter-spacing:.4px;">나의 소지품</span>'
      ..('<span data-comp-id="weight_text" style="color:#9aa1aa;font-size:11px;font-weight:500;">무게 %d / %d g</span>'):format(weight,max_weight)
    ..'</div>'
  ..('<div style="display:flex;align-items:center;gap:6px;">'
    ..('<div data-comp-id="weight_bar" style=\'height:6px;width:96px;background:#262a30;border-radius:4px;position:relative;overflow:hidden;\'><div class=\'progress-bar-inner\' style=\'position:absolute;left:0;top:0;height:100%%;width:%d%%;background:linear-gradient(90deg,#5fa8ff,#4dd4b0);box-shadow:0 0 0 1px rgba(255,255,255,0.05);transition:width .25s ease;\'></div></div>'):format(pct)
    ..'</div>')
    ..'</div>')
  -- grid container
  table.insert(grid_html, ([[<div id="inv_grid" style="display:grid;grid-template-columns:repeat(%d,%dpx);grid-auto-rows:%dpx;gap:%dpx;">]]):format(w, cell_size, cell_size, gap))
  for y,row in ipairs(payload.grid) do
    for x,cell in ipairs(row) do
      local id = ('cell_%d_%d'):format(x,y)
      if cell then
          local def = inv_item_defs and inv_item_defs[cell.item] or { label = cell.item }
          local icon_url
          if def and def.icon and inv_cfg and inv_cfg.resolve_icon then
            icon_url = inv_cfg.resolve_icon(def.icon)
          else
            icon_url = inv_cfg.icons and inv_cfg.icons.placeholder
          end
          local icon_size = (inv_cfg.icons and inv_cfg.icons.size) or math.floor(cell_size*0.72)
          local placeholder_url = (inv_cfg.icons and inv_cfg.icons.placeholder) or ''
          local tooltip_json = json.encode({
            on_hover = {
              title = def.label or cell.item,
              description = { ('수량: %dx'):format(cell.qty) },
              values = {
                { key='무게', value=tostring((def.weight or def.w or 0) * (cell.qty or 1))..' g' }
              },
              actions = {
                { id='inv_use', key='E', label='사용하기', action='inv_use', should_close=false },
                { id='inv_drop', key='X', label='버리기', action='inv_drop', should_close=false },
              },
              rarity = 'common'
            }
          })
          local label_html = ('<div style="margin-top:2px;color:#cfd6de;font-size:10px;opacity:.9;display:none;">%s</div>'):format(def.label or cell.item)
          local icon_html = icon_url and (('<img alt="%s" src="%s" onerror="this.onerror=null; this.src=\'%s\'" style="width:%dpx;height:%dpx;object-fit:contain;image-rendering:auto;filter:drop-shadow(0 1px 1px rgba(0,0,0,.35));"/>'):format(def.label or cell.item, icon_url, placeholder_url, icon_size, icon_size)) or ''
          table.insert(grid_html, ([[<div data-comp-id="%s" class="inv_cell" data-x="%d" data-y="%d" data-item="%s" onclick="window.__invContext && window.__invContext(event,this)" onmousedown="window.__invDrag={x:%d,y:%d}" onmouseup="(function(){if(window.__invDrag){const s=window.__invDrag;$.post('https://tc.d-core.interfacebuilder/nui:handler', JSON.stringify({action:'inv_move',fromX:s.x,fromY:s.y,toX:%d,toY:%d}));window.__invDrag=null}})()" style="position:relative;background:linear-gradient(145deg,#2b3137,#1f2327);border:1px solid #3a424b;border-radius:7px;display:flex;flex-direction:column;justify-content:center;align-items:center;color:#ebeff2;font-size:11px;font-weight:500;box-shadow:0 1px 1px rgba(0,0,0,.55),inset 0 0 0 1px rgba(255,255,255,0.04);transition:background .15s,border-color .15s;"> <div class="body_card" data-tooltip='%s' style="position:absolute;inset:0"></div> %s %s <div style="position:absolute;right:4px;bottom:4px;color:#7bff94;font-size:10px;font-weight:600;text-shadow:0 0 2px rgba(0,0,0,.6);">x%d</div><div style="position:absolute;inset:0;pointer-events:none;border-radius:inherit;opacity:0;transition:.15s;box-shadow:inset 0 0 0 1px #6fb3ff,inset 0 0 0 2px rgba(111,179,255,0.25);"></div></div>]]):format(id, x, y, cell.item, x, y, x, y, tooltip_json:gsub("'","&apos;"), icon_html, label_html, cell.qty))
      else
          table.insert(grid_html, ([[<div data-comp-id="%s" class="inv_cell empty" data-x="%d" data-y="%d" onmouseup="(function(){if(window.__invDrag){const s=window.__invDrag;$.post('https://tc.d-core.interfacebuilder/nui:handler', JSON.stringify({action:'inv_move',fromX:s.x,fromY:s.y,toX:%d,toY:%d}));window.__invDrag=null}})()" style="background:rgba(255,255,255,0.035);border:1px dashed #4a525b;border-radius:7px;position:relative;overflow:hidden;">]]):format(id, x, y, x, y))
          table.insert(grid_html, [[<div style="position:absolute;inset:0;background:repeating-linear-gradient(45deg,rgba(255,255,255,0.03)_0,rgba(255,255,255,0.03)_6px,transparent_6px,transparent_12px);opacity:.55;pointer-events:none;"></div></div>]])
      end
    end
  end
  table.insert(grid_html, '</div>' )
  -- subtle footer (future: 정렬/필터 버튼 영역)
  table.insert(grid_html, '<div style="margin-top:10px;display:flex;justify-content:flex-end;">'
    ..'<button data-comp-id="close_btn" onclick="$.post(\'https://tc.d-core.interfacebuilder/nui:handler\', JSON.stringify({action:\'inv_close\', should_close:true}))" style="background:#262b30;color:#c4cad0;border:1px solid #353b43;font-size:11px;padding:4px 10px;border-radius:5px;cursor:pointer;letter-spacing:.5px;transition:background .18s,border-color .18s;">닫기</button>'
    ..'</div>')
  table.insert(grid_html, '</div>')
  -- helper scripts for tooltip binding and context menu
  table.insert(grid_html, [[<script>
    (function(){
      // Bind tooltip on injected content
      try{ window.bduk_instance && window.bduk_instance.tooltip && window.bduk_instance.tooltip.bind_tooltips(); }catch(e){}
      // Simple context menu
      window.__invContext = function(e, el){
        e.preventDefault(); e.stopPropagation();
        const px = e.pageX, py = e.pageY;
        let m = document.getElementById('inv_ctx');
        if(!m){ m = document.createElement('div'); m.id='inv_ctx'; m.style='position:fixed;z-index:9999;min-width:120px;background:#1e2328;border:1px solid #343b44;color:#d7dbe0;border-radius:6px;box-shadow:0 10px 24px rgba(0,0,0,.45);overflow:hidden;'; document.body.appendChild(m); document.addEventListener('click', ()=>{ if(m) m.style.display='none'; }, {once:true}); }
        const item = el.getAttribute('data-item');
        const x = el.getAttribute('data-x');
        const y = el.getAttribute('data-y');
        m.innerHTML = ''
          + '<button style="all:unset;display:block;padding:8px 12px;cursor:pointer;font-size:12px;" onmouseenter="this.style.background=\'#2a3138\'" onmouseleave="this.style.background=\'transparent\'" onclick="$.post(\'https://tc.d-core.interfacebuilder/nui:handler\', JSON.stringify({action:\'inv_use\', item: \''+item+'\', x:'+x+', y:'+y+'}))">사용하기</button>'
          + '<button style="all:unset;display:block;padding:8px 12px;cursor:pointer;font-size:12px;color:#ffc164;" onmouseenter="this.style.background=\'#2a3138\'" onmouseleave="this.style.background=\'transparent\'" onclick="$.post(\'https://tc.d-core.interfacebuilder/nui:handler\', JSON.stringify({action:\'inv_drop\', item: \''+item+'\', x:'+x+', y:'+y+'}))">버리기</button>';
        const vw = window.innerWidth, vh = window.innerHeight; m.style.display = 'block';
        const mw = 150, mh = 72; // approx
        m.style.left = (px+mw>vw? px-mw : px) + 'px';
        m.style.top  = (py+mh>vh? py-mh : py) + 'px';
      }
    })();
  </script>]])

  -- BDUK는 pages 레이아웃(Left/Center/Right) 또는 raw HTML 주입을 모두 지원한다.
  -- 현재 인벤토리는 단일 패널이므로 raw HTML로 직접 주입한다.
  local ui = {
    id = 'inventory_frame',
    content = {
      html = table.concat(grid_html, '')
    }
  }
  exports['tc.d-core.interfacebuilder']:build(ui)
  -- 인벤토리는 상호작용 필요하므로 포커스 유지 (ESC로 닫기 가능)
  SetNuiFocus(true,true)
  d('inventory ui built & focus set')
  open = true
end)

-- close helper: UI 제거 + 포커스 해제
RegisterNetEvent('inv:cl:close', function()
  if not open then return end
  open = false
  -- BDUK에 닫기 지시 (NUI 인스턴스 파괴)
  TriggerEvent('bduk:close')
  SetNuiFocus(false,false)
end)

RegisterNetEvent('inv:cl:update', function(payload)
  current = payload
  d('inv:cl:update received (version='..tostring(payload.version)..')')
  -- 무게 업데이트만 적용 (최적화); 그 외는 재생성 (추후 diff)
  if open then
  local weight = payload.weight or 0
  local max_weight = inv_cfg.player_inventory.max_weight
  local pct = math.min(100, math.floor((weight / max_weight) * 100))
  SendNUIMessage({ func='update_component', payload={ id='weight_text', value=('무게 %d / %d g'):format(weight,max_weight) } })
  -- update_component 핸들러는 data-comp-id="weight_bar" 컨테이너 내 .progress-bar-inner 폭을 숫자 값으로 갱신한다
  SendNUIMessage({ func='update_component', payload={ id='weight_bar', value=pct } })
  end
  -- 전체 재구성 (임시)
  TriggerEvent('inv:cl:open', payload)
end)

-- simple toggle command via devkits command system later; for now RegisterCommand
RegisterCommand('inv', function()
  if not open then
    d('sending inv:sv:get')
    TriggerServerEvent('inv:sv:get')
  else
    d('inventory already open')
  end
end)

-- K key toggle (code 311 is K in FiveM)
CreateThread(function()
  while true do
    Wait(0)
    if IsControlJustReleased(0, 311) then -- K
      if not open then
        d('K pressed -> request inventory')
        TriggerServerEvent('inv:sv:get')
      else
        d('K pressed -> close inventory')
        TriggerEvent('inv:cl:close')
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
