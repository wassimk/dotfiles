-- Go to Session: pick an open session, or a project folder to open as a new one
local M = {}

local home = os.getenv('HOME')

-- each root is listed itself, then its folders down to depth
local ROOTS = {
  { path = home .. '/Code', depth = 1 },
  { path = home .. '/Personal', depth = 2 },
}

local function title_case(name)
  local words = {}
  for word in name:gmatch('[^%-_%.%s]+') do
    words[#words + 1] = word:sub(1, 1):upper() .. word:sub(2)
  end
  return table.concat(words, ' ')
end

local function tilde(path)
  if path:sub(1, #home) == home then
    return '~' .. path:sub(#home + 1)
  end
  return path
end

local function folders()
  local dirs = {}
  for _, root in ipairs(ROOTS) do
    dirs[#dirs + 1] = root.path
    local r = rex.exec({
      'find',
      root.path,
      '-mindepth',
      '1',
      '-maxdepth',
      tostring(root.depth),
      '-name',
      '.*',
      '-prune',
      '-o',
      '-type',
      'd',
      '-print',
    }, { timeout = 5 })
    if r and r.stdout then
      for line in r.stdout:gmatch('[^\n]+') do
        dirs[#dirs + 1] = line
      end
    end
  end
  table.sort(dirs)
  return dirs
end

local function sessions()
  local res = rex.call('session.list')
  return (res and res.sessions) or {}
end

local function basename(path)
  return path:match('([^/]+)/*$') or path
end

local function switch_to(id)
  rex.client.queue('session.select', { session_id = id })
end

local function open(label, dir, open_sessions)
  for _, s in ipairs(open_sessions) do
    if s.label == label then
      return switch_to(s.session_id)
    end
  end
  local res, err = rex.call('session.create', {
    label = label,
    initial_windows = {
      {
        layout = {
          block = { flavor = 'com.superlogical.terminal.shell', options = { cwd = dir } },
        },
      },
    },
  })
  if not res then
    rex.log('warn', 'session_picker: could not create ' .. label .. ': ' .. tostring(err))
    return
  end
  switch_to(res.session_id)
end

local function run(ctx)
  local open_sessions = sessions()
  local items, dirs = {}, {}

  for _, s in ipairs(open_sessions) do
    items[#items + 1] = {
      id = 's:' .. s.session_id,
      title = s.label,
      icon = 'terminal',
      detail = s.session_id == ctx.session_id and 'current' or 'open',
    }
  end
  for _, dir in ipairs(folders()) do
    dirs['d:' .. dir] = dir
    items[#items + 1] = {
      id = 'd:' .. dir,
      title = title_case(basename(dir)),
      subtitle = tilde(dir),
      icon = 'folder',
    }
  end

  local choice = rex.ui.pick({
    title = 'Go to Session',
    placeholder = 'Filter sessions and projects',
    items = items,
    allow_other = true,
  })
  if choice == nil then
    return
  end

  if type(choice) == 'table' then
    local label = title_case(choice.text or '')
    if label ~= '' then
      open(label, home, open_sessions)
    end
  elseif choice:sub(1, 2) == 's:' then
    switch_to(choice:sub(3))
  elseif dirs[choice] then
    open(title_case(basename(dirs[choice])), dirs[choice], open_sessions)
  end
end

function M.setup(opts)
  opts = opts or {}
  rex.action({
    name = 'session_picker',
    title = 'Go to Session…',
    category = 'Session',
    run = run,
  })
  if opts.key then
    rex.bind(opts.key, 'session_picker')
  end
end

return M
