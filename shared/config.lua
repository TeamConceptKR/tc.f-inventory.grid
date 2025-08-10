inv_cfg = {
  debug = true,
  -- 플레이어 인벤토리 기본 크기 (슬롯 수)
  player_inventory = { width = 5, height = 3, max_weight = 12000 }, -- grams
  -- UI 셀 픽셀 크기 (한 변) – 디자인 조정시 여기만 수정
  ui = { cell_size = 56 },
  enforce_weight = true,
  -- 아이콘 렌더링 설정
  icons = {
    -- default size inside cell (square)
    size = 42,
    -- 내장 에셋 기본 경로 (fxmanifest files 에 포함됨)
    base = 'nui://tc.f-inventory.grid/ui/icons/',
    -- 기본 플레이스홀더 (에셋/URL 둘다 없을 때)
    placeholder = 'data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="10" fill="%232a3137"/><path d="M20 44l24-24M44 44L20 20" stroke="%235b6570" stroke-width="4"/></svg>'
  }
}

-- 아이콘 경로 해석기: 아이템 정의의 icon 필드를 URL/내장경로 모두 지원
function inv_cfg.resolve_icon(icon)
  if not icon or icon == '' then return inv_cfg.icons.placeholder end
  if icon:match('^https?://') or icon:match('^data:') then
    return icon
  end
  -- 상대경로 또는 파일명만 제공된 경우 내장 에셋으로 간주
  return (inv_cfg.icons.base .. icon)
end
