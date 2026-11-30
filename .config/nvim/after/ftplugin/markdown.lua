-- Markdown configuration

-------------------------------------------------------------------------------
-- Keymaps
-------------------------------------------------------------------------------

-- Open current file in mark
vim.keymap.set('n', '<leader>o', ':silent! !mark %<CR>:redraw!<CR>', {buffer = true, silent = true, desc = "Mark file"})

-- Visual mode list formatting. The marker goes after any blockquote leader.
local after_quote = [[:s/^\(\s*>[> \t]*\)\?/\1]]
vim.keymap.set('v', '-', after_quote .. '- /<CR>:noh<CR>', {buffer = true, desc = "Add bullet points"})
vim.keymap.set('v', '*', after_quote .. '* /<CR>:noh<CR>', {buffer = true, desc = "Add asterisk bullets"})
vim.keymap.set('v', '#', after_quote .. '1. /<CR>:noh<CR>', {buffer = true, desc = "Add numbered list"})
vim.keymap.set('v', '>', ':s/^/> /<CR>:noh<CR>', {buffer = true, desc = "Add blockquote"})

-- Strip one blockquote level if any selected line has one; otherwise dedent.
local function unquote_visual()
  local s, e = vim.fn.line('v'), vim.fn.line('.')
  if s > e then s, e = e, s end
  local quoted = false
  for lnum = s, e do
    if vim.fn.getline(lnum):match('^>') then quoted = true break end
  end
  vim.cmd('normal! \27')
  if quoted then
    for lnum = s, e do
      vim.fn.setline(lnum, (vim.fn.getline(lnum):gsub('^> ?', '', 1)))
    end
  else
    vim.cmd(s .. ',' .. e .. '<')
  end
end
vim.keymap.set('x', '<', unquote_visual, {buffer = true, desc = "Remove blockquote"})

-- Align GitHub-Flavored Markdown tables with Space-|
-- https://www.statusok.com/align-markdown-tables-vim
vim.keymap.set('v', '<Leader>\\', ':EasyAlign*<Bar><CR>', {buffer = true, desc = "Align markdown table"})

-- Use K on top of a word to look it up in Dictionary.app
vim.keymap.set('n', 'K', ':silent !open dict://<cword><CR><CR>', {buffer = true, silent = true, desc = "Look up in dictionary"})

-------------------------------------------------------------------------------
-- Folding
-------------------------------------------------------------------------------

local function markdown_fold_expr()
  local line = vim.fn.getline(vim.v.lnum)
  local next_line = vim.fn.getline(vim.v.lnum + 1)

  -- ATX-style headers (# Header)
  local level = line:match('^(#+)%s')
  if level then
    return '>' .. #level
  end

  -- Setext-style headers (underlined with = or -)
  if next_line:match('^=+%s*$') then
    return '>1'
  elseif next_line:match('^%-+%s*$') then
    return '>2'
  end

  return '='
end

_G.markdown_fold_expr = markdown_fold_expr

vim.opt_local.foldexpr = 'v:lua.markdown_fold_expr()'
vim.opt_local.foldmethod = 'expr'

-------------------------------------------------------------------------------
-- Bullet cycling: paragraph ↔ bullet ↔ sub-bullet
--
-- Tab on a plain line adds a bullet (matching nearby style).
-- Tab on a bullet or indented line indents.
-- S-Tab on an indented bullet/line dedents.
-- S-Tab on a top-level bullet removes it.
--
-- A blockquote leader ("> ", "> > ", ">") is invisible to all of it: the
-- helpers work on the body after the leader and write the leader back.
-------------------------------------------------------------------------------

local split_quote = require('config.blockquote').split

local function get_body(lnum)
  local _, body = split_quote(vim.fn.getline(lnum))
  return body
end

local function set_body(lnum, body)
  local prefix = split_quote(vim.fn.getline(lnum))
  vim.fn.setline(lnum, prefix .. body)
end

local function heading_level(line)
  local hashes = line:match('^(#+)%s')
  return hashes and #hashes or nil
end

local function is_bullet(line)
  return line:match('^%s*[%-*+]%s') or line:match('^%s*%d+%.%s')
end

local function is_top_level_bullet(line)
  return line:match('^[%-*+]%s') or line:match('^%d+%.%s')
end

local function has_leading_whitespace(line)
  return line:match('^%s+') ~= nil
end

-- Scans nearest above, then below for a bullet to match.
-- Falls back to the most common style in the buffer, or "- ".
local function detect_bullet_style(lnum)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  for i, l in ipairs(lines) do
    local _, body = split_quote(l)
    lines[i] = body
  end

  for i = lnum - 1, 1, -1 do
    local num = lines[i]:match('^(%d+)%.%s')
    if num then return tostring(tonumber(num) + 1) .. '. ' end
    local char = lines[i]:match('^%s*([%-*+])%s')
    if char then return char .. ' ' end
  end

  for i = lnum + 1, #lines do
    local num = lines[i]:match('^(%d+)%.%s')
    if num then return tostring(math.max(1, tonumber(num) - 1)) .. '. ' end
    local char = lines[i]:match('^%s*([%-*+])%s')
    if char then return char .. ' ' end
  end

  local counts = { ['-'] = 0, ['*'] = 0, ['+'] = 0 }
  for _, l in ipairs(lines) do
    local char = l:match('^%s*([%-*+])%s')
    if char then counts[char] = counts[char] + 1 end
  end
  local best, best_count = '-', 0
  for char, count in pairs(counts) do
    if count > best_count then
      best, best_count = char, count
    end
  end
  return best .. ' '
end

local function indent_unit()
  return vim.bo.expandtab and string.rep(' ', vim.bo.shiftwidth) or '\t'
end

local function indent_line_text(lnum)
  set_body(lnum, indent_unit() .. get_body(lnum))
end

local function dedent_line_text(lnum)
  local body = get_body(lnum)
  local stripped = (body:gsub('^' .. indent_unit(), '', 1))
  if stripped == body then stripped = (body:gsub('^%s+', '', 1)) end
  set_body(lnum, stripped)
end

local function remove_bullet_prefix(lnum)
  local body = get_body(lnum)
  local stripped = (body:gsub('^(%s*)[%-*+]%s', '%1', 1))
  stripped = (stripped:gsub('^(%s*)%d+%.%s', '%1', 1))
  set_body(lnum, stripped)
end

-- When a line is rewritten (bullet added, indented, dedented, etc.) the
-- cursor stays at its old byte column, which puts it in the wrong place
-- relative to the text. Capture the cursor before the rewrite (setline
-- auto-clamps to the new line length, losing info) and shift by the delta.
local function capture_cursor(lnum)
  local cursor = vim.api.nvim_win_get_cursor(0)
  return cursor[1] == lnum and cursor[2] or nil
end

local function adjust_cursor(lnum, original_col, delta)
  if original_col == nil or delta == 0 then return end
  local line_len = #vim.fn.getline(lnum)
  local mode = vim.api.nvim_get_mode().mode
  local max_col = vim.startswith(mode, 'i') and line_len or math.max(0, line_len - 1)
  local new_col = math.max(0, math.min(original_col + delta, max_col))
  vim.api.nvim_win_set_cursor(0, { lnum, new_col })
end

local function tab_line(lnum)
  local old_len = #vim.fn.getline(lnum)
  local original_col = capture_cursor(lnum)
  local body = get_body(lnum)
  local level = heading_level(body)
  if level then
    if level < 6 then set_body(lnum, '#' .. body) end
  elseif is_bullet(body) or has_leading_whitespace(body) then
    indent_line_text(lnum)
  else
    set_body(lnum, detect_bullet_style(lnum) .. body)
  end
  adjust_cursor(lnum, original_col, #vim.fn.getline(lnum) - old_len)
end

local function stab_line(lnum)
  local old_len = #vim.fn.getline(lnum)
  local original_col = capture_cursor(lnum)
  local body = get_body(lnum)
  local level = heading_level(body)
  if level then
    if level > 1 then set_body(lnum, body:sub(2)) end
  elseif is_top_level_bullet(body) then
    remove_bullet_prefix(lnum)
  elseif is_bullet(body) or has_leading_whitespace(body) then
    dedent_line_text(lnum)
  end
  adjust_cursor(lnum, original_col, #vim.fn.getline(lnum) - old_len)
end

local function md_tab()
  tab_line(vim.fn.line('.'))
end

local function md_stab()
  stab_line(vim.fn.line('.'))
end

local function for_visual_range(fn, saturated_at)
  local s, e = vim.fn.line('v'), vim.fn.line('.')
  if s > e then s, e = e, s end
  vim.cmd('normal! \27')

  local levels, has_heading, saturated = {}, false, false
  for lnum = s, e do
    local level = heading_level(get_body(lnum))
    levels[lnum] = level
    if level then
      has_heading = true
      if level == saturated_at then saturated = true end
    end
  end

  if not (has_heading and saturated) then
    for lnum = s, e do
      if not has_heading or levels[lnum] then fn(lnum) end
    end
  end

  vim.cmd('normal! gv')
end

local function md_tab_visual() for_visual_range(tab_line, 6) end
local function md_stab_visual() for_visual_range(stab_line, 1) end

local function with_cmp(cmp_action, fallback)
  return function()
    local ok, cmp = pcall(require, 'cmp')
    if ok and cmp.visible() then
      cmp_action(cmp)
      return
    end
    fallback()
  end
end

vim.keymap.set('n', '<Tab>', md_tab, { buffer = true, silent = true, desc = "Bullet cycle forward" })
vim.keymap.set('n', '<S-Tab>', md_stab, { buffer = true, silent = true, desc = "Bullet cycle backward" })
vim.keymap.set('x', '<Tab>', md_tab_visual, { buffer = true, silent = true, desc = "Bullet cycle forward" })
vim.keymap.set('x', '<S-Tab>', md_stab_visual, { buffer = true, silent = true, desc = "Bullet cycle backward" })
vim.keymap.set('i', '<Tab>', with_cmp(function(cmp) cmp.select_next_item({ behavior = cmp.SelectBehavior.Insert }) end, md_tab), { buffer = true, silent = true, desc = "Bullet cycle forward" })
vim.keymap.set('i', '<S-Tab>', with_cmp(function(cmp) cmp.select_prev_item({ behavior = cmp.SelectBehavior.Insert }) end, md_stab), { buffer = true, silent = true, desc = "Bullet cycle backward" })

-------------------------------------------------------------------------------
-- Enter: list and blockquote continuation (lua/config/lists.lua)
--
-- The <Plug> is an expr mapping that returns keys, so the split dot-repeats.
-- <C-]> expands a pending abbreviation first, as Vim's own <CR> would. `o`
-- skips it: native `o` does not expand the word at the end of the line.
-------------------------------------------------------------------------------

local lists = require('config.lists')

vim.keymap.set('i', '<Plug>(config-lists-newline)', function()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local sts = vim.bo.softtabstop
  if sts < 0 then sts = vim.bo.shiftwidth end
  return lists.newline_keys(vim.api.nvim_get_current_line(), col,
    { indent_unit = indent_unit(), softtabstop = sts, tabstop = vim.bo.tabstop })
end, { expr = true, replace_keycodes = true, desc = "Continue list or quote" })
vim.keymap.set('i', '<CR>', '<C-]><Plug>(config-lists-newline)', { buffer = true, remap = true, desc = "Continue list or quote" })
vim.keymap.set('i', '<C-CR>', '<CR>', { buffer = true, desc = "Newline without a bullet" })
vim.keymap.set('n', 'o', 'A<Plug>(config-lists-newline)', { buffer = true, remap = true, desc = "New list item or quote line below" })

-- Toggle the checkbox of this item or its parent, or every checkbox in the
-- selection (lua/config/lists.lua). g@ with 'operatorfunc' makes the toggle
-- repeat with `.`. Without a target the mapping does nothing (in visual
-- mode it only ends the selection), so the previous `.` command survives.
local function toggle_checkbox_keys(first, last, keys, fallback)
  if #lists.checkbox_rows(first, last) == 0 then return fallback end
  vim.go.operatorfunc = "v:lua.require'config.lists'.toggle_checkbox_operator"
  return keys
end
vim.keymap.set('n', '<Plug>(config-lists-toggle-checkbox)', function()
  return toggle_checkbox_keys(vim.fn.line('.'), vim.fn.line('.'), 'g@l', '')
end, { expr = true, desc = "Toggle checkbox" })
vim.keymap.set('x', '<Plug>(config-lists-toggle-checkbox)', function()
  return toggle_checkbox_keys(vim.fn.line('v'), vim.fn.line('.'), 'g@', '<Esc>')
end, { expr = true, desc = "Toggle checkboxes" })
vim.keymap.set('n', '<leader>x', '<Plug>(config-lists-toggle-checkbox)', { buffer = true, remap = true, desc = "Toggle checkbox" })
vim.keymap.set('x', '<leader>x', '<Plug>(config-lists-toggle-checkbox)', { buffer = true, remap = true, desc = "Toggle checkboxes" })

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------

vim.opt_local.conceallevel = 0
vim.opt_local.autoindent = true -- the <CR> key strings depend on it
vim.opt_local.tabstop = 4
vim.opt_local.shiftwidth = 4
vim.opt_local.linebreak = true
vim.opt_local.foldenable = true
vim.opt_local.spell = true
