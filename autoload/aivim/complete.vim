vim9script

# Native Vim 9 fuzzy completion for @current and @{filename} inside the vsplit input buffer.

import './context.vim'

var active_cwd: string = ''

export def SetCwd(cwd: string): void
  active_cwd = cwd
enddef

export def Trigger(): void
  if mode() !=# 'i'
    return
  endif
  var line = getline('.')
  var col_idx = col('.') - 1
  if col_idx <= 0
    return
  endif
  var before = strpart(line, 0, col_idx)
  var m = matchstrpos(before, '@{\?[^[:space:]@}]*$')
  if m[1] < 0
    return
  endif
  # Ensure @ is at start of line or preceded by whitespace / punctuation
  if m[1] > 0
    var prev = before[m[1] - 1]
    if prev =~# '[A-Za-z0-9_]'
      return
    endif
  endif

  var token = m[0]
  var query = strpart(token, 1)
  var cwd = empty(active_cwd) ? getcwd() : active_cwd
  var items = context.FuzzyCandidates(cwd, query, 25)
  if empty(items)
    return
  endif
  complete(m[1] + 1, items)
enddef
