vim9script

# Persistent local session history for aivim.vim.
# Stores each chat session as JSON under config.HistoryDir().

import './config.vim'

var id_seq: number = 0

export def NewId(): string
  id_seq += 1
  return strftime('%Y%m%d-%H%M%S') .. '-' .. printf('%04d-%d', rand() % 10000, id_seq)
enddef

def SafeId(id: string): string
  return substitute(id, '[^A-Za-z0-9_-]', '', 'g')
enddef

def SessionPath(id: string): string
  var safe = SafeId(id)
  if empty(safe)
    return ''
  endif
  return config.HistoryDir() .. '/' .. safe .. '.json'
enddef

export def Save(record: dict<any>): bool
  var id = config.Str(get(record, 'id', ''))
  var path = SessionPath(id)
  if empty(path)
    return false
  endif

  var dir = config.HistoryDir()
  if !isdirectory(dir)
    try
      mkdir(dir, 'p')
    catch
      return false
    endtry
  endif

  try
    writefile([json_encode(record)], path)
  catch
    return false
  endtry

  Prune()
  return true
enddef

export def Load(id: string): dict<any>
  var path = SessionPath(id)
  if empty(path) || !filereadable(path)
    return {}
  endif
  try
    var raw = join(readfile(path), "\n")
    var decoded = json_decode(raw)
    if type(decoded) == v:t_dict
      return decoded
    endif
  catch
  endtry
  return {}
enddef

export def Delete(id: string): bool
  var path = SessionPath(id)
  if empty(path) || !filereadable(path)
    return false
  endif
  return delete(path) == 0
enddef

export def List(limit: number = 30): list<dict<any>>
  var dir = config.HistoryDir()
  if !isdirectory(dir)
    return []
  endif
  var files = glob(dir .. '/*.json', true, true)
  var items: list<dict<any>> = []

  for f in files
    try
      var raw = join(readfile(f), "\n")
      var rec = json_decode(raw)
      if type(rec) != v:t_dict || empty(get(rec, 'id', ''))
        continue
      endif
      var entries = get(rec, 'entries', [])
      var user_turns = 0
      if type(entries) == v:t_list
        for e in entries
          if type(e) == v:t_dict && get(e, 'type', '') ==# 'user'
            user_turns += 1
          endif
        endfor
      endif
      add(items, {
        id: config.Str(rec.id),
        title: config.Str(get(rec, 'title', 'Untitled session')),
        provider_id: config.Str(get(rec, 'provider_id', '')),
        provider_label: config.Str(get(rec, 'provider_label', 'ACP')),
        cwd: config.Str(get(rec, 'cwd', '')),
        acp_session_id: config.Str(get(rec, 'acp_session_id', '')),
        created_at: str2nr(string(get(rec, 'created_at', 0))),
        updated_at: str2nr(string(get(rec, 'updated_at', 0))),
        turns: user_turns,
      })
    catch
    endtry
  endfor

  sort(items, (a, b) => {
    if b.updated_at != a.updated_at
      return b.updated_at - a.updated_at
    endif
    return b.id ># a.id ? 1 : (b.id <# a.id ? -1 : 0)
  })

  if limit > 0 && len(items) > limit
    return items[: limit - 1]
  endif
  return items
enddef

def Prune(): void
  var max_keep = config.MaxHistory()
  var all = List(0)
  if len(all) <= max_keep
    return
  endif
  for rec in all[max_keep :]
    Delete(rec.id)
  endfor
enddef

export def FormatRelativeTime(ts: number): string
  if ts <= 0
    return ''
  endif
  var diff = localtime() - ts
  if diff < 60
    return 'just now'
  elseif diff < 3600
    return printf('%dm ago', diff / 60)
  elseif diff < 86400
    return printf('%dh ago', diff / 3600)
  elseif diff < 172800
    return 'yesterday'
  elseif diff < 604800
    return printf('%dd ago', diff / 86400)
  endif
  return strftime('%b %d', ts)
enddef
