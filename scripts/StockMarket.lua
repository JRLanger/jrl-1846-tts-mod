-- Stock Market - JRL 1846 - v0.16

function onLoad()
  self.createButton(buttonParameters.sharesLabel)
end

-- '1 PR share', '2 PR shares'
local function shareText(count, name)
  if count == 1 then return '1 ' .. name .. ' share' end
  return count .. ' ' .. name .. ' shares'
end

-- Called by The Bank when the shares in the market change.
-- list is {{name = 'PR', count = 3}, ...}, only companies with shares.
function setShares(list)
  local label = ''
  for _, item in ipairs(list) do
    label = label .. shareText(item.count, item.name) .. '\n'
  end
  if #list > 0 then
    buttonParameters.sharesLabel.position = {0.5, 0.1, 0.99 - 0.02 * #list}
  end
  buttonParameters.sharesLabel.label = label
  self.editButton(buttonParameters.sharesLabel)
end

function noFunction()
end

buttonParameters = {
  sharesLabel = {index=0, label='', click_function='noFunction', function_owner=self, position={0.5, 0.1, 0.97}, width=0, height=0, alignment=2, font_size=200, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}, scale={0.1,0.1,0.1}},
}
