vim9script

# Automated Vim 9 test suite for aivim.vim

var root = fnamemodify(expand('<sfile>:p:h:h'), ':p')
execute 'set runtimepath^=' .. fnameescape(root)

var failures: list<string> = []

def Assert(cond: bool, msg: string): void
  if !cond
    add(failures, 'FAIL: ' .. msg)
  endif
enddef

# Configure custom mock ACP provider
g:aivim_custom_provider = {
  label: 'FakeACP',
  command: 'python3',
  args: [root .. '/test/fake_acp.py'],
}
g:aivim_provider = 'custom'
g:aivim_permissions = 'auto'

execute 'source ' .. fnameescape(root .. '/plugin/aivim.vim')

import autoload 'aivim/providers.vim'
import autoload 'aivim/context.vim'
import autoload 'aivim/session.vim'
import autoload 'aivim/ui.vim'

# 1. Providers catalog check
var list = providers.List()
var ids = map(copy(list), (_, e) => e.id)
for expected in ['claude', 'opencode', 'codex', 'antigravity', 'vibe', 'custom']
  Assert(index(ids, expected) >= 0, 'provider present: ' .. expected)
endfor

# 2. Context selection + @current + @{file} + fuzzy match
execute 'edit ' .. fnameescape(root .. '/plugin/aivim.vim')
var src_buf = bufnr('%')
var sel = context.CaptureSelection(src_buf, 1, 5)
Assert(sel.line_count == 5, 'selection captured 5 lines')
Assert(sel.relpath =~# 'plugin/aivim.vim$', 'selection relpath ends with plugin/aivim.vim')

var cands = context.FuzzyCandidates(root, 'acp', 10)
Assert(!empty(cands), 'fuzzy candidates non-empty for "acp"')
var has_acp = !empty(filter(copy(cands), (_, c) => c.word =~# 'acp\.vim'))
Assert(has_acp, 'fuzzy match finds acp.vim')

var cands_empty = context.FuzzyCandidates(root, '', 10)
Assert(cands_empty[0].word ==# '@current', '@current is first candidate')

var built = context.BuildPrompt('Explique @current et @{autoload/aivim/config.vim}', sel, src_buf, root)
Assert(built.prompt =~# 'Selected code', 'prompt includes selected code')
Assert(built.prompt =~# 'Current file (@current:', 'prompt includes @current')
Assert(built.prompt =~# 'File (autoload/aivim/config.vim)', 'prompt includes @{autoload/aivim/config.vim}')

# 3. End-to-end ACP streaming + auto-permission + dual UI (vsplit -> popup)
session.Ask('Explique @current', true, 1, 4)

var deadline = reltime()
var done = false
while reltimefloat(reltime(deadline)) < 5.0
  sleep 50m
  var chat_text = join(getbufline(ui.ChatBuf(), 1, '$'), "\n")
  if chat_text =~# 'OK(opt-always):'
    done = true
    break
  endif
endwhile
var final_chat = join(getbufline(ui.ChatBuf(), 1, '$'), "\n")
Assert(done, 'ACP streaming response received with auto-approved permission (got: ' .. substitute(final_chat, "\n", ' | ', 'g') .. ')')

# 3b. Activity (tool calls & thoughts) is hidden by default and toggleable
Assert(!ui.ShowActivity(), 'activity is hidden by default')
Assert(final_chat =~# '2 tool calls', 'collapsed summary shows 2 tool calls')
Assert(final_chat =~# 'thinking', 'collapsed summary mentions thinking')
Assert(final_chat !~# 'Checking files and references', 'thought text is hidden when collapsed')
Assert(final_chat !~# 'rg -n', 'tool call detail is hidden when collapsed')

session.ToggleActivity()
Assert(ui.ShowActivity(), 'activity toggled to shown')
var expanded_chat = join(getbufline(ui.ChatBuf(), 1, '$'), "\n")
Assert(expanded_chat =~# '💭 Checking files and references', 'thought text shown with emoji when expanded')
Assert(expanded_chat =~# '📄 File plugin/aivim.vim', 'file read tool shown with file emoji when expanded')
Assert(expanded_chat =~# '🔎 rg -n', 'search tool shown with search emoji when expanded')

session.ToggleActivity()
Assert(!ui.ShowActivity(), 'activity toggled back to hidden')
var collapsed_again = join(getbufline(ui.ChatBuf(), 1, '$'), "\n")
Assert(collapsed_again !~# 'Checking files and references', 'thought text hidden again after second toggle')
Assert(collapsed_again =~# '2 tool calls', 'collapsed summary restored after second toggle')

# 4. Toggle UI vsplit -> popup -> vsplit
Assert(ui.Mode() ==# 'vsplit', 'initial UI mode is vsplit')
session.ToggleMode()
Assert(ui.Mode() ==# 'popup', 'toggled UI mode to popup')
Assert(ui.IsOpen(), 'popup UI is open')
session.ToggleMode()
Assert(ui.Mode() ==# 'vsplit', 'toggled UI mode back to vsplit')
ui.Close()

# Cleanup
var c = session.GetClient()
if c != null_object
  c.Stop()
endif

if !empty(failures)
  for f in failures
    echomsg f
  endfor
  cquit 1
else
  echomsg 'ALL_TESTS_PASSED'
  quitall!
endif
