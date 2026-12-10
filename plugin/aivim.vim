vim9script

# aivim.vim - Native Vim 9 ACP coding assistant plugin

if exists('g:loaded_aivim')
  finish
endif
g:loaded_aivim = 1

import autoload 'aivim/session.vim'
import autoload 'aivim/providers.vim'

# Default highlight groups (subtle, theme-friendly)
highlight default link AivimBorder FloatBorder
highlight default link AivimInputBorder Statement

def ProviderComplete(arglead: string, _cmdline: string, _cursorpos: number): list<string>
  var ids = map(providers.List(), (_, e) => e.id)
  return filter(ids, (_, id) => stridx(id, arglead) == 0)
enddef

command! -range=0 AiToggle session.Toggle(<count> > 0, <line1>, <line2>)
command! -range=0 -nargs=* AiAsk session.Ask(<q-args>, <count> > 0, <line1>, <line2>)
command! AiMode session.ToggleMode()
command! -nargs=? -complete=customlist,ProviderComplete AiProvider {
  if empty(<q-args>)
    session.PickProvider()
  else
    session.SwitchProvider(<q-args>)
  endif
}
command! AiCancel session.Cancel()
command! AiNew session.NewSession()
command! AiSessions session.PickSession()
command! AiHistory session.PickSession()
command! AiClearContext session.ClearContext()
command! AiToggleActivity session.ToggleActivity()
command! AiActivity session.ToggleActivity()

if !get(g:, 'aivim_no_default_maps', 0)
  nnoremap <silent> <leader>aa <Cmd>AiToggle<CR>
  xnoremap <silent> <leader>aa :AiToggle<CR>
  nnoremap <silent> <leader>am <Cmd>AiMode<CR>
  nnoremap <silent> <leader>ap <Cmd>AiProvider<CR>
  nnoremap <silent> <leader>an <Cmd>AiNew<CR>
  nnoremap <silent> <leader>as <Cmd>AiSessions<CR>
  nnoremap <silent> <leader>at <Cmd>AiToggleActivity<CR>
endif
