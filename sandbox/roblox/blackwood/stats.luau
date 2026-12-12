-- Render statistics from player height at fixed viewpoints, for both detail profiles.
-- Run with run.sh stats. Leaves the "Detail" attribute, the camera and Studio's graphics quality as it found them.
local Stats = game:GetService("Stats")
local cam = workspace.CurrentCamera
local VIEWS = {
	{ "gate", 18, 72, 6, 0 }, { "compound", 14, 30, 2, -10 }, { "blob", 52, -30, 64, -21 },
	{ "forest", -90, 70, -130, 40 }, { "camp", -20, 150, -36, 166 }, { "pond", 102, -70, 64, -21 },
}
local keepDetail, keepCf = root():GetAttribute("Detail"), cam.CFrame
local lines = {}
local rendering = settings().Rendering
local keepQuality = rendering.EditQualityLevel
for _, run in { { "high", keepQuality }, { "low", keepQuality }, { "low", Enum.QualityLevel.Level03 } } do
	local profile = run[1]
	root():SetAttribute("Detail", profile)
	local okQuality = pcall(function()
		rendering.EditQualityLevel = run[2]
	end)
	table.insert(lines, `-- detail {profile}, Studio graphics quality {if okQuality then tostring(run[2]) else "unchanged"}`)
	task.wait(2)
	for _, v in VIEWS do
		local eye = Vector3.new(v[2], height(v[2], v[3]) + 5, v[3])
		cam.CFrame = CFrame.lookAt(eye, Vector3.new(v[4], height(v[4], v[5]) + 4, v[5]))
		local shown = _G.ctuForest.update(eye)
		task.wait(1.6)
		table.insert(lines, string.format("%-5s %-9s triangles=%7d drawcalls=%4d forest=%7d cells=%3d near=%2d blobLOD=%d cpu_ms=%.1f",
			profile, v[1], Stats.SceneTriangleCount, Stats.SceneDrawcallCount, shown.triangles, shown.cells, shown.near, _G.ctuBlob.state.level, Stats.RenderCPUFrameTime * 1000))
	end
end
rendering.EditQualityLevel = keepQuality
root():SetAttribute("Detail", keepDetail)
cam.CFrame = keepCf
local lights, shadowed, see = 0, 0, 0
for _, d in root():GetDescendants() do
	if d:IsA("Light") then
		lights += 1
		shadowed += if d.Shadows then 1 else 0
	elseif d:IsA("BasePart") and d.Transparency > 0 and d.Transparency < 1 then
		see += 1
	end
end
table.insert(lines, `lights={lights} shadow-casting={shadowed} see-through parts={see} quality={settings().Rendering.EditQualityLevel}`)
return table.concat(lines, "\n")
