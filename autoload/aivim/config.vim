vim9script

# Configuration defaults for aivim.vim

export def Get(name: string, fallback: any): any
  var key = 'aivim_' .. name
  if exists('g:' .. key)
    return g:[key]
  endif
  return fallback
enddef

export def Str(val: any): string
  return type(val) == v:t_string ? val : string(val)
enddef

export def ProviderName(): string
  return Str(Get('provider', ''))
enddef

export def UiMode(): string
  var mode = Str(Get('ui', 'vsplit'))
  if mode !=# 'vsplit' && mode !=# 'popup'
    return 'vsplit'
  endif
  return mode
enddef

export def PermissionsMode(): string
  var mode = Str(Get('permissions', 'auto'))
  if mode !=# 'auto' && mode !=# 'ask'
    return 'auto'
  endif
  return mode
enddef

export def SplitWidth(): number
  var w = str2nr(string(Get('split_width', 0)))
  if w > 0
    return w
  endif
  return max([48, min([76, float2nr(&columns * 0.40)])])
enddef

export def InputHeight(): number
  return max([3, str2nr(string(Get('input_height', 5)))])
enddef

export def MaxFileLines(): number
  return max([50, str2nr(string(Get('max_file_lines', 400)))])
enddef

export def MaxFileBytes(): number
  return max([4096, str2nr(string(Get('max_file_bytes', 32768)))])
enddef

export def ShowActivity(): bool
  return !empty(Get('show_activity', false))
enddef

export def HistoryDir(): string
  var custom = Str(Get('history_dir', ''))
  if !empty(custom)
    return expand(custom)
  endif
  var xdg = empty($XDG_DATA_HOME) ? expand('~/.local/share') : expand($XDG_DATA_HOME)
  return xdg .. '/aivim/sessions'
enddef

export def MaxHistory(): number
  return max([5, str2nr(string(Get('max_history', 50)))])
enddef

export def Debug(): bool
  return !empty(Get('debug', false))
enddef
