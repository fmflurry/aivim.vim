vim9script

# Dual native Vim 9 UI for aivim.vim:
# - vsplit mode: right vertical split (chat + multiline input buffer with native @ fuzzy complete)
# - popup mode: centered floating Vim 9 chat popup + interactive input popup + @ fuzzy popup

import './config.vim'
import './context.vim'
import './complete.vim'
import './markdown.vim'
import './history.vim'

var chat_buf: number = -1
var input_buf: number = -1
var chat_win: number = -1
var input_win: number = -1

# Popup mode state
var popup_chat_id: number = -1
var popup_input_id: number = -1
var popup_menu_id: number = -1
var popup_lines: list<string> = ['']
var popup_row: number = 0
var popup_col: number = 0
var popup_complete_items: list<dict<string>> = []
var popup_complete_idx: number = 0
var popup_complete_start: number = -1
var session_picker_id: number = -1

var current_mode: string = 'vsplit'
var provider_label: string = 'ACP'
var status_text: string = '✅ Ready'
var selection_badge: string = ''
var active_cwd: string = ''
var streaming_active: bool = false
var show_activity: bool = false
var chat_entries: list<dict<any>> = []
var handlers: dict<any> = {}

export def Setup(cbs: dict<any>): void
  handlers = cbs
  current_mode = config.UiMode()
  show_activity = config.ShowActivity()
enddef

export def ShowActivity(): bool
  return show_activity
enddef

export def ToggleActivity(): void
  show_activity = !show_activity
  RefreshHeaders()
  RenderChat()
enddef

export def Truncate(text: string, max_len: number): string
  var single = trim(substitute(text, '[\r\n]\+', ' ', 'g'))
  if strchars(single) <= max_len
    return single
  endif
  return strcharpart(single, 0, max([1, max_len - 1])) .. '…'
enddef

export def ToolEmoji(title: string, kind: string): string
  var k = tolower(kind)
  var t = tolower(title)
  if k =~# 'web\|fetch\|browser' || t =~# '\<on web\>\|https\?://\|\<web\>'
    return '🌐'
  elseif t =~# '\<git\>'
    return '🌿'
  elseif k =~# 'test' || t =~# '\<test\>\|\<pytest\>\|\<jest\>\|\<vitest\>\|\<build\>'
    return '🧪'
  elseif k =~# 'search\|grep\|find' || t =~# '^\s*\(rg\|grep\|find\|fd\)\>\|search'
    return '🔎'
  elseif k =~# 'edit\|write\|delete\|patch' || t =~# '\<edit\>\|\<write\>\|\<patch\>\|\<delete\>\|\<create\>'
    return '✏️'
  elseif k =~# 'read\|view' || t =~# '^file \|^read \|\<cat\>'
    return '📄'
  elseif k =~# 'exec\|shell\|bash\|term\|cmd' || t =~# '^\s*\(ls\|cd\|bash\|sh\|zsh\|npm\|pnpm\|dotnet\|cargo\|python\)\>'
    return '💻'
  endif
  return '🔧'
enddef

def ProviderEmoji(label: string): string
  var l = tolower(label)
  if l =~# 'claude'
    return '🟠'
  elseif l =~# 'opencode'
    return '⚡'
  elseif l =~# 'codex'
    return '🟢'
  elseif l =~# 'antigravity'
    return '🚀'
  elseif l =~# 'vibe'
    return '🌊'
  endif
  return '🤖'
enddef

export def SetMeta(prov_label: string, status: string, sel_badge: string, cwd: string): void
  provider_label = prov_label
  status_text = status
  selection_badge = sel_badge
  active_cwd = cwd
  complete.SetCwd(cwd)
  RefreshHeaders()
enddef

export def Mode(): string
  return current_mode
enddef

export def ChatBuf(): number
  return EnsureChatBuf()
enddef

def EnsureChatBuf(): number
  if chat_buf > 0 && bufexists(chat_buf)
    return chat_buf
  endif
  markdown.EnsureHighlights()
  chat_buf = bufadd('[aivim-chat]')
  bufload(chat_buf)
  setbufvar(chat_buf, '&buftype', 'nofile')
  setbufvar(chat_buf, '&bufhidden', 'hide')
  setbufvar(chat_buf, '&swapfile', 0)
  setbufvar(chat_buf, '&buflisted', 0)
  setbufvar(chat_buf, '&filetype', 'aivim-chat')
  setbufvar(chat_buf, '&syntax', 'off')
  setbufvar(chat_buf, '&modifiable', 0)
  return chat_buf
enddef

def EnsureInputBuf(): number
  if input_buf > 0 && bufexists(input_buf)
    return input_buf
  endif
  input_buf = bufadd('[aivim-input]')
  bufload(input_buf)
  setbufvar(input_buf, '&buftype', 'nofile')
  setbufvar(input_buf, '&bufhidden', 'hide')
  setbufvar(input_buf, '&swapfile', 0)
  setbufvar(input_buf, '&buflisted', 0)
  setbufvar(input_buf, '&filetype', 'markdown')
  return input_buf
enddef

def ChatRenderWidth(): number
  if chat_win > 0 && win_id2win(chat_win) > 0
    return max([36, winwidth(chat_win) - 2])
  endif
  if popup_chat_id > 0 && !empty(popup_getpos(popup_chat_id))
    return max([36, get(popup_getpos(popup_chat_id), 'core_width', 76) - 2])
  endif
  return max([36, config.SplitWidth() - 2])
enddef

def AddStyledLine(lines: list<string>, props: list<dict<any>>, text: string, ptype: string): void
  add(lines, text)
  if strlen(text) > 0 && !empty(ptype)
    add(props, {lnum: len(lines), col: 1, len: strlen(text), type: ptype})
  endif
enddef

def AddBarLine(lines: list<string>, props: list<dict<any>>, text: string, text_type: string): void
  var prefix = '│ '
  var full = prefix .. text
  add(lines, full)
  var lnum = len(lines)
  add(props, {lnum: lnum, col: 1, len: strlen('│'), type: 'aivim_md_quote_bar'})
  if strlen(text) > 0 && !empty(text_type)
    add(props, {lnum: lnum, col: strlen(prefix) + 1, len: strlen(text), type: text_type})
  endif
enddef

def AppendMarkdownBlock(lines: list<string>, props: list<dict<any>>, text: string, width: number): void
  var rendered = markdown.Render(text, width)
  var base = len(lines)
  for l in rendered.lines
    add(lines, l)
  endfor
  for p in rendered.props
    add(props, {lnum: base + p.lnum, col: p.col, len: p.len, type: p.type})
  endfor
enddef

def RenderActivitySummaryText(tools: number, thoughts: number): string
  var parts: list<string> = []
  if tools > 0
    add(parts, printf('🧰 %d %s', tools, tools == 1 ? 'tool call' : 'tool calls'))
  endif
  if thoughts > 0
    add(parts, '💭 thinking')
  endif
  return '▸ ' .. join(parts, ' · ') .. '  (t / <C-t> to show)'
enddef

def RenderChat(): void
  var bnr = EnsureChatBuf()
  var w = ChatRenderWidth()
  var bar_w = max([24, min([60, w - 4])])
  var lines: list<string> = []
  var props: list<dict<any>> = []

  AddStyledLine(lines, props, '✨ aivim · ' .. ProviderEmoji(provider_label) .. ' ' .. provider_label, 'aivim_md_role_assistant')
  AddStyledLine(lines, props, '💡 Ask a question or request a refactor. Use @current or @{file} for context.', 'aivim_md_meta')

  for entry in chat_entries
    if entry.type ==# 'user'
      add(lines, '')
      AddStyledLine(lines, props, repeat('─', bar_w), 'aivim_md_rule')
      AddStyledLine(lines, props, '👤 You', 'aivim_md_role_user')
      if !empty(entry.refs)
        AddBarLine(lines, props, '📎 ' .. join(entry.refs, ' · '), 'aivim_md_meta')
      endif
      AppendMarkdownBlock(lines, props, entry.text, w)
    elseif entry.type ==# 'assistant'
      add(lines, '')
      AddStyledLine(lines, props, ProviderEmoji(entry.provider) .. ' ' .. entry.provider, 'aivim_md_role_assistant')
      var pending_tools = 0
      var pending_thoughts = 0
      var had_content = false
      for item in entry.items
        if item.kind ==# 'tool' || item.kind ==# 'thought'
          if show_activity
            if item.kind ==# 'thought'
              var cleaned = trim(item.text)
              if !empty(cleaned)
                var tlines = split(cleaned, "\n", true)
                for idx in range(len(tlines))
                  var pfx = idx == 0 ? '💭 ' : '   '
                  AddBarLine(lines, props, pfx .. tlines[idx], 'aivim_md_activity')
                endfor
              else
                AddBarLine(lines, props, '💭 Thinking…', 'aivim_md_activity')
              endif
            else
              AddBarLine(lines, props, item.emoji .. ' ' .. item.title, 'aivim_md_activity')
            endif
            had_content = true
          else
            if item.kind ==# 'tool'
              pending_tools += 1
            else
              pending_thoughts += 1
            endif
          endif
        else
          if !show_activity && (pending_tools > 0 || pending_thoughts > 0)
            AddBarLine(lines, props, RenderActivitySummaryText(pending_tools, pending_thoughts), 'aivim_md_activity')
            pending_tools = 0
            pending_thoughts = 0
            had_content = true
          endif
          if had_content
            add(lines, '')
          endif
          AppendMarkdownBlock(lines, props, item.text, w)
          had_content = true
        endif
      endfor
      if !show_activity && (pending_tools > 0 || pending_thoughts > 0)
        AddBarLine(lines, props, RenderActivitySummaryText(pending_tools, pending_thoughts), 'aivim_md_activity')
      endif
    elseif entry.type ==# 'note'
      add(lines, '')
      AddBarLine(lines, props, entry.icon .. ' ' .. entry.text, 'aivim_md_meta')
    endif
  endfor

  setbufvar(bnr, '&modifiable', 1)
  silent deletebufline(bnr, 1, '$')
  setbufline(bnr, 1, lines)
  prop_clear(1, len(lines), {bufnr: bnr})
  markdown.ApplyProps(bnr, props, 1)
  setbufvar(bnr, '&modifiable', 0)
  ScrollChatToBottom()
enddef

def EnsureAssistantEntry(): dict<any>
  if empty(chat_entries) || chat_entries[-1].type !=# 'assistant'
    add(chat_entries, {type: 'assistant', provider: provider_label, items: []})
  endif
  return chat_entries[-1]
enddef

export def ClearChat(): void
  chat_entries = []
  streaming_active = false
  RenderChat()
enddef

export def GetEntries(): list<dict<any>>
  return deepcopy(chat_entries)
enddef

export def SetEntries(entries: list<dict<any>>): void
  chat_entries = deepcopy(entries)
  streaming_active = false
  RenderChat()
enddef

export def AppendUserMessage(text: string, refs: list<string>): void
  streaming_active = true
  add(chat_entries, {type: 'user', text: text, refs: refs})
  add(chat_entries, {type: 'assistant', provider: provider_label, items: []})
  RenderChat()
enddef

export def AppendThought(chunk: string): void
  var entry = EnsureAssistantEntry()
  if !empty(entry.items) && entry.items[-1].kind ==# 'thought'
    entry.items[-1].text ..= chunk
  else
    add(entry.items, {kind: 'thought', text: chunk})
  endif
  RenderChat()
enddef

export def AppendTool(title: string, kind: string): void
  var entry = EnsureAssistantEntry()
  add(entry.items, {
    kind: 'tool',
    title: title,
    tool_kind: kind,
    emoji: ToolEmoji(title, kind),
  })
  RenderChat()
enddef

export def AppendChunk(chunk: string): void
  var entry = EnsureAssistantEntry()
  streaming_active = true
  if !empty(entry.items) && entry.items[-1].kind ==# 'text'
    entry.items[-1].text ..= chunk
  else
    add(entry.items, {kind: 'text', text: chunk})
  endif
  RenderChat()
enddef

export def AppendNote(prefix: string, text: string): void
  add(chat_entries, {type: 'note', icon: prefix, text: text})
  RenderChat()
enddef

export def EndStream(): void
  streaming_active = false
  ScrollChatToBottom()
enddef

def ScrollChatToBottom(): void
  var bnr = EnsureChatBuf()
  var total = len(getbufline(bnr, 1, '$'))
  if chat_win > 0 && win_id2win(chat_win) > 0
    win_execute(chat_win, 'normal! Gzb')
  endif
  if popup_chat_id > 0 && !empty(popup_getpos(popup_chat_id))
    var pos = popup_getpos(popup_chat_id)
    var core_h = get(pos, 'core_height', 10)
    var firstline = max([1, total - core_h + 1])
    popup_setoptions(popup_chat_id, {firstline: firstline})
  endif
  redraw
enddef

export def IsOpen(): bool
  return IsVsplitOpen() || IsPopupOpen()
enddef

def IsVsplitOpen(): bool
  return (chat_win > 0 && win_id2win(chat_win) > 0) || (input_win > 0 && win_id2win(input_win) > 0)
enddef

def IsPopupOpen(): bool
  return popup_chat_id > 0 && !empty(popup_getpos(popup_chat_id))
enddef

export def Close(): void
  CloseVsplit()
  ClosePopup()
enddef

def CloseVsplit(): void
  if input_win > 0 && win_id2win(input_win) > 0
    win_execute(input_win, 'close!')
  endif
  if chat_win > 0 && win_id2win(chat_win) > 0
    win_execute(chat_win, 'close!')
  endif
  chat_win = -1
  input_win = -1
enddef

def ClosePopupMenu(): void
  if popup_menu_id > 0
    popup_close(popup_menu_id)
    popup_menu_id = -1
  endif
  popup_complete_items = []
  popup_complete_idx = 0
  popup_complete_start = -1
enddef

def ClosePopup(): void
  ClosePopupMenu()
  if popup_input_id > 0
    popup_close(popup_input_id)
    popup_input_id = -1
  endif
  if popup_chat_id > 0
    popup_close(popup_chat_id)
    popup_chat_id = -1
  endif
enddef

export def Open(focus_input: bool = true): void
  var bnr = EnsureChatBuf()
  if len(getbufline(bnr, 1, '$')) == 1 && empty(getbufline(bnr, 1)[0])
    ClearChat()
  endif
  if current_mode ==# 'popup'
    CloseVsplit()
    OpenPopup()
  else
    ClosePopup()
    OpenVsplit(focus_input)
  endif
  if !empty(chat_entries)
    RenderChat()
  endif
enddef

export def ToggleMode(): void
  var draft = GetDraftText()
  Close()
  current_mode = current_mode ==# 'vsplit' ? 'popup' : 'vsplit'
  Open(true)
  SetDraftText(draft)
enddef

def GetDraftText(): string
  if current_mode ==# 'popup'
    return join(popup_lines, "\n")
  endif
  if input_buf > 0 && bufexists(input_buf)
    return join(getbufline(input_buf, 1, '$'), "\n")
  endif
  return ''
enddef

def SetDraftText(text: string): void
  if current_mode ==# 'popup'
    popup_lines = empty(text) ? [''] : split(text, "\n", true)
    popup_row = len(popup_lines) - 1
    popup_col = strlen(popup_lines[popup_row])
    RenderPopupInput()
  elseif input_buf > 0 && bufexists(input_buf)
    silent deletebufline(input_buf, 1, '$')
    setbufline(input_buf, 1, empty(text) ? [''] : split(text, "\n", true))
  endif
enddef

def RefreshHeaders(): void
  var act_badge = show_activity ? '👁️ details' : '🙈 compact'
  var chat_title = printf(' ✨ aivim · %s %s · %s · %s [%s] ', ProviderEmoji(provider_label), provider_label, status_text, act_badge, current_mode)
  var ctx = empty(selection_badge) ? '' : ('📎 ' .. selection_badge .. ' · ')
  var input_title = printf(' %s<C-s>/<CR>: send · @: file · <C-t>: %s · <C-r>: sessions · <C-p>: provider ', ctx, show_activity ? 'hide calls' : 'show calls')

  if chat_win > 0 && win_id2win(chat_win) > 0
    win_execute(chat_win, 'setlocal statusline=' .. escape(chat_title, ' |%'))
  endif
  if input_win > 0 && win_id2win(input_win) > 0
    win_execute(input_win, 'setlocal statusline=' .. escape(input_title, ' |%'))
  endif
  if popup_chat_id > 0 && !empty(popup_getpos(popup_chat_id))
    popup_setoptions(popup_chat_id, {title: chat_title})
  endif
  if popup_input_id > 0 && !empty(popup_getpos(popup_input_id))
    var p_title = empty(selection_badge)
      ? printf(' 💬 Prompt (<CR>: send · <C-j>: newline · @: file · <C-t>: %s · <C-r>: sessions · <C-o>: vsplit · <Esc>: close) ', show_activity ? 'hide' : 'details')
      : (' 📎 ' .. selection_badge .. ' · <CR>: send · @: file · <C-r>: sessions · <C-o>: vsplit ')
    popup_setoptions(popup_input_id, {title: p_title})
  endif
enddef

# ---- VSPLIT UI ----

def OpenVsplit(focus_input: bool): void
  var cbuf = EnsureChatBuf()
  var ibuf = EnsureInputBuf()

  if IsVsplitOpen()
    if focus_input && input_win > 0 && win_id2win(input_win) > 0
      win_gotoid(input_win)
      startinsert!
    endif
    RefreshHeaders()
    return
  endif

  var width = config.SplitWidth()
  silent keepalt vertical botright new
  execute 'vertical resize ' .. width
  execute 'silent buffer ' .. cbuf
  chat_win = win_getid()
  setlocal wrap linebreak nonumber norelativenumber signcolumn=no foldcolumn=0
  setlocal winfixwidth

  var ih = config.InputHeight()
  silent keepalt belowright new
  execute 'resize ' .. ih
  execute 'silent buffer ' .. ibuf
  input_win = win_getid()
  setlocal wrap linebreak nonumber norelativenumber signcolumn=no foldcolumn=0
  setlocal winfixheight completeopt=menuone,noinsert,noselect

  SetupVsplitMappings(cbuf, ibuf)
  RefreshHeaders()
  ScrollChatToBottom()

  if focus_input
    win_gotoid(input_win)
    startinsert!
  endif
enddef

def SetupVsplitMappings(cbuf: number, ibuf: number): void
  # Chat buffer mappings
  var cwin = bufwinid(cbuf)
  if cwin > 0
    win_execute(cwin, 'nnoremap <silent> <buffer> q <Cmd>call aivim#ui#Close()<CR>')
    win_execute(cwin, 'nnoremap <silent> <buffer> i <Cmd>call aivim#ui#FocusInput()<CR>')
    win_execute(cwin, 'nnoremap <silent> <buffer> t <Cmd>call aivim#ui#TriggerToggleActivity()<CR>')
    win_execute(cwin, 'nnoremap <silent> <buffer> <C-t> <Cmd>call aivim#ui#TriggerToggleActivity()<CR>')
    win_execute(cwin, 'nnoremap <silent> <buffer> s <Cmd>call aivim#ui#TriggerSessions()<CR>')
    win_execute(cwin, 'nnoremap <silent> <buffer> <C-r> <Cmd>call aivim#ui#TriggerSessions()<CR>')
    win_execute(cwin, 'nnoremap <silent> <buffer> <C-c> <Cmd>call aivim#ui#TriggerCancel()<CR>')
    win_execute(cwin, 'nnoremap <silent> <buffer> <C-p> <Cmd>call aivim#ui#TriggerProvider()<CR>')
  endif

  # Input buffer mappings & @ completion autocmd
  var iwin = bufwinid(ibuf)
  if iwin > 0
    win_execute(iwin, 'nnoremap <silent> <buffer> <CR> <Cmd>call aivim#ui#SubmitVsplit()<CR>')
    win_execute(iwin, 'nnoremap <silent> <buffer> <C-s> <Cmd>call aivim#ui#SubmitVsplit()<CR>')
    win_execute(iwin, 'inoremap <silent> <buffer> <C-s> <Esc><Cmd>call aivim#ui#SubmitVsplit()<CR>')
    win_execute(iwin, 'nnoremap <silent> <buffer> <C-t> <Cmd>call aivim#ui#TriggerToggleActivity()<CR>')
    win_execute(iwin, 'inoremap <silent> <buffer> <C-t> <Cmd>call aivim#ui#TriggerToggleActivity()<CR>')
    win_execute(iwin, 'nnoremap <silent> <buffer> <C-r> <Cmd>call aivim#ui#TriggerSessions()<CR>')
    win_execute(iwin, 'inoremap <silent> <buffer> <C-r> <Esc><Cmd>call aivim#ui#TriggerSessions()<CR>')
    win_execute(iwin, 'nnoremap <silent> <buffer> <C-c> <Cmd>call aivim#ui#TriggerCancel()<CR>')
    win_execute(iwin, 'inoremap <silent> <buffer> <C-c> <Esc><Cmd>call aivim#ui#TriggerCancel()<CR>')
    win_execute(iwin, 'nnoremap <silent> <buffer> <C-p> <Cmd>call aivim#ui#TriggerProvider()<CR>')
    win_execute(iwin, 'inoremap <silent> <buffer> <C-p> <Esc><Cmd>call aivim#ui#TriggerProvider()<CR>')
    win_execute(iwin, 'nnoremap <silent> <buffer> <C-x> <Cmd>call aivim#ui#TriggerClearContext()<CR>')
    win_execute(iwin, 'nnoremap <silent> <buffer> q <Cmd>call aivim#ui#Close()<CR>')
  endif

  augroup AivimInputComplete
    autocmd! * <buffer=ibuf>
  augroup END
  execute printf('autocmd AivimInputComplete TextChangedI <buffer=%d> call aivim#complete#Trigger()', ibuf)
enddef

export def FocusInput(): void
  if input_win > 0 && win_id2win(input_win) > 0
    win_gotoid(input_win)
    startinsert!
  endif
enddef

export def SubmitVsplit(): void
  if input_buf <= 0 || !bufexists(input_buf)
    return
  endif
  var text = trim(join(getbufline(input_buf, 1, '$'), "\n"))
  if empty(text)
    return
  endif
  silent deletebufline(input_buf, 1, '$')
  setbufline(input_buf, 1, [''])
  if has_key(handlers, 'on_send')
    handlers.on_send(text)
  endif
enddef

export def TriggerCancel(): void
  if has_key(handlers, 'on_cancel')
    handlers.on_cancel()
  endif
enddef

export def TriggerProvider(): void
  if has_key(handlers, 'on_pick_provider')
    handlers.on_pick_provider()
  endif
enddef

export def TriggerClearContext(): void
  if has_key(handlers, 'on_clear_context')
    handlers.on_clear_context()
  endif
enddef

export def TriggerToggleActivity(): void
  if has_key(handlers, 'on_toggle_activity')
    handlers.on_toggle_activity()
  else
    ToggleActivity()
  endif
enddef

export def TriggerSessions(): void
  if has_key(handlers, 'on_pick_session')
    handlers.on_pick_session()
  endif
enddef

# ---- POPUP UI (Native Vim 9 floating windows) ----

def OpenPopup(): void
  var cbuf = EnsureChatBuf()
  var width = max([60, min([110, float2nr(&columns * 0.78)])])
  var chat_h = max([12, float2nr(&lines * 0.58)])
  var input_h = 4
  var total_h = chat_h + input_h + 4
  var top_line = max([2, (&lines - total_h) / 2])
  var left_col = max([2, (&columns - width) / 2])

  popup_chat_id = popup_create(cbuf, {
    line: top_line,
    col: left_col,
    minwidth: width,
    maxwidth: width,
    minheight: chat_h,
    maxheight: chat_h,
    border: [1, 1, 1, 1],
    borderchars: ['─', '│', '─', '│', '╭', '╮', '╯', '╰'],
    borderhighlight: ['AivimBorder'],
    wrap: true,
    scrollbar: true,
    padding: [0, 1, 0, 1],
    zindex: 60,
  })

  var input_top = top_line + chat_h + 2
  popup_input_id = popup_create([''], {
    line: input_top,
    col: left_col,
    minwidth: width,
    maxwidth: width,
    minheight: input_h,
    maxheight: input_h,
    border: [1, 1, 1, 1],
    borderchars: ['─', '│', '─', '│', '╭', '╮', '╯', '╰'],
    borderhighlight: ['AivimInputBorder'],
    wrap: true,
    padding: [0, 1, 0, 1],
    zindex: 70,
    mapping: false,
    filter: PopupInputFilter,
  })

  if empty(popup_lines)
    popup_lines = ['']
    popup_row = 0
    popup_col = 0
  endif
  RefreshHeaders()
  RenderPopupInput()
  ScrollChatToBottom()
enddef

def RenderPopupInput(): void
  if popup_input_id <= 0 || empty(popup_getpos(popup_input_id))
    return
  endif
  var rendered: list<string> = []
  for i in range(len(popup_lines))
    var l = popup_lines[i]
    if i == popup_row
      var left = strpart(l, 0, popup_col)
      var right = strpart(l, popup_col)
      add(rendered, (i == 0 ? '❯ ' : '  ') .. left .. '▏' .. right)
    else
      add(rendered, (i == 0 ? '❯ ' : '  ') .. l)
    endif
  endfor
  popup_settext(popup_input_id, rendered)
enddef

def UpdatePopupComplete(): void
  var line = popup_lines[popup_row]
  var before = strpart(line, 0, popup_col)
  var m = matchstrpos(before, '@{\?[^[:space:]@}]*$')
  if m[1] < 0 || (m[1] > 0 && before[m[1] - 1] =~# '[A-Za-z0-9_]')
    ClosePopupMenu()
    return
  endif

  var query = strpart(m[0], 1)
  var cwd = empty(active_cwd) ? getcwd() : active_cwd
  var items = context.FuzzyCandidates(cwd, query, 12)
  if empty(items)
    ClosePopupMenu()
    return
  endif

  popup_complete_items = items
  popup_complete_start = m[1]
  if popup_complete_idx >= len(items)
    popup_complete_idx = 0
  endif

  var display: list<string> = []
  for i in range(len(items))
    var prefix = i == popup_complete_idx ? '▸ ' : '  '
    add(display, printf('%s%-42s %s', prefix, items[i].abbr, items[i].menu))
  endfor

  var ipos = popup_getpos(popup_input_id)
  var m_line = max([2, get(ipos, 'line', 10) - len(display) - 2])
  var m_col = get(ipos, 'col', 4) + 2

  if popup_menu_id > 0 && !empty(popup_getpos(popup_menu_id))
    popup_settext(popup_menu_id, display)
    popup_move(popup_menu_id, {line: m_line, col: m_col})
  else
    popup_menu_id = popup_create(display, {
      line: m_line,
      col: m_col,
      border: [1, 1, 1, 1],
      borderchars: ['─', '│', '─', '│', '╭', '╮', '╯', '╰'],
      borderhighlight: ['AivimBorder'],
      padding: [0, 1, 0, 1],
      zindex: 90,
    })
  endif
enddef

def AcceptPopupComplete(): void
  if empty(popup_complete_items) || popup_complete_start < 0
    return
  endif
  var chosen = popup_complete_items[popup_complete_idx].word
  var line = popup_lines[popup_row]
  var left = strpart(line, 0, popup_complete_start)
  var right = strpart(line, popup_col)
  popup_lines[popup_row] = left .. chosen .. ' ' .. right
  popup_col = strlen(left) + strlen(chosen) + 1
  ClosePopupMenu()
  RenderPopupInput()
enddef

def ScrollPopupChat(delta: number): void
  if popup_chat_id <= 0 || empty(popup_getpos(popup_chat_id))
    return
  endif
  var pos = popup_getpos(popup_chat_id)
  var cur = get(pos, 'firstline', 1)
  var total = len(getbufline(EnsureChatBuf(), 1, '$'))
  var next_line = max([1, min([total, cur + delta])])
  popup_setoptions(popup_chat_id, {firstline: next_line})
enddef

def PopupInputFilter(id: number, key: string): bool
  # Close on Esc
  if key ==# "\<Esc>"
    if !empty(popup_complete_items)
      ClosePopupMenu()
      return true
    endif
    ClosePopup()
    return true
  endif

  # Cancel turn on Ctrl-C
  if key ==# "\<C-c>"
    TriggerCancel()
    return true
  endif

  # Switch to vsplit on Ctrl-O
  if key ==# "\<C-o>"
    ToggleMode()
    return true
  endif

  # Switch provider on Ctrl-P
  if key ==# "\<C-p>"
    ClosePopupMenu()
    TriggerProvider()
    return true
  endif

  # Clear selection context on Ctrl-X
  if key ==# "\<C-x>"
    TriggerClearContext()
    return true
  endif

  # Toggle tool calls & thoughts on Ctrl-T
  if key ==# "\<C-t>"
    TriggerToggleActivity()
    return true
  endif

  # Open past sessions dialog on Ctrl-R
  if key ==# "\<C-r>"
    ClosePopupMenu()
    TriggerSessions()
    return true
  endif

  # Scroll chat
  if key ==# "\<PageUp>" || key ==# "\<C-b>"
    ScrollPopupChat(-10)
    return true
  endif
  if key ==# "\<PageDown>" || key ==# "\<C-f>"
    ScrollPopupChat(10)
    return true
  endif

  # Handle active @ completion menu
  if !empty(popup_complete_items)
    if key ==# "\<Tab>" || key ==# "\<Down>" || key ==# "\<C-n>"
      popup_complete_idx = (popup_complete_idx + 1) % len(popup_complete_items)
      UpdatePopupComplete()
      return true
    elseif key ==# "\<S-Tab>" || key ==# "\<Up>"
      popup_complete_idx = (popup_complete_idx - 1 + len(popup_complete_items)) % len(popup_complete_items)
      UpdatePopupComplete()
      return true
    elseif key ==# "\<CR>"
      AcceptPopupComplete()
      return true
    endif
  endif

  # Submit on Enter
  if key ==# "\<CR>"
    var text = trim(join(popup_lines, "\n"))
    if !empty(text)
      popup_lines = ['']
      popup_row = 0
      popup_col = 0
      ClosePopupMenu()
      RenderPopupInput()
      if has_key(handlers, 'on_send')
        handlers.on_send(text)
      endif
    endif
    return true
  endif

  # Newline on Ctrl-J
  if key ==# "\<C-j>"
    var line = popup_lines[popup_row]
    var left = strpart(line, 0, popup_col)
    var right = strpart(line, popup_col)
    popup_lines[popup_row] = left
    insert(popup_lines, right, popup_row + 1)
    popup_row += 1
    popup_col = 0
    ClosePopupMenu()
    RenderPopupInput()
    return true
  endif

  # Backspace
  if key ==# "\<BS>" || key ==# "\<C-h>"
    var line = popup_lines[popup_row]
    if popup_col > 0
      var before = strpart(line, 0, popup_col)
      var chars = split(before, '\zs')
      var trimmed_before = len(chars) > 1 ? join(chars[: -2], '') : ''
      var after = strpart(line, popup_col)
      popup_lines[popup_row] = trimmed_before .. after
      popup_col = strlen(trimmed_before)
    elseif popup_row > 0
      var prev = popup_lines[popup_row - 1]
      popup_col = strlen(prev)
      popup_lines[popup_row - 1] = prev .. line
      remove(popup_lines, popup_row)
      popup_row -= 1
    endif
    RenderPopupInput()
    UpdatePopupComplete()
    return true
  endif

  # Clear line on Ctrl-U
  if key ==# "\<C-u>"
    popup_lines[popup_row] = strpart(popup_lines[popup_row], popup_col)
    popup_col = 0
    RenderPopupInput()
    UpdatePopupComplete()
    return true
  endif

  # Cursor navigation
  if key ==# "\<Left>"
    if popup_col > 0
      var chars = split(strpart(popup_lines[popup_row], 0, popup_col), '\zs')
      popup_col = len(chars) > 1 ? strlen(join(chars[: -2], '')) : 0
      RenderPopupInput()
    endif
    return true
  endif
  if key ==# "\<Right>"
    var line = popup_lines[popup_row]
    if popup_col < strlen(line)
      var rest = split(strpart(line, popup_col), '\zs')
      popup_col += strlen(rest[0])
      RenderPopupInput()
    endif
    return true
  endif
  if key ==# "\<Up>"
    if popup_row > 0
      popup_row -= 1
      popup_col = min([popup_col, strlen(popup_lines[popup_row])])
      RenderPopupInput()
    else
      ScrollPopupChat(-3)
    endif
    return true
  endif
  if key ==# "\<Down>"
    if popup_row < len(popup_lines) - 1
      popup_row += 1
      popup_col = min([popup_col, strlen(popup_lines[popup_row])])
      RenderPopupInput()
    else
      ScrollPopupChat(3)
    endif
    return true
  endif

  # Printable character (UTF-8 safe)
  if strlen(key) > 0 && char2nr(key) >= 32
    var line = popup_lines[popup_row]
    var left = strpart(line, 0, popup_col)
    var right = strpart(line, popup_col)
    popup_lines[popup_row] = left .. key .. right
    popup_col += strlen(key)
    RenderPopupInput()
    UpdatePopupComplete()
    return true
  endif

  return true
enddef

# ---- POPUP PICKERS ----

export def PickProvider(entries: list<dict<any>>, active_id: string, OnPick: func(string): void): void
  var lines: list<string> = []
  for e in entries
    var mark = e.id ==# active_id ? '●' : (e.installed ? '✅' : '⚪')
    var state = e.installed ? 'installed' : ('missing · ' .. e.install)
    add(lines, printf(' %s %s %-14s (%s)  %s ', mark, ProviderEmoji(e.label), e.label, e.id, state))
  endfor

  popup_menu(lines, {
    title: ' 🔌 Choose ACP Provider ',
    border: [1, 1, 1, 1],
    borderchars: ['─', '│', '─', '│', '╭', '╮', '╯', '╰'],
    borderhighlight: ['AivimBorder'],
    padding: [0, 1, 0, 1],
    zindex: 100,
    callback: (_id, idx) => {
      if idx > 0 && idx <= len(entries)
        OnPick(entries[idx - 1].id)
      endif
    },
  })
enddef

export def CloseSessionPicker(): void
  if session_picker_id > 0 && !empty(popup_getpos(session_picker_id))
    popup_close(session_picker_id)
  endif
  session_picker_id = -1
enddef

def PadRight(text: string, width: number): string
  var dw = strdisplaywidth(text)
  if dw >= width
    return text
  endif
  return text .. repeat(' ', width - dw)
enddef

def FormatSessionRow(s: dict<any>, active_id: string, title_w: number): string
  var mark = s.id ==# active_id ? '●' : ' '
  var emoji = ProviderEmoji(get(s, 'provider_label', 'ACP'))
  var title = PadRight(Truncate(get(s, 'title', 'Untitled session'), title_w), title_w)
  var turns = str2nr(string(get(s, 'turns', 0)))
  var turns_str = printf('%2d💬', turns)
  var proj = empty(get(s, 'cwd', '')) ? '' : fnamemodify(s.cwd, ':t')
  var proj_str = empty(proj) ? '' : ('📁 ' .. PadRight(Truncate(proj, 16), 16))
  var when = history.FormatRelativeTime(str2nr(string(get(s, 'updated_at', 0))))
  return printf(' %s %s %s  %s  %s  %s ', mark, emoji, title, turns_str, proj_str, when)
enddef

export def PickSession(
  sessions_in: list<dict<any>>,
  active_id: string,
  OnPick: func(string): void,
  OnDelete: func(string): void,
  OnNew: func(): void
): number
  CloseSessionPicker()

  var items = copy(sessions_in)
  var sel_idx = 0
  for i in range(len(items))
    if items[i].id ==# active_id
      sel_idx = i
      break
    endif
  endfor

  var width = max([64, min([106, float2nr(&columns * 0.80)])])
  var title_w = max([22, width - 44])
  var max_h = max([6, min([18, float2nr(&lines * 0.55)])])

  var BuildLines = (): list<string> => {
    if empty(items)
      return ['  📭 No past sessions yet. Press n to start a new session, or Esc to close.']
    endif
    var rows: list<string> = []
    for s in items
      add(rows, FormatSessionRow(s, active_id, title_w))
    endfor
    return rows
  }

  var SyncCursor = (id: number) => {
    if id <= 0 || empty(popup_getpos(id))
      return
    endif
    var line_no = empty(items) ? 1 : (sel_idx + 1)
    win_execute(id, 'silent! cursor(' .. line_no .. ', 1)')
    redraw
  }

  var Refresh = (id: number) => {
    if id <= 0 || empty(popup_getpos(id))
      return
    endif
    if sel_idx >= len(items)
      sel_idx = max([0, len(items) - 1])
    endif
    popup_settext(id, BuildLines())
    SyncCursor(id)
  }

  var Filter = (id: number, key: string): bool => {
    if key ==# "\<Esc>" || key ==# 'q'
      CloseSessionPicker()
      return true
    endif
    if key ==# 'n'
      CloseSessionPicker()
      OnNew()
      return true
    endif
    if empty(items)
      if key ==# "\<CR>"
        CloseSessionPicker()
      endif
      return true
    endif
    if key ==# 'j' || key ==# "\<Down>" || key ==# "\<C-n>"
      sel_idx = (sel_idx + 1) % len(items)
      SyncCursor(id)
      return true
    elseif key ==# 'k' || key ==# "\<Up>" || key ==# "\<C-p>"
      sel_idx = (sel_idx - 1 + len(items)) % len(items)
      SyncCursor(id)
      return true
    elseif key ==# 'G'
      sel_idx = len(items) - 1
      SyncCursor(id)
      return true
    elseif key ==# 'g'
      sel_idx = 0
      SyncCursor(id)
      return true
    elseif key ==# "\<CR>"
      var picked = items[sel_idx].id
      CloseSessionPicker()
      OnPick(picked)
      return true
    elseif key ==# 'd' || key ==# 'x' || key ==# "\<Del>"
      var target = items[sel_idx].id
      remove(items, sel_idx)
      OnDelete(target)
      Refresh(id)
      return true
    endif
    return true
  }

  var initial_lines = BuildLines()
  var pop_h = max([3, min([max_h, len(initial_lines)])])
  session_picker_id = popup_create(initial_lines, {
    title: ' 📜 Past Sessions (<CR>: open · d: delete · n: new · q/<Esc>: close) ',
    minwidth: width,
    maxwidth: width,
    minheight: pop_h,
    maxheight: max_h,
    border: [1, 1, 1, 1],
    borderchars: ['─', '│', '─', '│', '╭', '╮', '╯', '╰'],
    borderhighlight: ['AivimInputBorder'],
    padding: [0, 1, 0, 1],
    cursorline: true,
    scrollbar: true,
    wrap: false,
    zindex: 105,
    mapping: false,
    filter: Filter,
  })
  SyncCursor(session_picker_id)
  return session_picker_id
enddef

export def AskPermission(summary: string, OnDecision: func(string): void): void
  var choices = [
    ' ✅ Allow once ',
    ' ⭐ Always allow (session) ',
    ' ❌ Reject ',
  ]
  popup_menu(choices, {
    title: ' 🔐 ACP Permission : ' .. summary .. ' ',
    border: [1, 1, 1, 1],
    borderchars: ['─', '│', '─', '│', '╭', '╮', '╯', '╰'],
    borderhighlight: ['AivimInputBorder'],
    padding: [0, 1, 0, 1],
    zindex: 110,
    callback: (_id, idx) => {
      if idx == 1
        OnDecision('allow_once')
      elseif idx == 2
        OnDecision('allow_always')
      else
        OnDecision('reject_once')
      endif
    },
  })
enddef
