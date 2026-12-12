-- Private company board (Big 4, Michigan Southern) - JRL 1846 - v0.15
-- The build script replaces {{NAME}} with the private's name.

function onLoad()
  for _, name in ipairs({'nameLabel', 'moneyLabel'}) do
    self.createButton(buttonParameters[name])
  end
end

-- Called by The Bank when the treasury changes
function updateTreasury(value)
  buttonParameters.moneyLabel.label = '$' .. value[1]
  self.editButton(buttonParameters.moneyLabel)
end

function noFunction()
end

buttonParameters = {
  nameLabel = {index=0, label='{{NAME}}', click_function='noFunction', function_owner=self, position={-0.45, 0.1, -0.8}, width=0, height=0, font_size=100, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}},
  moneyLabel = {index=1, label='$', click_function='noFunction', function_owner=self, position={1.15, 0.1, -0.8}, width=0, height=0, font_size=100, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}},
}
