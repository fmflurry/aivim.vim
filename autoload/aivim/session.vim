vim9script

# Session orchestrator connecting UI, Context, Providers, and ACP client.

import './config.vim'
import './providers.vim'
import './acp.vim'
import './context.vim'
import './ui.vim'
import './history.vim'

var client: acp.AcpClient = null_object
var active_provider: dict<any> = {}
var active_cwd: string = ''
var source_buf: number = -1
var selection: dict<any> = {}
var busy: bool = false
var initialized_ui: bool = false
var current_session_id: string = ''
var current_created_at: number = 0
var resume_acp_session_id: string = ''
var needs_replay_context: bool = false

def EnsureInit(): void
  if initialized_ui
    return
  endif
  initialized_ui = true
  active_provider = providers.Default()
  ui.Setup({
    on_send: (text) => Send(text),
    on_cancel: () => Cancel(),
    on_pick_provider: () => PickProvider(),
    on_clear_context: () => ClearContext(),
    on_toggle_activity: () => ToggleActivity(),
    on_pick_session: () => {
      PickSession()
    },
  })
enddef

def HasUserMessages(entries: list<dict<any>>): bool
  for e in entries
    if type(e) == v:t_dict && get(e, 'type', '') ==# 'user'
      return true
    endif
  endfor
  return false
enddef

def SessionTitle(entries: list<dict<any>>): string
  for e in entries
    if type(e) == v:t_dict && get(e, 'type', '') ==# 'user'
      var t = ui.Truncate(config.Str(get(e, 'text', '')), 64)
      if !empty(t)
        return t
      endif
    endif
  endfor
  return 'Untitled session'
enddef

def PersistCurrentSession(): void
  var entries = ui.GetEntries()
  if !HasUserMessages(entries)
    return
  endif
  if empty(current_session_id)
    current_session_id = history.NewId()
    current_created_at = localtime()
  endif
  var acp_sid = (client != null_object && !empty(client.session_id))
    ? client.session_id
    : resume_acp_session_id
  history.Save({
    id: current_session_id,
    title: SessionTitle(entries),
    provider_id: config.Str(get(active_provider, 'id', '')),
    provider_label: config.Str(get(active_provider, 'label', 'ACP')),
    cwd: empty(active_cwd) ? getcwd() : active_cwd,
    acp_session_id: acp_sid,
    created_at: current_created_at > 0 ? current_created_at : localtime(),
    updated_at: localtime(),
    entries: entries,
  })
enddef

def BuildReplayTranscript(entries: list<dict<any>>): string
  var parts: list<string> = []
  for e in entries
    if type(e) != v:t_dict
      continue
    endif
    var etype = get(e, 'type', '')
    if etype ==# 'user'
      var txt = trim(config.Str(get(e, 'text', '')))
      if !empty(txt)
        add(parts, 'User: ' .. txt)
      endif
    elseif etype ==# 'assistant'
      var chunks: list<string> = []
      for item in get(e, 'items', [])
        if type(item) == v:t_dict && get(item, 'kind', '') ==# 'text'
          add(chunks, config.Str(get(item, 'text', '')))
        endif
      endfor
      var joined = trim(join(chunks, "\n"))
      if !empty(joined)
        add(parts, 'Assistant: ' .. joined)
      endif
    endif
  endfor
  if empty(parts)
    return ''
  endif
  var full = join(parts, "\n\n")
  if strlen(full) > 6000
    full = "…(earlier messages omitted)…\n\n" .. strpart(full, strlen(full) - 5900)
  endif
  return "[Previous conversation transcript]\n" .. full .. "\n[End of previous transcript]\n\n"
enddef

def SyncMeta(status: string): void
  var label = get(active_provider, 'label', 'ACP')
  ui.SetMeta(label, status, context.FormatSelectionBadge(selection), active_cwd)
enddef

def CaptureSource(): void
  var cur = bufnr('%')
  var bt = getbufvar(cur, '&buftype', '')
  if empty(bt)
    source_buf = cur
    active_cwd = context.ProjectRoot(cur)
  elseif empty(active_cwd)
    active_cwd = getcwd()
  endif
enddef

def EnsureClient(): acp.AcpClient
  if empty(active_provider)
    active_provider = providers.Default()
  endif
  if empty(active_cwd)
    active_cwd = getcwd()
  endif
  if client != null_object && client.IsAlive() && client.cwd ==# active_cwd && client.provider.id ==# active_provider.id
    return client
  endif
  if client != null_object
    client.Stop()
  endif

  var cbs = {
    on_chunk: (chunk) => {
      SyncMeta('✍️ Writing…')
      ui.AppendChunk(chunk)
    },
    on_thought: (chunk) => {
      SyncMeta('💭 Thinking…')
      ui.AppendThought(chunk)
    },
    on_status: (st) => {
      SyncMeta(st)
    },
    on_tool: (title, kind, _input) => {
      var emoji = ui.ToolEmoji(title, kind)
      SyncMeta(emoji .. ' ' .. ui.Truncate(title, 36))
      ui.AppendTool(title, kind)
    },
    on_tool_done: () => {
      silent! checktime
    },
    on_permission: (req_id, params) => {
      HandlePermission(req_id, params)
    },
    on_error: (msg) => {
      busy = false
      SyncMeta('❌ Error')
      ui.AppendNote('❌', msg)
    },
    on_exit: (_code, detail) => {
      busy = false
      SyncMeta('⏸️ Stopped')
      if !empty(detail)
        ui.AppendNote('ℹ️', detail)
      endif
    },
  }
  client = acp.AcpClient.new(active_provider, active_cwd, cbs)
  return client
enddef

def HandlePermission(req_id: any, params: dict<any>): void
  var options = get(params, 'options', [])
  var tc = get(params, 'toolCall', {})
  var title = type(tc) == v:t_dict ? config.Str(get(tc, 'title', 'action')) : 'action'

  if config.PermissionsMode() ==# 'auto'
    if client != null_object
      client.ReplyPermission(req_id, options, 'allow_always')
    endif
    return
  endif

  ui.AskPermission(title, (decision) => {
    if client != null_object
      client.ReplyPermission(req_id, options, decision)
    endif
  })
enddef

export def Toggle(use_range: bool = false, line1: number = 0, line2: number = 0): void
  EnsureInit()
  CaptureSource()
  if use_range && line1 > 0 && line2 > 0
    selection = context.CaptureSelection(source_buf, line1, line2)
    SyncMeta(busy ? '⏳ Working…' : '✅ Ready')
    ui.Open(true)
    return
  endif

  if ui.IsOpen()
    ui.Close()
  else
    SyncMeta(busy ? '⏳ Working…' : '✅ Ready')
    ui.Open(true)
  endif
enddef

export def Ask(prompt: string, use_range: bool = false, line1: number = 0, line2: number = 0): void
  EnsureInit()
  CaptureSource()
  if use_range && line1 > 0 && line2 > 0
    selection = context.CaptureSelection(source_buf, line1, line2)
  endif
  SyncMeta(busy ? '⏳ Working…' : '✅ Ready')
  ui.Open(true)
  if !empty(trim(prompt))
    Send(trim(prompt))
  endif
enddef

export def Send(user_text: string): void
  EnsureInit()
  if empty(trim(user_text))
    return
  endif
  if busy
    ui.AppendNote('ℹ️', 'A turn is already running (<C-c> to cancel).')
    return
  endif

  var prior_entries = needs_replay_context ? ui.GetEntries() : []
  var built = context.BuildPrompt(user_text, selection, source_buf, active_cwd)
  ui.AppendUserMessage(user_text, built.refs)
  PersistCurrentSession()
  # Clear one-shot visual selection once sent
  selection = {}
  busy = true
  SyncMeta('🔌 Connecting…')

  var c = EnsureClient()
  if !empty(resume_acp_session_id) && empty(c.session_id)
    c.SetResumeSession(resume_acp_session_id)
  endif

  c.EnsureReady(() => {
    var prompt_text = built.prompt
    if needs_replay_context
      needs_replay_context = false
      resume_acp_session_id = ''
      if !c.resumed
        var recap = BuildReplayTranscript(prior_entries)
        if !empty(recap)
          prompt_text = recap .. prompt_text
        endif
      endif
    endif
    c.Prompt(prompt_text, (_res) => {
      busy = false
      ui.EndStream()
      SyncMeta('✅ Ready')
      PersistCurrentSession()
      silent! checktime
    }, (err) => {
      busy = false
      ui.EndStream()
      SyncMeta('❌ Error')
      ui.AppendNote('❌', err)
      PersistCurrentSession()
    })
  }, (err) => {
    busy = false
    ui.EndStream()
    SyncMeta('❌ Error')
    ui.AppendNote('❌', err)
    PersistCurrentSession()
  })
enddef

export def Cancel(): void
  if client != null_object && busy
    client.Cancel()
    busy = false
    ui.EndStream()
    SyncMeta('⏹️ Cancelled')
    ui.AppendNote('⏹️', 'Turn cancelled.')
    PersistCurrentSession()
  endif
enddef

export def NewSession(): void
  EnsureInit()
  CaptureSource()
  PersistCurrentSession()
  if client != null_object
    client.Stop()
    client = null_object
  endif
  busy = false
  selection = {}
  current_session_id = ''
  current_created_at = 0
  resume_acp_session_id = ''
  needs_replay_context = false
  SyncMeta('✅ Ready')
  ui.ClearChat()
  if !ui.IsOpen()
    ui.Open(true)
  endif
enddef

export def OpenSession(id: string): bool
  EnsureInit()
  var rec = history.Load(id)
  if empty(rec)
    return false
  endif
  if busy
    Cancel()
  endif
  if !empty(current_session_id) && current_session_id !=# id
    PersistCurrentSession()
  endif
  if client != null_object
    client.Stop()
    client = null_object
  endif

  current_session_id = config.Str(rec.id)
  current_created_at = str2nr(string(get(rec, 'created_at', localtime())))
  var saved_cwd = config.Str(get(rec, 'cwd', ''))
  if !empty(saved_cwd) && isdirectory(saved_cwd)
    active_cwd = saved_cwd
  else
    CaptureSource()
  endif
  var saved_pid = config.Str(get(rec, 'provider_id', ''))
  if !empty(saved_pid)
    var found = providers.Get(saved_pid)
    if !empty(found)
      active_provider = found
    endif
  endif

  resume_acp_session_id = config.Str(get(rec, 'acp_session_id', ''))
  needs_replay_context = true
  busy = false
  selection = {}
  SyncMeta('✅ Ready')
  var entries = get(rec, 'entries', [])
  ui.SetEntries(type(entries) == v:t_list ? entries : [])
  if !ui.IsOpen()
    ui.Open(true)
  endif
  return true
enddef

export def PickSession(): number
  EnsureInit()
  CaptureSource()
  PersistCurrentSession()
  var sessions = history.List(30)
  return ui.PickSession(
    sessions,
    current_session_id,
    (picked_id) => {
      OpenSession(picked_id)
    },
    (del_id) => {
      history.Delete(del_id)
      if del_id ==# current_session_id
        current_session_id = ''
        current_created_at = 0
      endif
    },
    () => {
      NewSession()
    }
  )
enddef

export def CurrentSessionId(): string
  return current_session_id
enddef

export def ToggleMode(): void
  EnsureInit()
  CaptureSource()
  SyncMeta(busy ? '⏳ Working…' : '✅ Ready')
  ui.ToggleMode()
enddef

export def ToggleActivity(): void
  EnsureInit()
  ui.ToggleActivity()
enddef

export def ClearContext(): void
  selection = {}
  SyncMeta(busy ? '⏳ Working…' : '✅ Ready')
enddef

export def SwitchProvider(id: string): void
  EnsureInit()
  var found = providers.Get(id)
  if empty(found)
    echohl ErrorMsg
    echomsg 'aivim: unknown provider "' .. id .. '"'
    echohl None
    return
  endif
  if client != null_object
    client.Stop()
    client = null_object
  endif
  active_provider = found
  busy = false
  SyncMeta('✅ Ready')
  if ui.IsOpen()
    ui.AppendNote('🔄', 'Switched provider to ' .. found.label .. ' (' .. found.id .. ')')
  else
    echomsg 'aivim: active provider -> ' .. found.label
  endif
enddef

export def PickProvider(): void
  EnsureInit()
  var all = providers.List()
  var cur_id = get(active_provider, 'id', '')
  ui.PickProvider(all, cur_id, (picked_id) => {
    SwitchProvider(picked_id)
  })
enddef

export def GetClient(): acp.AcpClient
  return client
enddef

export def GetActiveProvider(): dict<any>
  EnsureInit()
  return active_provider
enddef
