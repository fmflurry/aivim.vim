vim9script

# ACP provider catalog matching Golemik's knownAgents:
# claude, opencode, codex, antigravity, vibe, plus optional custom provider.

import './config.vim'

const EXTRA_PATHS = [
  expand('~/.local/bin'),
  '/opt/homebrew/bin',
  '/usr/local/bin',
]

const CATALOG: list<dict<any>> = [
  {
    id: 'claude',
    label: 'Claude Code',
    command: 'claude-agent-acp',
    args: [],
    env: {},
    install: 'npm i -g @agentclientprotocol/claude-agent-acp',
  },
  {
    id: 'opencode',
    label: 'OpenCode',
    command: 'opencode',
    args: ['acp'],
    env: {},
    install: 'npm i -g @opencode/cli',
  },
  {
    id: 'codex',
    label: 'Codex',
    command: 'codex-acp',
    args: [],
    env: {},
    install: 'npm i -g @agentclientprotocol/codex-acp',
  },
  {
    id: 'antigravity',
    label: 'Antigravity',
    command: 'agy',
    args: ['acp', '--process-per-session'],
    env: {NO_BROWSER: 'true'},
    install: 'curl -fsSL https://antigravity.google/cli/install.sh | bash',
  },
  {
    id: 'vibe',
    label: 'Mistral Vibe',
    command: 'vibe-acp',
    args: [],
    env: {},
    install: 'uv tool install mistral-vibe',
  },
]

export def ResolveCommand(cmd: string): string
  if empty(cmd)
    return ''
  endif
  if executable(cmd)
    return exepath(cmd)
  endif
  for dir in EXTRA_PATHS
    var candidate = dir .. '/' .. cmd
    if executable(candidate)
      return candidate
    endif
  endfor
  return ''
enddef

export def List(): list<dict<any>>
  var items: list<dict<any>> = []
  var overrides = config.Get('providers', {})

  for base in CATALOG
    var entry = deepcopy(base)
    if type(overrides) == v:t_dict && has_key(overrides, entry.id) && type(overrides[entry.id]) == v:t_dict
      extend(entry, overrides[entry.id], 'force')
    endif
    entry.resolved = ResolveCommand(entry.command)
    entry.installed = !empty(entry.resolved)
    add(items, entry)
  endfor

  var custom = config.Get('custom_provider', {})
  if type(custom) == v:t_dict && !empty(get(custom, 'command', ''))
    var entry = {
      id: 'custom',
      label: get(custom, 'label', 'Custom (' .. fnamemodify(custom.command, ':t') .. ')'),
      command: custom.command,
      args: get(custom, 'args', []),
      env: get(custom, 'env', {}),
      install: '',
      resolved: ResolveCommand(custom.command),
    }
    entry.installed = !empty(entry.resolved)
    add(items, entry)
  endif

  return items
enddef

export def Get(id: string): dict<any>
  for entry in List()
    if entry.id ==# id
      return entry
    endif
  endfor
  return {}
enddef

export def Default(): dict<any>
  var configured = config.ProviderName()
  if !empty(configured)
    var found = Get(configured)
    if !empty(found)
      return found
    endif
  endif

  var all = List()
  for entry in all
    if entry.installed
      return entry
    endif
  endfor
  return all[0]
enddef

export def BuildEnv(entry: dict<any>): dict<string>
  var env: dict<string> = {}
  var path_parts = split($PATH, ':')
  for dir in EXTRA_PATHS
    if index(path_parts, dir) < 0 && isdirectory(dir)
      add(path_parts, dir)
    endif
  endfor
  env['PATH'] = join(path_parts, ':')
  if has_key(entry, 'env') && type(entry.env) == v:t_dict
    for [k, v] in items(entry.env)
      env[k] = config.Str(v)
    endfor
  endif
  return env
enddef
