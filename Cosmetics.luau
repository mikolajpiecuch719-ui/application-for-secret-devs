-- NITRO STRIKE - applies paint / rims / boost colours to a car visual (used by server and menu garage).
-- Location: ReplicatedStorage > NitroStrike > Cosmetics

local Config = require(script.Parent.Config)

local Cosmetics = {}

function Cosmetics.Resolve(team: string, loadout)
	local teamColor = Config.Teams[team].Color
	local paint = (Config.Paints[loadout.Paint] or Config.Paints[1]).Color
	local rimDef = Config.Rims[loadout.Rim] or Config.Rims[1]
	local boostDef = Config.Boosts[loadout.Boost] or Config.Boosts[1]
	return paint, rimDef.Color or teamColor, boostDef.Color or teamColor, teamColor
end

function Cosmetics.Apply(visual: Instance, team: string, loadout)
	local paint, rim, boost, teamColor = Cosmetics.Resolve(team, loadout)
	for _, p in visual:GetDescendants() do
		if p:IsA("BasePart") then
			local role = p:GetAttribute("Role")
			if role == "Paint" then
				p.Color = paint
			elseif role == "Accent" then
				p.Color = teamColor
			elseif role == "Rim" then
				p.Color = rim
			elseif role == "Flame" then
				p.Color = boost
			end
		elseif p:IsA("PointLight") and p.Name == "Underglow" then
			p.Color = teamColor
		end
	end
	if visual:IsA("Model") then
		visual:SetAttribute("BoostColor", boost)
	end
end

return Cosmetics
