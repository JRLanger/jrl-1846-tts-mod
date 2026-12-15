-- Independent railroad board (Big 4, Michigan Southern) - JRL 1846 - v0.22
-- The build script replaces {{NAME}} with the railroad's name.

INK = {0.15, 0.12, 0.09}   -- as on The Bank
WHITE = {1, 1, 1}

function onLoad()
  for _, name in ipairs({'header', 'nameLabel', 'moneyLabel', 'statusLabel'}) do
    self.createButton(buttonParameters[name])
  end
end

-- Called by The Bank when the treasury changes
function updateTreasury(value)
  buttonParameters.moneyLabel.label = '[b]$' .. value[1] .. '[/b]'
  self.editButton(buttonParameters.moneyLabel)
end

-- Called by The Bank: '' while running, 'BOUGHT BY PR' or 'CLOSED' after
function setStatus(value)
  buttonParameters.statusLabel.label = value[1] == '' and '' or '[b]' .. value[1] .. '[/b]'
  self.editButton(buttonParameters.statusLabel)
end

function noFunction()
end

buttonParameters = {
  header = {index=0, label='', click_function='noFunction', function_owner=self, position={0, 0.1, -0.815}, width=1390, height=116, font_size=50, color=INK, hover_color=INK, press_color=INK},
  -- Starts at the left edge of the header, like the seats' title
  nameLabel = {index=1, label='[b]{{NAME}}[/b]', click_function='noFunction', function_owner=self, position={-1.38 + #'{{NAME}}' * 0.05, 0.11, -0.815}, width=0, height=0, font_size=90, color={1, 1, 1}, font_color=WHITE},
  moneyLabel = {index=2, label='$', click_function='noFunction', function_owner=self, position={1.15, 0.11, -0.815}, width=0, height=0, font_size=90, color={1, 1, 1}, font_color=WHITE},
  statusLabel = {index=3, label='', click_function='noFunction', function_owner=self, position={0, 0.1, 0}, width=0, height=0, font_size=150, color={1, 1, 1}, font_color={170/255, 0, 0}},
}
