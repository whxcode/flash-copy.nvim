local M = {}

local defaults = {
  alphabet = "asdfghjklqwertyuiopzxcvbnm",
  keymaps = {
    word = { lhs = "f", mode = "n", desc = "Copy word by character query" },
    range = { lhs = "F", mode = "n", desc = "Copy range by character queries" },
  },
}

local namespace = vim.api.nvim_create_namespace("flash_copy")
local options = vim.deepcopy(defaults)

local function make_label(index, width)
  local alphabet = options.alphabet
  local base = #alphabet
  local chars = {}
  for position = width, 1, -1 do
    local digit = (index % base) + 1
    chars[position] = alphabet:sub(digit, digit)
    index = math.floor(index / base)
  end
  return table.concat(chars)
end

local function add_labels(items)
  local width = 1
  local capacity = #options.alphabet
  while capacity < #items do
    width = width + 1
    capacity = capacity * #options.alphabet
  end
  for index, item in ipairs(items) do
    item.label = make_label(index - 1, width)
  end
end

local function get_tokens(buf, first_line, last_line)
  local tokens = {}
  local lines = vim.api.nvim_buf_get_lines(buf, first_line - 1, last_line, false)

  for offset, line in ipairs(lines) do
    local start_col = 1
    while true do
      local first, last = line:find("%S+", start_col)
      if not first then
        break
      end
      tokens[#tokens + 1] = {
        row = first_line + offset - 2,
        col = first - 1,
        end_col = last,
        text = line:sub(first, last),
      }
      start_col = last + 1
    end
  end

  add_labels(tokens)
  return tokens
end

local function clear_labels(buf)
  vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  vim.api.nvim_echo({}, false, {})
end

local render_anchor

local function select_labeled_match(buf, matches, prompt, anchor)
  add_labels(matches)
  local prefix = ""

  local function show_labels()
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    if anchor then
      render_anchor(buf, anchor)
    end
    for _, match in ipairs(matches) do
      if match.label:sub(1, #prefix) == prefix then
        if match.token then
          vim.api.nvim_buf_set_extmark(buf, namespace, match.row, match.col, {
            end_row = match.row,
            end_col = match.end_col,
            hl_group = "IncSearch",
            priority = 199,
          })
        end
        local remaining = match.label:sub(#prefix + 1)
        local same_position = anchor and match.row == anchor.row and match.col == anchor.col
        local virtual_text = same_position
          and { { "◆", "DiagnosticError" }, { remaining, "IncSearch" } }
          or { { remaining, "IncSearch" } }
        vim.api.nvim_buf_set_extmark(buf, namespace, match.row, match.col, {
          virt_text = virtual_text,
          virt_text_pos = "overlay",
          hl_mode = "combine",
          priority = 202,
        })
      end
    end
    vim.api.nvim_echo({ { prompt .. "  " .. prefix, "ModeMsg" } }, false, {})
    vim.cmd("redraw")
  end

  show_labels()
  while true do
    local key = vim.fn.getcharstr()
    local key_name = vim.fn.keytrans(key)

    if key_name == "<Esc>" or key_name == "<C-c>" then
      return nil
    elseif key_name == "<BS>" or key_name == "<Del>" then
      prefix = prefix:sub(1, -2)
      show_labels()
    else
      local typed = key:lower()
      if #typed == 1 and options.alphabet:find(typed, 1, true) then
        local next_prefix = prefix .. typed
        local match_index
        local match_count = 0
        for index, match in ipairs(matches) do
          if match.label:sub(1, #next_prefix) == next_prefix then
            match_index = index
            match_count = match_count + 1
          end
        end

        if match_count > 0 then
          prefix = next_prefix
          if match_count == 1 and matches[match_index].label == prefix then
            return match_index
          end
          show_labels()
        end
      end
    end
  end
end

local function copy_text(text)
  local ok, err = pcall(vim.fn.setreg, "+", text)
  if ok then
    vim.fn.setreg('"', text)
    vim.notify("Copied: " .. text, vim.log.levels.INFO)
  else
    vim.notify("Clipboard copy failed: " .. tostring(err), vim.log.levels.ERROR)
  end
end

local function visible_buffer()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  return buf, vim.fn.line("w0", win), vim.fn.line("w$", win)
end

local function find_word_matches(tokens, query)
  local matches = {}
  for _, token in ipairs(tokens) do
    local first = token.text:find(query, 1, true)
    if first then
      matches[#matches + 1] = {
        token = token,
        row = token.row,
        col = token.col + first - 1,
        end_col = token.col + first - 1 + #query,
      }
    end
  end
  return matches
end

local function copy_word()
  local buf, first_line, last_line = visible_buffer()
  local tokens = get_tokens(buf, first_line, last_line)
  if #tokens == 0 then
    vim.notify("No words in the visible buffer", vim.log.levels.INFO)
    return
  end

  while true do
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    vim.api.nvim_echo({ { "Copy word · type a character · Esc cancels", "ModeMsg" } }, false, {})
    vim.cmd("redraw")
    local key = vim.fn.getcharstr()
    local key_name = vim.fn.keytrans(key)
    if key_name == "<Esc>" or key_name == "<C-c>" then
      clear_labels(buf)
      return
    elseif key_name ~= "<BS>" and key_name ~= "<Del>" and not key_name:match("^<.*>$") then
      local matches = find_word_matches(tokens, key)
      if #matches == 1 then
        clear_labels(buf)
        copy_text(matches[1].token.text)
        return
      elseif #matches > 1 then
        local match_index = select_labeled_match(buf, matches,
          string.format("'%s' occurs in %d words · choose label · Esc cancels", key, #matches))
        clear_labels(buf)
        if match_index then
          copy_text(matches[match_index].token.text)
        end
        return
      end
      vim.api.nvim_echo({ { string.format("No visible word contains '%s' · try another character · Esc cancels", key), "WarningMsg" } }, false, {})
      vim.cmd("redraw")
    end
  end
end

local function find_char_matches(buf, first_line, last_line, query)
  local matches = {}
  local lines = vim.api.nvim_buf_get_lines(buf, first_line - 1, last_line, false)
  for offset, line in ipairs(lines) do
    local from = 1
    while true do
      local first, last = line:find(query, from, true)
      if not first then
        break
      end
      matches[#matches + 1] = {
        row = first_line + offset - 2,
        col = first - 1,
        end_col = last,
      }
      from = first + 1
    end
  end
  return matches
end

render_anchor = function(buf, anchor)
  vim.api.nvim_buf_set_extmark(buf, namespace, anchor.row, anchor.col, {
    end_row = anchor.row,
    end_col = anchor.highlight_end_col,
    hl_group = "Visual",
    priority = 199,
  })
end

local function render_end_matches(buf, anchor, matches, prefix, prompt)
  vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  render_anchor(buf, anchor)

  local marker_has_label = false
  for _, match in ipairs(matches) do
    if match.label:sub(1, #prefix) == prefix then
      local remaining = match.label:sub(#prefix + 1)
      local same_position = match.row == anchor.row and match.col == anchor.col
      local virtual_text
      if same_position then
        marker_has_label = true
        virtual_text = { { "◆", "DiagnosticError" }, { remaining, "IncSearch" } }
      else
        virtual_text = { { remaining, "IncSearch" } }
      end
      vim.api.nvim_buf_set_extmark(buf, namespace, match.row, match.col, {
        virt_text = virtual_text,
        virt_text_pos = "overlay",
        hl_mode = "combine",
        priority = 202,
      })
    end
  end

  if not marker_has_label then
    vim.api.nvim_buf_set_extmark(buf, namespace, anchor.row, anchor.col, {
      virt_text = { { "◆", "DiagnosticError" } },
      virt_text_pos = "overlay",
      hl_mode = "combine",
      priority = 203,
    })
  end
  vim.api.nvim_echo({ { prompt .. "  " .. prefix, "ModeMsg" } }, false, {})
  vim.cmd("redraw")
end

local function position_before(left, right)
  return left.row < right.row or (left.row == right.row and left.col < right.col)
end

local function copy_range(buf, start, finish)
  local first, last = start, finish
  if position_before(last, first) then
    first, last = last, first
  end
  local lines = vim.api.nvim_buf_get_text(buf, first.row, first.col, last.row, last.end_col, {})
  copy_text(table.concat(lines, "\n"))
end

local function copy_range_by_start_and_char()
  local buf, first_line, last_line = visible_buffer()
  local tokens = get_tokens(buf, first_line, last_line)
  if #tokens == 0 then
    vim.notify("No words in the visible buffer", vim.log.levels.INFO)
    return
  end

  while true do
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    vim.api.nvim_echo({ { "Range copy · type a start character · Esc cancels", "ModeMsg" } }, false, {})
    vim.cmd("redraw")
    local key = vim.fn.getcharstr()
    local key_name = vim.fn.keytrans(key)
    if key_name == "<Esc>" or key_name == "<C-c>" then
      clear_labels(buf)
      return
    elseif key_name ~= "<BS>" and key_name ~= "<Del>" and not key_name:match("^<.*>$") then
      local starts = find_char_matches(buf, first_line, last_line, key)
      local start_match
      if #starts == 1 then
        start_match = starts[1]
      elseif #starts > 1 then
        local index = select_labeled_match(buf, starts,
          string.format("Start '%s' appears %d times · choose label · Esc cancels", key, #starts))
        if not index then
          clear_labels(buf)
          return
        end
        start_match = index and starts[index] or nil
      end

      if start_match then
        local anchor = {
          row = start_match.row,
          col = start_match.col,
          end_col = start_match.end_col,
          highlight_end_col = start_match.end_col,
        }

        while true do
          render_end_matches(buf, anchor, {}, "", "Range copy · type an end character · Esc cancels")
          local end_key = vim.fn.getcharstr()
          local end_key_name = vim.fn.keytrans(end_key)
          if end_key_name == "<Esc>" or end_key_name == "<C-c>" then
            clear_labels(buf)
            return
          elseif end_key_name ~= "<BS>" and end_key_name ~= "<Del>" and not end_key_name:match("^<.*>$") then
            local finishes = find_char_matches(buf, first_line, last_line, end_key)
            local finish
            if #finishes == 1 then
              finish = finishes[1]
            elseif #finishes > 1 then
              local index = select_labeled_match(buf, finishes,
                string.format("End '%s' appears %d times · choose label · Esc cancels", end_key, #finishes), anchor)
              finish = index and finishes[index] or nil
            end

            if finish then
              clear_labels(buf)
              copy_range(buf, anchor, finish)
              return
            end
            vim.api.nvim_echo({ { string.format("No visible match for '%s' · try another character · Esc cancels", end_key), "WarningMsg" } }, false, {})
            vim.cmd("redraw")
          end
        end
      end
      vim.api.nvim_echo({ { string.format("No visible match for '%s' · try another character · Esc cancels", key), "WarningMsg" } }, false, {})
      vim.cmd("redraw")
    end
  end
end

function M.setup(user_options)
  options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), user_options or {})

  local actions = {
    word = copy_word,
    range = copy_range_by_start_and_char,
  }
  for name, action in pairs(actions) do
    local mapping = options.keymaps[name]
    if mapping and mapping ~= false then
      vim.keymap.set(mapping.mode or "n", mapping.lhs, action, {
        desc = mapping.desc or defaults.keymaps[name].desc,
      })
    end
  end

  return M
end

return M
