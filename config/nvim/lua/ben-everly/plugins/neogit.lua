return {
	"NeogitOrg/neogit",
	dependencies = {
		"nvim-lua/plenary.nvim",
		"sindrets/diffview.nvim",
		"nvim-telescope/telescope.nvim",
	},
	config = function()
		require("neogit").setup({ kind = "auto", graph_style = "unicode" })

		-- Neogit shares one status instance per repo but only treats its buffer
		-- as open when it's in the original window of the current tab. Opening
		-- it any other time (another tab, after a split or <C-w>T) orphans the
		-- existing buffer, whose mappings then error once either one is closed.
		-- Focus the existing buffer wherever it is instead.
		local Status = require("neogit.buffers.status")
		local open = Status.open
		function Status:open(kind)
			local buf = self.buffer
			if buf and vim.api.nvim_buf_is_valid(buf.handle) then
				local win = vim.fn.win_findbuf(buf.handle)[1]
				if win then
					buf.win_handle = win
					vim.api.nvim_set_current_win(win)
					return self
				end
			end
			return open(self, kind)
		end

		-- The status buffer is wiped when it's left without Neogit's own close
		-- (e.g. :q, :e, <C-o>), but the instance keeps the dead handle and any
		-- in-flight refresh then errors trying to redraw it.
		local redraw = Status.redraw
		function Status:redraw(...)
			if self.buffer and not vim.api.nvim_buf_is_valid(self.buffer.handle) then
				self.buffer = nil
				return
			end
			return redraw(self, ...)
		end

		-- Gitsigns only attaches to revision buffers named in its own format;
		-- under that name it shows the commit's changes vs its parent.
		local jump = require("neogit.lib.jump")
		local goto_file_in_commit_at = jump.goto_file_in_commit_at
		function jump.goto_file_in_commit_at(commit, path, ...)
			-- Deleted lines open the parent commit, whose signs would show an
			-- unrelated earlier change.
			-- Not current_oid(): it checks a saved window handle, which <C-w>T changes.
			local view = require("neogit.buffers.commit_view").instance
			local viewed = view
				and view.buffer
				and view.buffer.handle == vim.api.nvim_get_current_buf()
				and view.commit_info.oid
			goto_file_in_commit_at(commit, path, ...)
			local old_name = vim.api.nvim_buf_get_name(0)
			if commit ~= viewed or not old_name:find("^neogit://") then
				return
			end
			local root = require("neogit.lib.git").repo.worktree_root
			local gitdir = vim.trim(vim.fn.system({ "git", "-C", root, "rev-parse", "--absolute-git-dir" }))
			if vim.v.shell_error ~= 0 then
				return
			end
			local name = ("gitsigns://%s//%s:%s"):format(gitdir, commit, path)
			-- Renaming leaves the old name behind as an unlisted buffer and makes it
			-- the alternate file.
			local alt = vim.fn.bufnr("#")
			if pcall(vim.api.nvim_buf_set_name, 0, name) then
				for _, b in ipairs(vim.api.nvim_list_bufs()) do
					if vim.api.nvim_buf_get_name(b) == old_name then
						vim.api.nvim_buf_delete(b, { force = true })
					end
				end
				if vim.api.nvim_buf_is_valid(alt) then
					vim.fn.setreg("#", alt)
				end
			end
		end

		vim.keymap.set("n", "<leader>gs", require("neogit").open, { desc = "Git: status" })
	end,
}
