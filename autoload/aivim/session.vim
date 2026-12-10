vim9script

# Session orchestrator connecting UI, Context, Providers, and ACP client.

import './config.vim'
import './providers.vim'
import './acp.vim'
import './context.vim'
import './ui.vim'

var client: acp.AcpClient = null_object
var active_provider: dict<any> = {}
var active_cwd: string = ''
var source_buf: number = -1
var selection: dict<any> = {}
var busy: bool = false
var initialized_ui: bool = false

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
  })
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

  var built = context.BuildPrompt(user_text, selection, source_buf, active_cwd)
  ui.AppendUserMessage(user_text, built.refs)
  # Clear one-shot visual selection once sent
  selection = {}
  busy = true
  SyncMeta('🔌 Connecting…')

  var c = EnsureClient()
  c.Prompt(built.prompt, (_res) => {
    busy = false
    ui.EndStream()
    SyncMeta('✅ Ready')
    silent! checktime
  }, (err) => {
    busy = false
    ui.EndStream()
    SyncMeta('❌ Error')
    ui.AppendNote('❌', err)
  })
enddef

export def Cancel(): void
  if client != null_object && busy
    client.Cancel()
    busy = false
    ui.EndStream()
    SyncMeta('⏹️ Cancelled')
    ui.AppendNote('⏹️', 'Turn cancelled.')
  endif
enddef

export def NewSession(): void
  EnsureInit()
  CaptureSource()
  if client != null_object
    client.Stop()
    client = null_object
  endif
  busy = false
  selection = {}
  SyncMeta('✅ Ready')
  ui.ClearChat()
  if !ui.IsOpen()
    ui.Open(true)
  endif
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
