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
var tmp_history_dir = tempname() .. '_aivim_history'
g:aivim_history_dir = tmp_history_dir

execute 'source ' .. fnameescape(root .. '/plugin/aivim.vim')

import autoload 'aivim/providers.vim'
import autoload 'aivim/context.vim'
import autoload 'aivim/session.vim'
import autoload 'aivim/ui.vim'
import autoload 'aivim/markdown.vim'
import autoload 'aivim/history.vim'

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

# 5. Markdown interpreter & Vim 9 text properties
var md_sample = join([
  '# Main Title',
  '## Section `code`',
  'This has **bold**, *italic*, `inline_code`, and snake_case_var intact.',
  'Visit [Vim](https://www.vim.org) for docs.',
  '- [x] Done task',
  '- [ ] Pending task',
  '- Bullet item',
  '  - Nested item',
  '> Quoted **note**',
  '---',
  '```python',
  'def hello():',
  '    return "hi"',
  '```',
  '| Name | Status |',
  '| --- | --- |',
  '| **aivim** | `ok` |',
], "\n")

var rendered = markdown.Render(md_sample, 64)
var rtext = join(rendered.lines, "\n")
Assert(rtext !~# '^# Main Title', 'H1 strips raw # marker')
Assert(rtext =~# 'Main Title', 'H1 keeps title text')
Assert(rtext =~# '▎ Section code', 'H2 strips ## and inline backticks')
Assert(rtext =~# 'This has bold, italic, inline_code, and snake_case_var intact\.', 'inline bold/italic/code stripped and snake_case preserved')
Assert(rtext =~# 'Vim (https://www\.vim\.org)', 'link rendered cleanly')
Assert(rtext =~# '☑ Done task', 'checked task rendered with ☑')
Assert(rtext =~# '☐ Pending task', 'unchecked task rendered with ☐')
Assert(rtext =~# '• Bullet item', 'top-level bullet rendered with •')
Assert(rtext =~# '  ◦ Nested item', 'nested bullet rendered with ◦')
Assert(rtext =~# '│ Quoted note', 'blockquote rendered with │ and bold stripped')
Assert(rtext =~# '╭─ python', 'code fence header rendered with language')
Assert(rtext =~# '│ def hello():', 'code block body rendered with gutter')
Assert(rtext =~# '┌───────┬────────┐', 'markdown table rendered with Unicode box borders')
Assert(rtext =~# '│ aivim │ ok     │', 'table cell inline markdown stripped and padded')

var prop_types = map(copy(rendered.props), (_, p) => p.type)
for expected_prop in ['aivim_md_h1', 'aivim_md_bold', 'aivim_md_italic', 'aivim_md_code', 'aivim_md_code_fence', 'aivim_md_table_header', 'aivim_md_link_text']
  Assert(index(prop_types, expected_prop) >= 0, 'text property attached: ' .. expected_prop)
endfor

# Multibyte UTF-8 regression: inline spans after →, –, and accented chars must not shift or duplicate chars
var mb_line1 = '1. `48435930f` → `3b3e41bb` (`refactor(api): remove HTTP rate limiting`)'
var mb_p1 = markdown.ParseInline(mb_line1)
Assert(mb_p1.text ==# '1. 48435930f → 3b3e41bb (refactor(api): remove HTTP rate limiting)', 'multibyte → preserves inline code spans: got ' .. mb_p1.text)
Assert(len(mb_p1.spans) == 3, 'multibyte → produces 3 code spans')
Assert(strpart(mb_p1.text, mb_p1.spans[1].col - 1, mb_p1.spans[1].len) ==# '3b3e41bb', 'second code span aligns to exact bytes after →')
Assert(strpart(mb_p1.text, mb_p1.spans[2].col - 1, mb_p1.spans[2].len) ==# 'refactor(api): remove HTTP rate limiting', 'third code span aligns to exact bytes after →')

var mb_line2 = 'Dec 9–10 refactors. Rebased `refactor/api` onto `origin/main` with **bold** and [README.md](https://example.com/README.md).'
var mb_p2 = markdown.ParseInline(mb_line2)
Assert(mb_p2.text ==# 'Dec 9–10 refactors. Rebased refactor/api onto origin/main with bold and README.md (https://example.com/README.md).', 'multibyte – preserves code, bold, and links: got ' .. mb_p2.text)

var mb_line3 = 'Résumé → `été` et *déjà* dans `fichier.md`'
var mb_p3 = markdown.ParseInline(mb_line3)
Assert(mb_p3.text ==# 'Résumé → été et déjà dans fichier.md', 'accented French + → preserves inline spans: got ' .. mb_p3.text)

# Verify chat buffer actually holds Vim 9 text properties
ui.AppendChunk("\n\n**Rendered** `ok`")
var chat_props = prop_list(1, {bufnr: ui.ChatBuf(), end_lnum: len(getbufline(ui.ChatBuf(), 1, '$'))})
Assert(!empty(chat_props), 'chat buffer has Vim 9 text properties applied')

# 6. Past sessions persistence, reopen, picker dialog, and deletion
var saved_id = session.CurrentSessionId()
Assert(!empty(saved_id), 'current session received an id')
var hist_list = history.List(20)
Assert(len(hist_list) == 1, 'history.List() contains 1 saved session (got ' .. len(hist_list) .. ')')
Assert(hist_list[0].id ==# saved_id, 'saved session id matches current session')
Assert(hist_list[0].title =~# 'Explique @current', 'saved session title matches first user prompt')
Assert(hist_list[0].turns == 1, 'saved session reports 1 turn')

# Start a new session and verify chat cleared
session.NewSession()
Assert(empty(session.CurrentSessionId()), 'NewSession resets current session id')
var cleared_chat = join(getbufline(ui.ChatBuf(), 1, '$'), "\n")
Assert(cleared_chat !~# 'OK(opt-always):', 'NewSession clears previous messages')

# Open the Past Sessions popup dialog and verify it renders the saved session
var picker_id = session.PickSession()
Assert(picker_id > 0 && !empty(popup_getpos(picker_id)), 'PickSession opens floating dialog')
var picker_text = join(getbufline(winbufnr(picker_id), 1, '$'), "\n")
Assert(picker_text =~# 'Explique @current', 'PickSession dialog lists saved session title')
ui.CloseSessionPicker()
Assert(empty(popup_getpos(picker_id)), 'CloseSessionPicker closes floating dialog')

# Reopen the saved session and verify chat content is restored
var reopened = session.OpenSession(saved_id)
Assert(reopened, 'OpenSession returns true for saved session')
Assert(session.CurrentSessionId() ==# saved_id, 'OpenSession restores current session id')
var restored_chat = join(getbufline(ui.ChatBuf(), 1, '$'), "\n")
Assert(restored_chat =~# 'OK(opt-always):', 'OpenSession restores previous assistant reply')
Assert(restored_chat =~# 'Explique @current', 'OpenSession restores previous user prompt')

# Delete the session and verify removal
Assert(history.Delete(saved_id), 'history.Delete returns true')
Assert(empty(history.List(20)), 'history.List is empty after deletion')

ui.Close()

# Cleanup
var c = session.GetClient()
if c != null_object
  c.Stop()
endif
if isdirectory(tmp_history_dir)
  delete(tmp_history_dir, 'rf')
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
