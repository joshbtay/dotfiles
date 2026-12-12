vim.g.mapleader = " "
vim.g.maplocalleader = " "
vim.g.have_nerd_font = true
vim.filetype.add({
	extension = {
		fx = "hlsl",
		fxh = "hlsl",
	},
})

vim.opt.number = true
-- vim.opt.relativenumber = true

-- Enable mouse mode, can be useful for resizing splits for example!
vim.opt.mouse = "a"

-- Don't show the mode, since it's already in the status line
vim.opt.showmode = false

-- Sync clipboard between OS and Neovim.
--  Schedule the setting after `UiEnter` because it can increase startup-time.
--  Remove this option if you want your OS clipboard to remain independent.
--  See `:help 'clipboard'`
vim.schedule(function()
	vim.opt.clipboard = "unnamedplus"
end)

-- Enable break indent
vim.opt.breakindent = true
-- Save undo history
vim.opt.undofile = true

-- Case-insensitive searching UNLESS \C or one or more capital letters in the search term
vim.opt.ignorecase = true
vim.opt.smartcase = true

-- Keep signcolumn on by default
vim.opt.signcolumn = "yes"

-- Decrease update time
vim.opt.updatetime = 250

-- Decrease mapped sequence wait time
vim.opt.timeoutlen = 300

-- Configure how new splits should be opened
vim.opt.splitright = true
vim.opt.splitbelow = true

-- Sets how neovim will display certain whitespace characters in the editor.
--  See `:help 'list'`
--  and `:help 'listchars'`
vim.opt.list = true
vim.opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }

-- Preview substitutions live, as you type!
vim.opt.inccommand = "split"

-- Show which line your cursor is on
vim.opt.cursorline = true

-- Minimal number of screen lines to keep above and below the cursor.
vim.opt.scrolloff = 10

-- if performing an operation that would fail due to unsaved changes in the buffer (like `:q`),
-- instead raise a dialog asking if you wish to save the current file(s)
-- See `:help 'confirm'`
vim.opt.confirm = true

-- [[ Basic Keymaps ]]
--  See `:help vim.keymap.set()`

-- Clear highlights on search when pressing <Esc> in normal mode
--  See `:help hlsearch`
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<CR>")

-- Diagnostic keymaps
vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist, { desc = "Open diagnostic [Q]uickfix list" })

-- Yank the current file's name / path to the clipboard
vim.keymap.set("n", "<leader>yn", function()
	local name = vim.fn.expand("%:t")
	vim.fn.setreg("+", name)
	vim.notify("Yanked file name: " .. name)
end, { desc = "[Y]ank file [N]ame (no path)" })
vim.keymap.set("n", "<leader>yp", function()
	local path = vim.fn.expand("%:p")
	vim.fn.setreg("+", path)
	vim.notify("Yanked file path: " .. path)
end, { desc = "[Y]ank file [P]ath (full)" })

-- Open the pull request that last touched the current line
vim.keymap.set("n", "gp", function()
	local file = vim.fn.expand("%:p")
	if file == "" or vim.bo.buftype ~= "" then
		return vim.notify("No file in this buffer", vim.log.levels.WARN)
	end
	local dir = vim.fn.fnamemodify(file, ":h")
	local function git(args, stdin)
		local res = vim.system(vim.list_extend({ "git", "-C", dir }, args), { text = true, stdin = stdin }):wait()
		return res.code == 0 and vim.trim(res.stdout) or nil
	end

	local remote = git({ "remote", "get-url", "origin" })
	if not remote then
		return vim.notify("No 'origin' remote for this file", vim.log.levels.WARN)
	end
	local host, repo_path = remote:match("^%w+@([^:/]+)[:/](.+)$")
	if not host then
		host, repo_path = remote:match("^%a+://[^/@]*@?([^/]+)/(.+)$")
	end
	if not host then
		return vim.notify("Unrecognized remote: " .. remote, vim.log.levels.WARN)
	end
	repo_path = repo_path:gsub("%.git$", "")
	local is_github = host:find("github") ~= nil
	local base = "https://" .. host .. "/" .. repo_path

	local buffer = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n") .. (vim.bo.eol and "\n" or "")
	local blame =
		git({ "blame", "-L", vim.fn.line(".") .. ",+1", "--porcelain", "--contents", "-", "--", file }, buffer)
	if not blame then
		return vim.notify("Could not blame this line", vim.log.levels.WARN)
	end
	local sha, blame_line = blame:match("^(%x+) (%d+)")
	if not sha then
		return vim.notify("Could not parse git blame output", vim.log.levels.WARN)
	end
	if sha:match("^0+$") then
		return vim.notify("This line is not committed yet", vim.log.levels.WARN)
	end
	local blame_file = blame:match("\nfilename ([^\n]+)")
	local anchor = ""
	if blame_file then
		anchor = is_github and ("#diff-" .. vim.fn.sha256(blame_file) .. "R" .. blame_line)
			or ("#L" .. blame_file .. "T" .. blame_line)
	end

	local function pr_id(msg)
		return msg:match("[Pp]ull [Rr]equest #(%d+)") or msg:match("^#(%d+):") or msg:match("%(#(%d+)%)")
	end

	local pr = pr_id(git({ "log", "-1", "--format=%B", sha }) or "")
	if not pr then
		local upstream = git({ "rev-parse", "--abbrev-ref", "origin/HEAD" }) or "origin/master"
		local merges =
			vim.split(git({ "log", "--ancestry-path", "--merges", "--format=%s", sha .. ".." .. upstream }) or "", "\n")
		for i = #merges, 1, -1 do
			pr = pr_id(merges[i])
			if pr then
				break
			end
		end
	end
	local function pr_url(id)
		return base .. (is_github and "/pull/" .. id .. "/files" or "/pull-requests/" .. id .. "/diff") .. anchor
	end

	if pr then
		return vim.ui.open(pr_url(pr))
	end

	local commit_url = base .. (is_github and "/commit/" or "/commits/") .. sha .. anchor
	local workspace, repo = repo_path:match("^([^/]+)/([^/]+)$")
	if is_github or not host:find("bitbucket") or not workspace then
		vim.notify("No pull request in the commit message; opening the commit", vim.log.levels.WARN)
		return vim.ui.open(commit_url)
	end

	vim.notify("No pull request in the commit message; asking twg…")
	vim.system({
		"twg",
		"bitbucket",
		"prs",
		"for-commit",
		sha,
		"--workspace",
		workspace,
		"--repo",
		repo,
		"-o",
		"json",
	}, { text = true }, function(res)
		local ok, prs = pcall(vim.json.decode, res.stdout or "")
		vim.schedule(function()
			if not ok or type(prs) ~= "table" or vim.tbl_isempty(prs) then
				vim.notify("twg found no pull request; opening the commit", vim.log.levels.WARN)
				return vim.ui.open(commit_url)
			end
			if #prs == 1 then
				return vim.ui.open(pr_url(prs[1].id))
			end
			vim.ui.select(prs, {
				prompt = "Pull requests containing " .. sha:sub(1, 8),
				format_item = function(p)
					return "#" .. p.id .. "  " .. p.title
				end,
			}, function(choice)
				if choice then
					vim.ui.open(pr_url(choice.id))
				end
			end)
		end)
	end)
end, { desc = "Open the [P]ull request for the current line" })

-- Exit terminal mode in the builtin terminal with a shortcut that is a bit easier
-- for people to discover. Otherwise, you normally need to press <C-\><C-n>, which
-- is not what someone will guess without a bit more experience.
--
-- NOTE: This won't work in all terminal emulators/tmux/etc. Try your own mapping
-- or just use <C-\><C-n> to exit terminal mode
vim.keymap.set("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Exit terminal mode" })

-- TIP: Disable arrow keys in normal mode
vim.keymap.set("n", "<left>", '<cmd>echo "Use h to move!!"<CR>')
vim.keymap.set("n", "<right>", '<cmd>echo "Use l to move!!"<CR>')
vim.keymap.set("n", "<up>", '<cmd>echo "Use k to move!!"<CR>')
vim.keymap.set("n", "<down>", '<cmd>echo "Use j to move!!"<CR>')

-- Easier window navigation
vim.keymap.set("n", "<C-h>", "<C-w><C-h>", { desc = "Move focus to the left window" })
vim.keymap.set("n", "<C-l>", "<C-w><C-l>", { desc = "Move focus to the right window" })
vim.keymap.set("n", "<C-j>", "<C-w><C-j>", { desc = "Move focus to the lower window" })
vim.keymap.set("n", "<C-k>", "<C-w><C-k>", { desc = "Move focus to the upper window" })
vim.keymap.set("i", "<C-h>", "<C-\\><C-N><C-w><C-h>", { desc = "Move focus to the left window" })
vim.keymap.set("i", "<C-l>", "<C-\\><C-N><C-w><C-l>", { desc = "Move focus to the right window" })
vim.keymap.set("i", "<C-j>", "<C-\\><C-N><C-w><C-j>", { desc = "Move focus to the lower window" })
vim.keymap.set("i", "<C-k>", "<C-\\><C-N><C-w><C-k>", { desc = "Move focus to the upper window" })

-- close current window
vim.keymap.set("n", "<C-x>", "<cmd>close<CR>", { desc = "Close the current window" })
vim.keymap.set("i", "<C-x>", "<C-\\><C-N><cmd>close<CR>", { desc = "Close the current window" })
-- save without formatting
vim.keymap.set("n", "<C-s>", "<cmd>noautocmd w<CR>", { desc = "Save without formatting" })
vim.keymap.set("i", "<C-s>", "<C-\\><C-N><cmd>noautocmd w<CR>", { desc = "Save without formatting" })
-- open new window

-- Highlight when yanking (copying) text
--  Try it with `yap` in normal mode
--  See `:help vim.highlight.on_yank()`
vim.api.nvim_create_autocmd("TextYankPost", {
	desc = "Highlight when yanking (copying) text",
	group = vim.api.nvim_create_augroup("kickstart-highlight-yank", { clear = true }),
	callback = function()
		vim.highlight.on_yank()
	end,
})

-- [[ Install `lazy.nvim` plugin manager ]]
--    See `:help lazy.nvim.txt` or https://github.com/folke/lazy.nvim for more info
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
	local lazyrepo = "https://github.com/folke/lazy.nvim.git"
	local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
	if vim.v.shell_error ~= 0 then
		error("Error cloning lazy.nvim:\n" .. out)
	end
end ---@diagnostic disable-next-line: undefined-field
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
	"tpope/vim-sleuth", -- Detect tabstop and shiftwidth automatically
	{ -- Adds git related signs to the gutter, as well as utilities for managing changes
		"lewis6991/gitsigns.nvim",
		opts = {
			signs = {
				add = { text = "+" },
				change = { text = "~" },
				delete = { text = "_" },
				topdelete = { text = "‾" },
				changedelete = { text = "~" },
			},
		},
	},

	{ -- Useful plugin to show you pending keybinds.
		"folke/which-key.nvim",
		event = "VimEnter", -- Sets the loading event to 'VimEnter'
		opts = {
			delay = 0,
			icons = {
				-- set icon mappings to true if you have a Nerd Font
				mappings = vim.g.have_nerd_font,
				-- If you are using a Nerd Font: set icons.keys to an empty table which will use the
				-- default which-key.nvim defined Nerd Font icons, otherwise define a string table
				keys = vim.g.have_nerd_font and {} or {
					Up = "<Up> ",
					Down = "<Down> ",
					Left = "<Left> ",
					Right = "<Right> ",
					C = "<C-…> ",
					M = "<M-…> ",
					D = "<D-…> ",
					S = "<S-…> ",
					CR = "<CR> ",
					Esc = "<Esc> ",
					ScrollWheelDown = "<ScrollWheelDown> ",
					ScrollWheelUp = "<ScrollWheelUp> ",
					NL = "<NL> ",
					BS = "<BS> ",
					Space = "<Space> ",
					Tab = "<Tab> ",
					F1 = "<F1>",
					F2 = "<F2>",
					F3 = "<F3>",
					F4 = "<F4>",
					F5 = "<F5>",
					F6 = "<F6>",
					F7 = "<F7>",
					F8 = "<F8>",
					F9 = "<F9>",
					F10 = "<F10>",
					F11 = "<F11>",
					F12 = "<F12>",
				},
			},

			-- Document existing key chains
			spec = {
				{ "<leader>c", group = "[C]ode", mode = { "n", "x" } },
				{ "<leader>d", group = "[D]ocument" },
				{ "<leader>g", group = "[G]it" },
				{ "<leader>r", group = "[R]ename" },
				{ "<leader>s", group = "[S]earch" },
				{ "<leader>w", group = "[W]orkspace" },
				{ "<leader>t", group = "[T]oggle" },
				{ "<leader>h", group = "Git [H]unk", mode = { "n", "v" } },
			},
		},
	},
	{
		"MagicDuck/grug-far.nvim",
		-- Note (lazy loading): grug-far.lua defers all it's requires so it's lazy by default
		-- additional lazy config to defer loading is not really needed...
		config = function()
			-- optional setup call to override plugin options
			-- alternatively you can set options with vim.g.grug_far = { ... }
			require("grug-far").setup({
				-- options, see Configuration section below
				-- there are no required options atm
			})

			-- Global Ctrl-f toggle for grug-far in all modes
			local function toggle_grug_far()
				local grug_far = require("grug-far")

				-- First, check if there's a visible grug-far window
				for _, win in ipairs(vim.api.nvim_list_wins()) do
					local buf = vim.api.nvim_win_get_buf(win)
					local ok, filetype = pcall(vim.api.nvim_buf_get_option, buf, "filetype")
					if ok and filetype == "grug-far" then
						-- Close the visible window
						vim.api.nvim_win_close(win, false)
						return
					end
				end

				-- No visible window, check if a grug-far buffer exists
				local grug_buf = nil
				for _, buf in ipairs(vim.api.nvim_list_bufs()) do
					if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf) then
						local ok, filetype = pcall(vim.api.nvim_buf_get_option, buf, "filetype")
						if ok and filetype == "grug-far" then
							grug_buf = buf
							break
						end
					end
				end

				-- If we found an existing buffer, open it in a split; otherwise create a new one
				if grug_buf then
					-- Open the existing buffer in a vertical split on the right
					vim.cmd("botright vsplit")
					vim.api.nvim_win_set_buf(0, grug_buf)
				else
					grug_far.open()
				end
			end

			vim.keymap.set("n", "<C-f>", toggle_grug_far, { desc = "Toggle grug-far" })
			vim.keymap.set("i", "<C-f>", function()
				vim.cmd("stopinsert")
				toggle_grug_far()
			end, { desc = "Toggle grug-far" })
			vim.keymap.set("v", "<C-f>", toggle_grug_far, { desc = "Toggle grug-far" })
		end,
	},

	{ -- Fuzzy Finder (files, lsp, etc)
		"nvim-telescope/telescope.nvim",
		event = "VimEnter",
		branch = "0.1.x",
		dependencies = {
			"nvim-lua/plenary.nvim",
			{ -- If encountering errors, see telescope-fzf-native README for installation instructions
				"nvim-telescope/telescope-fzf-native.nvim",

				-- `build` is used to run some command when the plugin is installed/updated.
				-- This is only run then, not every time Neovim starts up.
				build = "make",

				-- `cond` is a condition used to determine whether this plugin should be
				-- installed and loaded.
				cond = function()
					return vim.fn.executable("make") == 1
				end,
			},
			{ "nvim-telescope/telescope-ui-select.nvim" },

			-- Useful for getting pretty icons, but requires a Nerd Font.
			{ "nvim-tree/nvim-web-devicons", enabled = vim.g.have_nerd_font },
		},
		config = function()
			-- Telescope is a fuzzy finder that comes with a lot of different things that
			-- it can fuzzy find! It's more than just a "file finder", it can search
			-- many different aspects of Neovim, your workspace, LSP, and more!
			--
			-- The easiest way to use Telescope, is to start by doing something like:
			--  :Telescope help_tags
			--
			-- After running this command, a window will open up and you're able to
			-- type in the prompt window. You'll see a list of `help_tags` options and
			-- a corresponding preview of the help.
			--
			-- Two important keymaps to use while in Telescope are:
			--  - Insert mode: <c-/>
			--  - Normal mode: ?
			--
			-- This opens a window that shows you all of the keymaps for the current
			-- Telescope picker. This is really useful to discover what Telescope can
			-- do as well as how to actually do it!

			-- [[ Configure Telescope ]]
			-- See `:help telescope` and `:help telescope.setup()`
			require("telescope").setup({
				-- You can put your default mappings / updates / etc. in here
				--  All the info you're looking for is in `:help telescope.setup()`
				--
				defaults = {
					mappings = {
						i = {
							["<C-j>"] = require("telescope.actions").move_selection_next,
							["<C-k>"] = require("telescope.actions").move_selection_previous,
						},
						n = {
							["<C-j>"] = require("telescope.actions").move_selection_next,
							["<C-k>"] = require("telescope.actions").move_selection_previous,
						},
					},
					preview = {
						hide_on_startup = false,
						-- Disable treesitter syntax highlighting to avoid ft_to_lang errors
						treesitter = false,
					},
				},
				-- pickers = {}
				extensions = {
					["ui-select"] = {
						require("telescope.themes").get_dropdown(),
					},
				},
			})

			-- Enable Telescope extensions if they are installed
			pcall(require("telescope").load_extension, "fzf")
			pcall(require("telescope").load_extension, "ui-select")

			-- See `:help telescope.builtin`
			local builtin = require("telescope.builtin")
			vim.keymap.set("n", "<leader>sh", builtin.help_tags, { desc = "[S]earch [H]elp" })
			vim.keymap.set("n", "<leader>sk", builtin.keymaps, { desc = "[S]earch [K]eymaps" })
			vim.keymap.set("n", "<leader>sf", function()
				builtin.find_files({ hidden = true })
			end, { desc = "[S]earch [F]iles (with hidden)" })
			vim.keymap.set("n", "<leader>ss", builtin.builtin, { desc = "[S]earch [S]elect Telescope" })
			vim.keymap.set("n", "<leader>sw", builtin.grep_string, { desc = "[S]earch current [W]ord" })
			vim.keymap.set("n", "<leader>sg", builtin.live_grep, { desc = "[S]earch by [G]rep" })
			vim.keymap.set("n", "<leader>sd", builtin.diagnostics, { desc = "[S]earch [D]iagnostics" })
			vim.keymap.set("n", "<leader>sr", builtin.resume, { desc = "[S]earch [R]esume" })
			vim.keymap.set("n", "<leader>s.", builtin.oldfiles, { desc = '[S]earch Recent Files ("." for repeat)' })
			vim.keymap.set("n", "<leader><leader>", builtin.buffers, { desc = "[ ] Find existing buffers" })

			-- Slightly advanced example of overriding default behavior and theme
			vim.keymap.set("n", "<leader>/", function()
				-- You can pass additional configuration to Telescope to change the theme, layout, etc.
				builtin.current_buffer_fuzzy_find(require("telescope.themes").get_dropdown({
					winblend = 10,
					previewer = false,
				}))
			end, { desc = "[/] Fuzzily search in current buffer" })

			-- It's also possible to pass additional configuration options.
			--  See `:help telescope.builtin.live_grep()` for information about particular keys
			vim.keymap.set("n", "<leader>s/", function()
				builtin.live_grep({
					grep_open_files = true,
					prompt_title = "Live Grep in Open Files",
				})
			end, { desc = "[S]earch [/] in Open Files" })

			-- Shortcut for searching your Neovim configuration files
			vim.keymap.set("n", "<leader>sn", function()
				builtin.find_files({ cwd = vim.fn.stdpath("config") })
			end, { desc = "[S]earch [N]eovim files" })
		end,
	},
	{
		{
			"sindrets/diffview.nvim",
			dependencies = {
				-- nvim-web-devicons is a common dependency for icon support
				{ "nvim-tree/nvim-web-devicons", lazy = true },
			},
			config = function()
				require("diffview").setup()

				-- Toggle function for diffview
				local function toggle_diffview()
					local diffview = require("diffview")
					local lib = require("diffview.lib")
					local view = lib.get_current_view()
					if view then
						-- If diffview is open, close it, but get the current_file and line first. Then, we find the buffer and set the cursor back to where it was.
						local current_file = vim.fn.expand("%")
						local current_line = vim.fn.line(".")
						diffview.close()
						local bufnr = vim.fn.bufnr(current_file)
						if bufnr ~= -1 then
							local win_ids = vim.fn.win_findbuf(bufnr)
							if #win_ids > 0 then
								vim.api.nvim_set_current_win(win_ids[1])
								vim.api.nvim_win_set_cursor(win_ids[1], { current_line, 0 })
							end
						end
					else
						local current_file = vim.fn.expand("%")
						if current_file ~= "" then
							local current_line = vim.fn.line(".")
							local git_status =
								vim.fn.system("git diff --name-only " .. vim.fn.shellescape(current_file))
							if vim.v.shell_error == 0 and git_status ~= "" then
								vim.cmd("DiffviewOpen -- " .. vim.fn.fnameescape(current_file))
								local right_win = vim.fn.winnr("2l")
								local win_id = vim.fn.win_getid(right_win)
								vim.fn.win_gotoid(win_id)

								vim.defer_fn(function()
									vim.cmd("normal! zR")
									vim.api.nvim_win_set_cursor(win_id, { current_line, 0 })
								end, 200)

								vim.cmd("DiffviewToggleFiles")

								return
							end
						end

						vim.cmd("DiffviewOpen")
					end
				end

				vim.keymap.set("n", "<C-g>", toggle_diffview, { desc = "Toggle Diffview" })
			end,
		},
	},

	-- LSP Plugins
	{
		-- `lazydev` configures Lua LSP for your Neovim config, runtime and plugins
		-- used for completion, annotations and signatures of Neovim apis
		"folke/lazydev.nvim",
		ft = "lua",
		opts = {
			library = {
				-- Load luvit types when the `vim.uv` word is found
				{ path = "${3rd}/luv/library", words = { "vim%.uv" } },
			},
		},
	},
	{
		-- Main LSP Configuration
		"neovim/nvim-lspconfig",
		dependencies = {
			-- Automatically install LSPs and related tools to stdpath for Neovim
			-- Mason must be loaded before its dependents so we need to set it up here.
			-- NOTE: `opts = {}` is the same as calling `require('mason').setup({})`
			{ "williamboman/mason.nvim", opts = {} },
			"williamboman/mason-lspconfig.nvim",
			"WhoIsSethDaniel/mason-tool-installer.nvim",

			-- Useful status updates for LSP.
			{ "j-hui/fidget.nvim", opts = {} },

			-- Allows extra capabilities provided by nvim-cmp
			"hrsh7th/cmp-nvim-lsp",
		},
		config = function()
			-- Brief aside: **What is LSP?**
			--
			-- LSP is an initialism you've probably heard, but might not understand what it is.
			--
			-- LSP stands for Language Server Protocol. It's a protocol that helps editors
			-- and language tooling communicate in a standardized fashion.
			--
			-- In general, you have a "server" which is some tool built to understand a particular
			-- language (such as `gopls`, `lua_ls`, `rust_analyzer`, etc.). These Language Servers
			-- (sometimes called LSP servers, but that's kind of like ATM Machine) are standalone
			-- processes that communicate with some "client" - in this case, Neovim!
			--
			-- LSP provides Neovim with features like:
			--  - Go to definition
			--  - Find references
			--  - Autocompletion
			--  - Symbol Search
			--  - and more!
			--
			-- Thus, Language Servers are external tools that must be installed separately from
			-- Neovim. This is where `mason` and related plugins come into play.
			--
			-- If you're wondering about lsp vs treesitter, you can check out the wonderfully
			-- and elegantly composed help section, `:help lsp-vs-treesitter`

			--  This function gets run when an LSP attaches to a particular buffer.
			--    That is to say, every time a new file is opened that is associated with
			--    an lsp (for example, opening `main.rs` is associated with `rust_analyzer`) this
			--    function will be executed to configure the current buffer
			vim.api.nvim_create_autocmd("LspAttach", {
				group = vim.api.nvim_create_augroup("kickstart-lsp-attach", { clear = true }),
				callback = function(event)
					-- NOTE: Remember that Lua is a real programming language, and as such it is possible
					-- to define small helper and utility functions so you don't have to repeat yourself.
					--
					-- In this case, we create a function that lets us more easily define mappings specific
					-- for LSP related items. It sets the mode, buffer and description for us each time.
					local map = function(keys, func, desc, mode)
						mode = mode or "n"
						vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
					end

					-- Jump to the definition of the word under your cursor.
					--  This is where a variable was first declared, or where a function is defined, etc.
					--  To jump back, press <C-t>.
					map("gd", require("telescope.builtin").lsp_definitions, "[G]oto [D]efinition")

					-- Find references for the word under your cursor.
					map("gr", require("telescope.builtin").lsp_references, "[G]oto [R]eferences")

					-- Jump to the implementation of the word under your cursor.
					--  Useful when your language has ways of declaring types without an actual implementation.
					map("gI", require("telescope.builtin").lsp_implementations, "[G]oto [I]mplementation")

					-- Jump to the type of the word under your cursor.
					--  Useful when you're not sure what type a variable is and you want to see
					--  the definition of its *type*, not where it was *defined*.
					map("<leader>D", require("telescope.builtin").lsp_type_definitions, "Type [D]efinition")

					-- Fuzzy find all the symbols in your current document.
					--  Symbols are things like variables, functions, types, etc.
					map("<leader>ds", require("telescope.builtin").lsp_document_symbols, "[D]ocument [S]ymbols")

					-- Fuzzy find all the symbols in your current workspace.
					--  Similar to document symbols, except searches over your entire project.
					map(
						"<leader>ws",
						require("telescope.builtin").lsp_dynamic_workspace_symbols,
						"[W]orkspace [S]ymbols"
					)

					-- Rename the variable under your cursor.
					--  Most Language Servers support renaming across files, etc.
					map("<leader>rn", vim.lsp.buf.rename, "[R]e[n]ame")

					-- Execute a code action, usually your cursor needs to be on top of an error
					-- or a suggestion from your LSP for this to activate.
					map("<leader>ca", vim.lsp.buf.code_action, "[C]ode [A]ction", { "n", "x" })

					-- WARN: This is not Goto Definition, this is Goto Declaration.
					--  For example, in C this would take you to the header.
					map("gD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")

					-- This function resolves a difference between neovim nightly (version 0.11) and stable (version 0.10)
					---@param client vim.lsp.Client
					---@param method vim.lsp.protocol.Method
					---@param bufnr? integer some lsp support methods only in specific files
					---@return boolean
					local function client_supports_method(client, method, bufnr)
						if vim.fn.has("nvim-0.11") == 1 then
							return client:supports_method(method, bufnr)
						else
							return client.supports_method(method, { bufnr = bufnr })
						end
					end

					-- The following two autocommands are used to highlight references of the
					-- word under your cursor when your cursor rests there for a little while.
					--    See `:help CursorHold` for information about when this is executed
					--
					-- When you move your cursor, the highlights will be cleared (the second autocommand).
					local client = vim.lsp.get_client_by_id(event.data.client_id)
					if
						client
						and client_supports_method(
							client,
							vim.lsp.protocol.Methods.textDocument_documentHighlight,
							event.buf
						)
					then
						local highlight_augroup =
							vim.api.nvim_create_augroup("kickstart-lsp-highlight", { clear = false })
						vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
							buffer = event.buf,
							group = highlight_augroup,
							callback = vim.lsp.buf.document_highlight,
						})

						vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
							buffer = event.buf,
							group = highlight_augroup,
							callback = vim.lsp.buf.clear_references,
						})

						vim.api.nvim_create_autocmd("LspDetach", {
							group = vim.api.nvim_create_augroup("kickstart-lsp-detach", { clear = true }),
							callback = function(event2)
								vim.lsp.buf.clear_references()
								vim.api.nvim_clear_autocmds({ group = "kickstart-lsp-highlight", buffer = event2.buf })
							end,
						})
					end

					-- The following code creates a keymap to toggle inlay hints in your
					-- code, if the language server you are using supports them
					--
					-- This may be unwanted, since they displace some of your code
					if
						client
						and client_supports_method(client, vim.lsp.protocol.Methods.textDocument_inlayHint, event.buf)
					then
						map("<leader>th", function()
							vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }))
						end, "[T]oggle Inlay [H]ints")
					end
				end,
			})

			-- Diagnostic Config
			-- See :help vim.diagnostic.Opts
			vim.diagnostic.config({
				severity_sort = true,
				float = { border = "rounded", source = "if_many" },
				underline = { severity = vim.diagnostic.severity.ERROR },
				signs = vim.g.have_nerd_font and {
					text = {
						[vim.diagnostic.severity.ERROR] = "󰅚 ",
						[vim.diagnostic.severity.WARN] = "󰀪 ",
						[vim.diagnostic.severity.INFO] = "󰋽 ",
						[vim.diagnostic.severity.HINT] = "󰌶 ",
					},
				} or {},
				virtual_text = {
					source = "if_many",
					spacing = 2,
					format = function(diagnostic)
						local diagnostic_message = {
							[vim.diagnostic.severity.ERROR] = diagnostic.message,
							[vim.diagnostic.severity.WARN] = diagnostic.message,
							[vim.diagnostic.severity.INFO] = diagnostic.message,
							[vim.diagnostic.severity.HINT] = diagnostic.message,
						}
						return diagnostic_message[diagnostic.severity]
					end,
				},
			})

			-- LSP servers and clients are able to communicate to each other what features they support.
			--  By default, Neovim doesn't support everything that is in the LSP specification.
			--  When you add nvim-cmp, luasnip, etc. Neovim now has *more* capabilities.
			--  So, we create new capabilities with nvim cmp, and then broadcast that to the servers.
			local capabilities = vim.lsp.protocol.make_client_capabilities()
			capabilities = vim.tbl_deep_extend("force", capabilities, require("cmp_nvim_lsp").default_capabilities())

			-- Enable the following language servers
			--  Feel free to add/remove any LSPs that you want here. They will automatically be installed.
			--
			--  Add any additional override configuration in the following tables. Available keys are:
			--  - cmd (table): Override the default command used to start the server
			--  - filetypes (table): Override the default list of associated filetypes for the server
			--  - capabilities (table): Override fields in capabilities. Can be used to disable certain LSP features.
			--  - settings (table): Override the default settings passed when initializing the server.
			--        For example, to see the options for `lua_ls`, you could go to: https://luals.github.io/wiki/settings/
			local servers = {
				clangd = {
					cmd = {
						"/opt/homebrew/opt/llvm/bin/clangd",
						"--query-driver=/**/g++*", -- The wildcards are crucial here
					},
					init_options = {
						fallbackFlags = { "-std=c++17" },
					},
				},
				gopls = {
					settings = {
						gopls = {
							analyses = {
								unusedparams = true,
								shadow = true,
							},
							staticcheck = true,
							gofumpt = true,
							hints = {
								assignVariableTypes = true,
								compositeLiteralFields = true,
								constantValues = true,
								functionTypeParameters = true,
								parameterNames = true,
								rangeVariableTypes = true,
							},
						},
					},
				},
				basedpyright = {},
				rust_analyzer = {
					settings = {
						["rust-analyzer"] = {
							cargo = { allFeatures = true },
							check = { command = "clippy" },
							procMacro = { enable = true },
						},
					},
				},
				-- ... etc. See `:help lspconfig-all` for a list of all the pre-configured LSPs
				--
				-- Some languages (like typescript) have entire language plugins that can be useful:
				--    https://github.com/pmizio/typescript-tools.nvim
				--
				-- But for many setups, the LSP (`ts_ls`) will work just fine
				prismals = {},
				biome = {},
				tsgo = {},
				denols = {},
				roslyn_ls = {},
				slangd = {
					filetypes = { "hlsl", "shaderslang" },
				},
				lua_ls = {

					-- cmd = { ... },
					-- filetypes = { ... },
					-- capabilities = {},
					settings = {
						Lua = {
							completion = {
								callSnippet = "Replace",
							},
							-- You can toggle below to ignore Lua_LS's noisy `missing-fields` warnings
							-- diagnostics = { disable = { 'missing-fields' } },
						},
					},
				},
			}

			-- Ensure the servers and tools above are installed
			--
			-- To check the current status of installed tools and/or manually install
			-- other tools, you can run
			--    :Mason
			--
			-- You can press `g?` for help in this menu.
			--
			-- `mason` had to be setup earlier: to configure its options see the
			-- `dependencies` table for `nvim-lspconfig` above.
			--
			-- You can add other tools here that you want Mason to install
			-- for you, so that they are available from within Neovim.
			local ensure_installed = vim.tbl_keys(servers or {})
			ensure_installed = vim.tbl_filter(function(tool)
				return tool ~= "gopls"
			end, ensure_installed)
			vim.list_extend(ensure_installed, {
				"stylua",
				"biome",
			})
			require("mason-tool-installer").setup({ ensure_installed = ensure_installed })

			vim.lsp.config("*", { capabilities = capabilities })
			for server_name, server in pairs(servers) do
				vim.lsp.config(server_name, server)
			end

			require("mason-lspconfig").setup({
				ensure_installed = {}, -- explicitly set to an empty table (Kickstart populates installs via mason-tool-installer)
				automatic_installation = false,
				-- jdtls is started by nvim-jdtls; enabling it here too would win the race and
				-- attach a client with none of that configuration.
				automatic_enable = { exclude = { "jdtls" } },
			})

			vim.lsp.config("kotlin_lsp", {
				cmd = { "kotlin-lsp", "--stdio" },
				capabilities = capabilities,
			})
			vim.lsp.enable("kotlin_lsp")
		end,
	},

	{
		"mfussenegger/nvim-jdtls",
		ft = { "java" },
		dependencies = {
			"neovim/nvim-lspconfig",
			"mfussenegger/nvim-dap",
		},
	},

	{
		"kristijanhusak/vim-dadbod-ui",
		dependencies = {
			{ "tpope/vim-dadbod", lazy = true },
			{ "kristijanhusak/vim-dadbod-completion", ft = { "sql", "mysql", "plsql" }, lazy = true }, -- Optional
		},
		cmd = {
			"DBUI",
			"DBUIToggle",
			"DBUIAddConnection",
			"DBUIFindBuffer",
		},
		config = function()
			-- Your DBUI configuration
			vim.g.db_ui_use_nerd_fonts = 1
			-- keymap to open DBUI
			vim.keymap.set("n", "<leader>b", "<cmd>DBUIToggle<CR>", { desc = "Data[B]ase Browser" })
		end,
	},
	{ -- Autoformat
		"stevearc/conform.nvim",
		event = { "BufWritePre" },
		cmd = { "ConformInfo" },
		keys = {
			{
				"<leader>f",
				function()
					require("conform").format({ async = true, lsp_format = "fallback" })
				end,
				mode = "",
				desc = "[F]ormat buffer",
			},
		},
		opts = {
			notify_on_error = false,
			format_on_save = function(bufnr)
				-- just disabling format on save for now
				-- return nil
				-- Disable "format_on_save lsp_fallback" for languages that don't
				-- have a well standardized coding style. You can add additional
				-- languages here or re-enable it for the disabled ones.
				local disable_filetypes = { c = true, cpp = true }
				if disable_filetypes[vim.bo[bufnr].filetype] then
					return nil
				else
					return {
						timeout_ms = 500,
						lsp_format = "fallback",
					}
				end
			end,
			formatters_by_ft = {
				go = { "goimports", "gofmt" },
				lua = { "stylua" },
				rust = { "rustfmt" },
				-- Conform can also run multiple formatters sequentially
				python = { "isort", "black" },
				javascript = { "biome-check" },
				typescript = { "biome-check" },
				json = { "biome" },
				cs = { "csharpier" },
			},
		},
	},

	{ -- Autocompletion
		"hrsh7th/nvim-cmp",
		event = "InsertEnter",
		dependencies = {
			-- Snippet Engine & its associated nvim-cmp source
			{
				"L3MON4D3/LuaSnip",
				build = (function()
					-- Build Step is needed for regex support in snippets.
					-- This step is not supported in many windows environments.
					-- Remove the below condition to re-enable on windows.
					if vim.fn.has("win32") == 1 or vim.fn.executable("make") == 0 then
						return
					end
					return "make install_jsregexp"
				end)(),
				dependencies = {
					-- `friendly-snippets` contains a variety of premade snippets.
					--    See the README about individual language/framework/plugin snippets:
					--    https://github.com/rafamadriz/friendly-snippets
					-- {
					--   'rafamadriz/friendly-snippets',
					--   config = function()
					--     require('luasnip.loaders.from_vscode').lazy_load()
					--   end,
					-- },
				},
			},
			"saadparwaiz1/cmp_luasnip",

			-- Adds other completion capabilities.
			--  nvim-cmp does not ship with all sources by default. They are split
			--  into multiple repos for maintenance purposes.
			"hrsh7th/cmp-nvim-lsp",
			"hrsh7th/cmp-path",
			"hrsh7th/cmp-nvim-lsp-signature-help",
		},
		config = function()
			-- See `:help cmp`
			local cmp = require("cmp")
			local luasnip = require("luasnip")
			luasnip.config.setup({})

			cmp.setup({
				snippet = {
					expand = function(args)
						luasnip.lsp_expand(args.body)
					end,
				},
				completion = { completeopt = "menu,menuone,noinsert" },

				-- For an understanding of why these mappings were
				-- chosen, you will need to read `:help ins-completion`
				--
				-- No, but seriously. Please read `:help ins-completion`, it is really good!
				mapping = cmp.mapping.preset.insert({
					-- Select the [n]ext item
					["<C-n>"] = cmp.mapping.select_next_item(),
					-- Select the [p]revious item
					["<C-p>"] = cmp.mapping.select_prev_item(),
					-- Alternative navigation with j/k
					["<C-j>"] = cmp.mapping.select_next_item(),
					["<C-k>"] = cmp.mapping.select_prev_item(),

					-- Scroll the documentation window [b]ack / [f]orward
					["<C-b>"] = cmp.mapping.scroll_docs(-4),
					["<C-f>"] = cmp.mapping.scroll_docs(4),

					-- Accept completion with Ctrl+Space
					["<C-Space>"] = cmp.mapping.confirm({ select = true }),

					-- If you prefer more traditional completion keymaps,
					-- you can uncomment the following lines
					--['<CR>'] = cmp.mapping.confirm { select = true },
					--['<Tab>'] = cmp.mapping.select_next_item(),
					--['<S-Tab>'] = cmp.mapping.select_prev_item(),

					-- Manually trigger a completion from nvim-cmp.
					--  Generally you don't need this, because nvim-cmp will display
					--  completions whenever it has completion options available.
					["<A-k>"] = cmp.mapping.complete({}),

					-- Think of <A-l> as moving to the right of your snippet expansion.
					--  So if you have a snippet that's like:
					--  function $name($args)
					--    $body
					--  end
					--
					-- <A-l> will move you to the right of each of the expansion locations.
					-- <A-h> is similar, except moving you backwards.
					["<A-l>"] = cmp.mapping(function()
						if luasnip.expand_or_locally_jumpable() then
							luasnip.expand_or_jump()
						end
					end, { "i", "s" }),
					["<A-h>"] = cmp.mapping(function()
						if luasnip.locally_jumpable(-1) then
							luasnip.jump(-1)
						end
					end, { "i", "s" }),

					-- For more advanced Luasnip keymaps (e.g. selecting choice nodes, expansion) see:
					--    https://github.com/L3MON4D3/LuaSnip?tab=readme-ov-file#keymaps
				}),
				sources = {
					{
						name = "lazydev",
						-- set group index to 0 to skip loading LuaLS completions as lazydev recommends it
						group_index = 0,
					},
					{ name = "nvim_lsp" },
					{ name = "luasnip" },
					{ name = "path" },
					{ name = "nvim_lsp_signature_help" },
				},
			})
		end,
	},
	-- Using Lazy
	{
		"navarasu/onedark.nvim",
		priority = 1000,
		config = function()
			require("onedark").setup({
				style = "darker",
				transparent = true,
			})
			-- Enable theme
			require("onedark").load()
		end,
	},
	-- Highlight todo, notes, etc in comments
	{
		"folke/todo-comments.nvim",
		event = "VimEnter",
		dependencies = { "nvim-lua/plenary.nvim" },
		opts = { signs = false },
		keywords = {
			FIX = {
				icon = " ", -- icon used for the sign, and in search results
				color = "error", -- can be a hex color, or a named color (see below)
				alt = { "FIXME", "BUG", "FIXIT", "ISSUE", "NOCOMMIT", "NOMERGE" }, -- a set of other keywords that all map to this FIX keywords
				-- signs = false, -- configure signs for some keywords individually
			},
			TODO = { icon = " ", color = "info" },
			HACK = { icon = " ", color = "warning" },
			WARN = { icon = " ", color = "warning", alt = { "WARNING", "XXX" } },
			PERF = { icon = " ", alt = { "OPTIM", "PERFORMANCE", "OPTIMIZE" } },
			NOTE = { icon = " ", color = "hint", alt = { "INFO" } },
			TEST = { icon = "⏲ ", color = "test", alt = { "TESTING", "PASSED", "FAILED" } },
		},
	},

	{ -- Collection of various small independent plugins/modules
		"echasnovski/mini.nvim",
		config = function()
			-- Better Around/Inside textobjects
			--
			-- Examples:
			--  - va)  - [V]isually select [A]round [)]paren
			--  - yinq - [Y]ank [I]nside [N]ext [Q]uote
			--  - ci'  - [C]hange [I]nside [']quote
			require("mini.ai").setup({ n_lines = 500 })
			require("mini.indentscope").setup({
				symbol = "│",
				delay = 100,
			})

			-- Add/delete/replace surroundings (brackets, quotes, etc.)
			--
			-- - saiw) - [S]urround [A]dd [I]nner [W]ord [)]Paren
			-- - sd'   - [S]urround [D]elete [']quotes
			-- - sr)'  - [S]urround [R]eplace [)] [']
			require("mini.surround").setup()
			require("mini.files").setup()
			vim.keymap.set("n", "<leader>fo", function()
				require("mini.files").open(vim.fn.expand("%:p:h"))
			end, { desc = "Open current file's directory" })
			-- ... and there is more!
			--  Check out: https://github.com/echasnovski/mini.nvim
		end,
	},
	{
		"catgoose/nvim-colorizer.lua",
		event = "BufReadPre",
		opts = {
			user_default_options = {
				names = false,
				tailwind = true,
				css = true,
				css_fn = true,
				hsl_fn = true,
				rgb_fn = true,
				RRGGBBAA = true,
			},
		},
	},

	-- Session persistence
	{
		"olimorris/persisted.nvim",
		event = "BufReadPre", -- Ensure the plugin loads only when a buffer has been loaded
		opts = {
			-- Your config goes here ...
		},
	},

	{
		"f-person/git-blame.nvim",
		-- load the plugin at startup
		event = "VeryLazy",
		-- Because of the keys part, you will be lazy loading this plugin.
		-- The plugin will only load once one of the keys is used.
		-- If you want to load the plugin at startup, add something like event = "VeryLazy",
		-- or lazy = false. One of both options will work.
		opts = {
			-- your configuration comes here
			-- for example
			enabled = true, -- if you want to enable the plugin
			message_template = "     <summary> • <date> • <author> • <<sha>>", -- template for the blame message, check the Message template section for more options
			date_format = "%m-%d-%Y %H:%M", -- template for the date, check Date format section for more options
			virtual_text_column = 1, -- virtual text start column, check Start virtual text at column section for more options
		},
	},
	{
		"github/copilot.vim",

		config = function()
			-- Add a keybind to accept the Copilot suggestion with ctrl + enter
			vim.keymap.set("i", "<C-CR>", function()
				vim.fn.feedkeys(vim.fn["copilot#Accept"](), "n")
			end, { silent = true, desc = "Accept Copilot suggestion" })
		end,
	},
	{ -- Highlight, edit, and navigate code
		"nvim-treesitter/nvim-treesitter",
		build = ":TSUpdate",
		main = "nvim-treesitter", -- Sets main module to use for opts
		-- [[ Configure Treesitter ]] See `:help nvim-treesitter`
		opts = {
			ensure_installed = {
				"bash",
				"c",
				"go",
				"gomod",
				"gosum",
				"gotmpl",
				"diff",
				"html",
				"java",
				"lua",
				"luadoc",
				"markdown",
				"markdown_inline",
				"query",
				"rust",
				"vim",
				"vimdoc",
			},
			-- Autoinstall languages that are not installed
			auto_install = true,
			highlight = {
				enable = true,
				-- Some languages depend on vim's regex highlighting system (such as Ruby) for indent rules.
				--  If you are experiencing weird indenting issues, add the language to
				--  the list of additional_vim_regex_highlighting and disabled languages for indent.
				additional_vim_regex_highlighting = { "ruby" },
			},
			indent = { enable = true, disable = { "ruby" } },
		},
		-- There are additional nvim-treesitter modules that you can use to interact
		-- with nvim-treesitter. You should go explore a few and see what interests you:
		--
		--    - Incremental selection: Included, see `:help nvim-treesitter-incremental-selection-mod`
		--    - Show your current context: https://github.com/nvim-treesitter/nvim-treesitter-context
		--    - Treesitter + textobjects: https://github.com/nvim-treesitter/nvim-treesitter-textobjects
	},
	{
		"hat0uma/csvview.nvim",
		---@module "csvview"
		---@type CsvView.Options
		opts = {
			parser = { comments = { "#", "//" } },
			keymaps = {
				-- Text objects for selecting fields
				textobject_field_inner = { "if", mode = { "o", "x" } },
				textobject_field_outer = { "af", mode = { "o", "x" } },
				-- Excel-like navigation:
				-- Use <Tab> and <S-Tab> to move horizontally between fields.
				-- Use <Enter> and <S-Enter> to move vertically between rows and place the cursor at the end of the field.
				-- Note: In terminals, you may need to enable CSI-u mode to use <S-Tab> and <S-Enter>.
				jump_next_field_end = { "<Tab>", mode = { "n", "v" } },
				jump_prev_field_end = { "<S-Tab>", mode = { "n", "v" } },
				jump_next_row = { "<Enter>", mode = { "n", "v" } },
				jump_prev_row = { "<S-Enter>", mode = { "n", "v" } },
			},
		},
		cmd = { "CsvViewEnable", "CsvViewDisable", "CsvViewToggle" },
	},
	{
		"nvim-lualine/lualine.nvim",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		config = function()
			require("lualine").setup({
				options = {
					theme = "auto",
					globalstatus = true,
				},
				sections = {
					lualine_a = {
						function()
							return vim.fn.mode()
						end,
					},
					lualine_b = {},
					lualine_c = { { "filename", path = 2 } }, -- path = 1 shows relative path
					lualine_x = {},
					lualine_y = {},
					lualine_z = { "location" },
				},
			})
		end,
	},
	{ -- VS Code-like definition/references behavior
		"dnlhc/glance.nvim",
		config = function()
			local glance = require("glance")
			local actions = glance.actions

			glance.setup({
				height = 18,
				zindex = 45,
				border = {
					enable = true,
					top_char = "―",
					bottom_char = "―",
				},
				list = {
					position = "right",
					width = 0.33,
				},
				theme = {
					enable = true,
					mode = "auto",
				},
				mappings = {
					list = {
						["j"] = actions.next,
						["k"] = actions.previous,
						["<Down>"] = actions.next,
						["<Up>"] = actions.previous,
						["<Tab>"] = actions.next_location,
						["<S-Tab>"] = actions.previous_location,
						["<C-u>"] = actions.preview_scroll_win(5),
						["<C-d>"] = actions.preview_scroll_win(-5),
						["v"] = actions.jump_vsplit,
						["s"] = actions.jump_split,
						["t"] = actions.jump_tab,
						["<CR>"] = actions.jump,
						["o"] = actions.jump,
						["<leader>l"] = actions.enter_win("preview"),
						["q"] = actions.close,
						["Q"] = actions.close,
						["<Esc>"] = actions.close,
					},
					preview = {
						["Q"] = actions.close,
						["<Tab>"] = actions.next_location,
						["<S-Tab>"] = actions.previous_location,
						["<leader>l"] = actions.enter_win("list"),
					},
				},
			})

			-- Smart Ctrl+] behavior: try definition first, then references
			vim.keymap.set("n", "<C-]>", function()
				-- Check if LSP is available
				local clients = vim.lsp.get_clients({ bufnr = 0 })
				if #clients == 0 then
					print("No LSP clients available")
					return
				end

				-- Store original position to check if we moved
				local original_pos = vim.api.nvim_win_get_cursor(0)
				local original_buf = vim.api.nvim_get_current_buf()

				-- First try the built-in go-to-definition
				vim.lsp.buf.definition()

				-- After a short delay, check if we moved
				vim.defer_fn(function()
					local new_pos = vim.api.nvim_win_get_cursor(0)
					local new_buf = vim.api.nvim_get_current_buf()

					-- If we didn't move to a different line/file, we're likely already on the definition
					-- (even if we moved within the same line to beginning of word)
					if new_buf == original_buf and new_pos[1] == original_pos[1] then
						-- We didn't move, check references and jump if only one
						local params = vim.lsp.util.make_position_params(0, clients[1].offset_encoding)
						-- Include the declaration in references
						params.context = { includeDeclaration = true }

						vim.lsp.buf_request(0, "textDocument/references", params, function(_, references, _, _)
							print("References found: " .. (references and #references or 0))
							if not references or vim.tbl_isempty(references) then
								print("No references found")
							elseif #references == 1 then
								-- Only one reference, jump directly to it
								local ref = references[1]
								if ref and ref.uri then
									local bufnr = vim.uri_to_bufnr(ref.uri)
									if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
										vim.api.nvim_set_current_buf(bufnr)
										vim.api.nvim_win_set_cursor(0, {
											ref.range.start.line + 1,
											ref.range.start.character,
										})
									end
								end
							elseif #references == 2 then
								-- Two references (likely definition + one usage), filter out current location
								local current_uri = vim.uri_from_bufnr(original_buf)
								local current_line = original_pos[1] - 1
								local other_ref = nil

								for _, ref in ipairs(references) do
									if ref.uri ~= current_uri or ref.range.start.line ~= current_line then
										other_ref = ref
										break
									end
								end

								if other_ref then
									-- Jump to the other reference
									local bufnr = vim.uri_to_bufnr(other_ref.uri)
									if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
										vim.api.nvim_set_current_buf(bufnr)
										vim.api.nvim_win_set_cursor(0, {
											other_ref.range.start.line + 1,
											other_ref.range.start.character,
										})
									end
								else
									vim.cmd("Glance references")
								end
							else
								-- Multiple references, show in glance
								vim.cmd("Glance references")
							end
						end)
					end
				end, 50) -- 50ms delay to allow definition jump to complete
			end, { desc = "Smart definition/references" })

			-- Additional keymaps for explicit glance commands
			vim.keymap.set("n", "gd", "<CMD>Glance definitions<CR>", { desc = "Glance definitions" })
			vim.keymap.set("n", "gr", "<CMD>Glance references<CR>", { desc = "Glance references" })
			vim.keymap.set("n", "gy", "<CMD>Glance type_definitions<CR>", { desc = "Glance type definitions" })
			vim.keymap.set("n", "gm", "<CMD>Glance implementations<CR>", { desc = "Glance implementations" })
		end,
	},

	-- The following comments only work if you have downloaded the kickstart repo, not just copy pasted the
	-- init.lua. If you want these files, they are in the repository, so you can just download them and
	-- place them in the correct locations.

	-- NOTE: Next step on your Neovim journey: Add/Configure additional plugins for Kickstart
	--
	--  Here are some example plugins that I've included in the Kickstart repository.
	--  Uncomment any of the lines below to enable them (you will need to restart nvim).
	--
	-- require 'kickstart.plugins.debug',
	-- require("kickstart.plugins.indent_line"),
	-- require("kickstart.plugins.lint"),
	-- require 'kickstart.plugins.autopairs',
	-- require 'kickstart.plugins.neo-tree',
	-- require("kickstart.plugins.gitsigns"), -- adds gitsigns recommend keymaps

	-- NOTE: The import below can automatically add your own plugins, configuration, etc from `lua/custom/plugins/*.lua`
	--    This is the easiest way to modularize your config.
	--
	--  Uncomment the following line and add your plugins to `lua/custom/plugins/*.lua` to get going.
	-- { import = 'custom.plugins' },
	--
	-- For additional information with loading, sourcing and examples see `:help lazy.nvim-🔌-plugin-spec`
	-- Or use telescope!
	-- In normal mode type `<space>sh` then write `lazy.nvim-plugin`
	-- you can continue same window with `<space>sr` which resumes last telescope search
}, {
	ui = {
		-- If you are using a Nerd Font: set icons to an empty table which will use the
		-- default lazy.nvim defined Nerd Font icons, otherwise define a unicode icons table
		icons = vim.g.have_nerd_font and {} or {
			cmd = "⌘",
			config = "🛠",
			event = "📅",
			ft = "📂",
			init = "⚙",
			keys = "🗝",
			plugin = "🔌",
			runtime = "💻",
			require = "🌙",
			source = "📄",
			start = "🚀",
			task = "📌",
			lazy = "💤 ",
		},
	},
})

vim.lsp.enable("tsgo")
vim.lsp.enable("pyright")

-- [[ Configure Java LSP (jdtls) ]]
local jdtls_refreshed_modules = {}
local jdtls_classpath_watchers = {}
local jdtls_swept_roots = {}

-- m2e narrows a source folder to the <includes> of any maven-compiler-plugin execution bound to the
-- compile goal, so an annotation-processor-only execution listing a few files (confluence-core) drops
-- the rest of the module off the build path: syntax errors only, no references. It reads those
-- includes straight off the Maven execution plan, so a lifecycle mapping cannot suppress them, and it
-- rewrites .classpath whenever the project configuration is updated.
local function jdtls_widen_source_folders(classpath)
	local file = io.open(classpath, "r")
	if not file then
		return
	end
	local content = file:read("a")
	file:close()
	if not content:find('including="', 1, true) then
		return
	end
	file = assert(io.open(classpath, "w"))
	file:write((content:gsub(' including="[^"]*"', "")))
	file:close()
end

-- jdtls only honours .classpath as it stands when the project is loaded, so every narrowed source
-- folder has to be widened before the server starts.
local function jdtls_widen_root_source_folders(root)
	if jdtls_swept_roots[root] then
		return
	end
	jdtls_swept_roots[root] = true
	local find = ("find %s -name .classpath -not -path '*/target/*' -print0 | xargs -0 grep -l 'including=\"'"):format(
		vim.fn.shellescape(root)
	)
	for _, classpath in ipairs(vim.fn.systemlist({ "sh", "-c", find })) do
		jdtls_widen_source_folders(classpath)
	end
end

local function jdtls_watch_classpath(module)
	if jdtls_classpath_watchers[module] then
		return
	end
	local classpath = module .. "/.classpath"
	local watcher = assert(vim.uv.new_fs_event())
	jdtls_classpath_watchers[module] = watcher
	local rearm
	rearm = function()
		watcher:stop()
		watcher:start(classpath, {}, function()
			vim.schedule(function()
				jdtls_widen_source_folders(classpath)
				rearm()
			end)
		end)
	end
	rearm()
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = "java",
	callback = function(event)
		local jdtls_ok, jdtls = pcall(require, "jdtls")
		local launcher = vim.fn.stdpath("data") .. "/mason/bin/jdtls"
		if not jdtls_ok or vim.fn.executable(launcher) == 0 then
			vim.notify("jdtls unavailable: run :Lazy sync and :MasonInstall jdtls", vim.log.levels.WARN)
			return
		end

		local root = vim.fs.root(event.buf, { "mvnw", "gradlew", ".git" }) or vim.fn.getcwd()
		local workspace = vim.fn.stdpath("cache")
			.. "/jdtls/"
			.. vim.fn.fnamemodify(root, ":t")
			.. "-"
			.. vim.fn.sha256(root):sub(1, 8)

		local capabilities = vim.tbl_deep_extend(
			"force",
			vim.lsp.protocol.make_client_capabilities(),
			require("cmp_nvim_lsp").default_capabilities()
		)
		-- File watching over a repo the size of the Confluence monolith saturates the CPU;
		-- external changes (branch switches, builds) need :JdtRestart to be picked up.
		capabilities.workspace.didChangeWatchedFiles.dynamicRegistration = false

		jdtls_widen_root_source_folders(root)

		jdtls.start_or_attach({
			cmd = {
				launcher,
				"-data",
				workspace,
				"--jvm-arg=-Xms2g",
				"--jvm-arg=-Xmx16g",
				"--jvm-arg=-XX:+UseG1GC",
				"--jvm-arg=-XX:GCTimeRatio=4",
				"--jvm-arg=-XX:AdaptiveSizePolicyWeight=90",
				"--jvm-arg=-Dsun.zip.disableMemoryMapping=true",
				"--jvm-arg=-Dlog.level=ERROR",
			},
			root_dir = root,
			capabilities = capabilities,
			settings = {
				java = {
					autobuild = { enabled = false },
					maxConcurrentBuilds = 4,
					eclipse = { downloadSources = true },
					maven = { downloadSources = true, downloadJavadoc = false },
					references = { includeDecompiledSources = true },
					signatureHelp = { enabled = true },
					format = { enabled = true },
					implementationsCodeLens = { enabled = false },
					referencesCodeLens = { enabled = false },
					inlayHints = { parameterNames = { enabled = "literals" } },
					configuration = {
						updateBuildConfiguration = "interactive",
						maven = { userSettings = vim.env.HOME .. "/.m2/settings.xml" },
						runtimes = {
							{
								name = "JavaSE-21",
								path = "/Library/Java/JavaVirtualMachines/amazon-corretto-21.jdk/Contents/Home",
								default = true,
							},
							{
								name = "JavaSE-17",
								path = "/Library/Java/JavaVirtualMachines/zulu-17.jdk/Contents/Home",
							},
						},
					},
					import = {
						gradle = { enabled = false },
						maven = { enabled = true },
						exclusions = {
							"**/node_modules/**",
							"**/target/**",
							"**/.metadata/**",
							"**/archetype-resources/**",
							"**/META-INF/maven/**",
						},
					},
				},
			},
			init_options = {
				bundles = {},
				extendedClientCapabilities = jdtls.extendedClientCapabilities,
			},
			on_attach = function(client, bufnr)
				-- m2e cannot deserialize the Maven classpath containers it persisted, so on every
				-- start after the initial import a module resolves nothing until it is re-resolved.
				local module = vim.fs.root(bufnr, "pom.xml")
				if module then
					jdtls_watch_classpath(module)
					if not jdtls_refreshed_modules[module] then
						jdtls_refreshed_modules[module] = true
						client:notify("java/projectConfigurationUpdate", { uri = vim.uri_from_bufnr(bufnr) })
					end
				end

				local map = function(keys, func, desc)
					vim.keymap.set("n", keys, func, { buffer = bufnr, desc = "LSP: " .. desc })
				end
				map("<leader>jo", jdtls.organize_imports, "[J]ava [O]rganize imports")
				map("<leader>jb", function()
					jdtls.compile("full")
				end, "[J]ava [B]uild workspace")
				map("<leader>ju", "<cmd>JdtUpdateConfig<cr>", "[J]ava [U]pdate project config")
			end,
		})
	end,
})

-- The line beneath this is called `modeline`. See `:help modeline`
-- vim: ts=2 sts=2 sw=2 et
