-- Company charter (B&O, C&O, ER, GT, IC, NY, PR) - JRL 1846 - v0.17
-- The same script runs on all seven company boards.

function onLoad()
  self.createButton(buttonParameters.moneyLabel)
  self.createButton(buttonParameters.sharesLabel)
end

function updateTreasury(value)
  buttonParameters.moneyLabel.label = '$' .. value[1]
  self.editButton(buttonParameters.moneyLabel)
end

-- Called by The Bank when the shares the company owns change.
-- list is {{name = 'PR', count = 2}} or {} when the company owns none.
function setShares(list)
  if #list > 0 then
    local count = list[1].count
    buttonParameters.sharesLabel.label = count .. (count == 1 and ' share /' or ' shares /')
    buttonParameters.moneyLabel.position = {1, 0.1, -0.4}
  else
    buttonParameters.sharesLabel.label = ''
    buttonParameters.moneyLabel.position = {0.77, 0.1, -0.4}
  end
  self.editButton(buttonParameters.sharesLabel)
  self.editButton(buttonParameters.moneyLabel)
end

function noFunction()
end

buttonParameters = {
  moneyLabel = {index=0, label = '$', click_function = 'noFunction', function_owner = self, position = {1, 0.1, -0.4}, width = 0, height = 0, font_size = 150, color = {1, 1, 1}, font_color={32/255, 32/255, 32/255}, scale={0.5,0.5,0.5}},
  sharesLabel = {index=1, label='', click_function='noFunction', function_owner=self, position={0.65, 0.1, -0.4}, width=0, height=0, alignment=2, font_size=100, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}, scale={0.5,0.5,0.5}}
}
