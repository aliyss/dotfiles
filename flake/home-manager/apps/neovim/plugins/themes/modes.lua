require("modes").setup({
	colors = {
		bg = "", -- Optional bg param, defaults to Normal hl group
		copy = "#FACC15",
		delete = "#EF4444",
		insert = "#14B8A6",
		visual = "#D97706",
	},

	-- Set opacity for cursorline and number background
	line_opacity = {
		copy = 0.15,
		delete = 0.15,
		insert = 0.15,
		visual = 0.25,
	},

	-- Enable cursor highlights
	set_cursor = true,

	-- Enable cursorline initially, and disable cursorline for inactive windows
	-- or ignored filetypes
	set_cursorline = true,

	-- Enable line number highlights to match cursorline
	set_number = true,

	-- Disable modes highlights in specified filetypes
	-- Please PR commonly ignored filetypes
	ignore_filetypes = { "NvimTree", "TelescopePrompt" },
})
