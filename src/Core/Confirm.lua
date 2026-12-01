-- Dangerous action confirmation (WindUI Window:Dialog pattern)
-- Usage: Confirm.Show(ctx.Window, { Title=..., Content=..., ConfirmText=..., OnConfirm=function() ... end })
local Confirm = {}

function Confirm.Show(Window, opts)
	opts = opts or {}
	local onConfirm = opts.OnConfirm
	if type(onConfirm) ~= "function" then
		return false
	end

	local ok, dialog = pcall(function()
		return Window:Dialog({
			Icon = opts.Icon or "triangle-alert",
			Title = opts.Title or "Confirm",
			Content = opts.Content or "Proceed?",
			Buttons = {
				{
					Title = opts.ConfirmText or "Confirm",
					Callback = function()
						pcall(onConfirm)
					end,
				},
				{
					Title = opts.CancelText or "Cancel",
					Callback = function() end,
				},
			},
		})
	end)
	if ok and dialog then
		pcall(function()
			dialog:Show()
		end)
		return true
	end

	-- Fallback for older WindUI without Dialog - execute directly
	pcall(onConfirm)
	return false
end

return Confirm