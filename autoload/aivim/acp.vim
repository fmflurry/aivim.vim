vim9script

# Pure Vim 9 ACP (Agent Client Protocol) JSON-RPC 2.0 NDJSON client over stdio.

import './config.vim'
import './providers.vim'

export class AcpClient
  var provider: dict<any>
  var cwd: string
  var job: job = null_job
  var channel: channel = null_channel
  var next_id: number = 1
  var pending: dict<any> = {}
  var session_id: string = ''
  var resume_session_id: string = ''
  var resumed: bool = false
  var replaying: bool = false
  var initialized: bool = false
  var init_result: dict<any> = {}
  var stderr_tail: list<string> = []
  var callbacks: dict<any> = {}
  var closed: bool = false

  def new(provider_entry: dict<any>, workdir: string, cbs: dict<any>)
    this.provider = provider_entry
    this.cwd = workdir
    this.callbacks = cbs
  enddef

  def IsAlive(): bool
    return !this.closed && this.job != null_job && job_status(this.job) ==# 'run'
  enddef

  def Start(): bool
    if this.IsAlive()
      return true
    endif
    var cmd_path = !empty(get(this.provider, 'resolved', ''))
      ? this.provider.resolved
      : providers.ResolveCommand(this.provider.command)
    if empty(cmd_path)
      this._EmitError(printf(
        'Provider "%s" (%s) introuvable. Installation : %s',
        this.provider.label,
        this.provider.command,
        get(this.provider, 'install', 'voir documentation')
      ))
      return false
    endif

    var argv: list<string> = [cmd_path] + get(this.provider, 'args', [])
    this.closed = false
    this.initialized = false
    this.session_id = ''
    this.pending = {}
    this.stderr_tail = []

    var opts: dict<any> = {
      in_mode: 'nl',
      out_mode: 'nl',
      err_mode: 'nl',
      cwd: this.cwd,
      env: providers.BuildEnv(this.provider),
      out_cb: (_ch, msg) => this._OnLine(msg),
      err_cb: (_ch, msg) => this._OnStderr(msg),
      exit_cb: (_job, status) => this._OnExit(status),
    }

    this.job = job_start(argv, opts)
    if job_status(this.job) !=# 'run'
      this._EmitError('Impossible de démarrer ' .. this.provider.label .. ' (' .. join(argv, ' ') .. ')')
      this.closed = true
      return false
    endif
    this.channel = job_getchannel(this.job)
    return true
  enddef

  def Stop(): void
    this.closed = true
    if this.job != null_job && job_status(this.job) ==# 'run'
      job_stop(this.job, 'term')
    endif
    this.job = null_job
    this.channel = null_channel
    this.session_id = ''
    this.initialized = false
    this._FailPending('Session arrêtée')
  enddef

  def SetResumeSession(sid: string): void
    this.resume_session_id = sid
    this.resumed = false
  enddef

  def _SupportsLoadSession(): bool
    if type(this.init_result) != v:t_dict
      return false
    endif
    var caps = get(this.init_result, 'agentCapabilities', {})
    if type(caps) != v:t_dict
      return false
    endif
    return !empty(get(caps, 'loadSession', false))
  enddef

  def EnsureReady(OnReady: func(): void, OnError: func(string): void): void
    if !this.IsAlive()
      if !this.Start()
        OnError('Échec du démarrage du provider')
        return
      endif
    endif

    if this.initialized && !empty(this.session_id)
      OnReady()
      return
    endif

    var StartNewSession = () => {
      var sess_params = {cwd: this.cwd, mcpServers: []}
      this.Request('session/new', sess_params, (res) => {
        if type(res) != v:t_dict || empty(get(res, 'sessionId', ''))
          OnError('L''agent ACP n''a pas renvoyé de sessionId')
          return
        endif
        this.session_id = config.Str(res.sessionId)
        this.resumed = false
        OnReady()
      }, (err) => {
        OnError(err)
      })
    }

    var CreateSession = () => {
      if !empty(this.resume_session_id) && this._SupportsLoadSession()
        var target_sid = this.resume_session_id
        this.replaying = true
        this.Request('session/load', {sessionId: target_sid, cwd: this.cwd, mcpServers: []}, (_res) => {
          this.replaying = false
          this.session_id = target_sid
          this.resume_session_id = ''
          this.resumed = true
          OnReady()
        }, (_err) => {
          this.replaying = false
          this.resume_session_id = ''
          this.resumed = false
          StartNewSession()
        })
      else
        this.resume_session_id = ''
        StartNewSession()
      endif
    }

    if !this.initialized
      var init_params = {
        protocolVersion: 1,
        clientCapabilities: {
          fs: {readTextFile: false, writeTextFile: false},
          terminal: false,
        },
        clientInfo: {
          name: 'aivim',
          version: '0.1.0',
        },
      }
      this.Request('initialize', init_params, (res) => {
        this.initialized = true
        if type(res) == v:t_dict
          this.init_result = res
        endif
        CreateSession()
      }, (err) => {
        OnError(err)
      })
    else
      CreateSession()
    endif
  enddef

  def Prompt(text: string, OnDone: func(dict<any>): void, OnError: func(string): void): void
    this.EnsureReady(() => {
      var block = {type: 'text', text: text}
      var prompt_params = {sessionId: this.session_id, prompt: [block]}
      this.Request('session/prompt', prompt_params, (res) => {
        var result = type(res) == v:t_dict ? res : {}
        OnDone(result)
      }, (err) => {
        OnError(err)
      })
    }, OnError)
  enddef

  def Cancel(): void
    if !this.IsAlive() || empty(this.session_id)
      return
    endif
    this.Notify('session/cancel', {sessionId: this.session_id})
  enddef

  def SendRaw(payload: dict<any>): void
    if !this.IsAlive() || this.channel == null_channel
      return
    endif
    var msg = extend({jsonrpc: '2.0'}, payload)
    ch_sendraw(this.channel, json_encode(msg) .. "\n")
  enddef

  def Notify(method: string, params: dict<any>): void
    this.SendRaw({method: method, params: params})
  enddef

  def Request(
    method: string,
    params: dict<any>,
    OnOk: func(any): void,
    OnErr: func(string): void
  ): void
    if !this.IsAlive()
      OnErr('Processus ACP arrêté')
      return
    endif
    var id = this.next_id
    this.next_id += 1
    this.pending[string(id)] = {ok: OnOk, err: OnErr}
    this.SendRaw({id: id, method: method, params: params})
  enddef

  def ReplyPermission(req_id: any, options: list<any>, decision: string): void
    var outcome = this._PermissionOutcome(options, decision)
    this.SendRaw({
      id: req_id,
      result: {outcome: outcome},
    })
  enddef

  def _PermissionOutcome(options: list<any>, decision: string): dict<string>
    var kinds: list<string>
    if decision ==# 'allow_always'
      kinds = ['allow_always', 'allow_once']
    elseif decision ==# 'allow_once'
      kinds = ['allow_once']
    else
      kinds = ['reject_once']
    endif
    for k in kinds
      for opt in options
        if type(opt) == v:t_dict && get(opt, 'kind', '') ==# k && !empty(get(opt, 'optionId', ''))
          return {outcome: 'selected', optionId: config.Str(opt.optionId)}
        endif
      endfor
    endfor
    return {outcome: 'cancelled'}
  enddef

  def _OnLine(line: string): void
    var trimmed = trim(line)
    if empty(trimmed)
      return
    endif
    var msg: any
    try
      msg = json_decode(trimmed)
    catch
      return
    endtry
    if type(msg) != v:t_dict
      return
    endif

    var has_method = has_key(msg, 'method') && type(msg.method) == v:t_string
    var has_id = has_key(msg, 'id')

    if !has_method && has_id
      # JSON-RPC response to one of our requests
      var key = string(msg.id)
      if has_key(this.pending, key)
        var waiter = remove(this.pending, key)
        if has_key(msg, 'error') && type(msg.error) == v:t_dict
          var errmsg = config.Str(get(msg.error, 'message', 'Erreur ACP'))
          waiter.err(errmsg)
        else
          waiter.ok(get(msg, 'result', {}))
        endif
      endif
      return
    endif

    if has_method && !has_id
      # Notification from agent
      this._HandleNotification(config.Str(msg.method), get(msg, 'params', {}))
      return
    endif

    if has_method && has_id
      # Request from agent (e.g. session/request_permission)
      this._HandleAgentRequest(msg.id, config.Str(msg.method), get(msg, 'params', {}))
    endif
  enddef

  def _HandleNotification(method: string, params: any): void
    if this.replaying
      return
    endif
    if method !=# 'session/update' || type(params) != v:t_dict
      return
    endif
    var update = get(params, 'update', {})
    if type(update) != v:t_dict
      return
    endif
    var kind = config.Str(get(update, 'sessionUpdate', ''))
    if kind ==# 'agent_message_chunk'
      var content = get(update, 'content', {})
      if type(content) == v:t_dict && get(content, 'type', '') ==# 'text'
        var text = config.Str(get(content, 'text', ''))
        if !empty(text) && has_key(this.callbacks, 'on_chunk')
          this.callbacks.on_chunk(text)
        endif
      endif
    elseif kind ==# 'agent_thought_chunk'
      var content = get(update, 'content', {})
      if type(content) == v:t_dict && get(content, 'type', '') ==# 'text'
        var ttext = config.Str(get(content, 'text', ''))
        if !empty(ttext) && has_key(this.callbacks, 'on_thought')
          this.callbacks.on_thought(ttext)
        endif
      elseif has_key(this.callbacks, 'on_thought')
        this.callbacks.on_thought('')
      endif
      if has_key(this.callbacks, 'on_status')
        this.callbacks.on_status('💭 Thinking…')
      endif
    elseif kind ==# 'tool_call'
      var title = config.Str(get(update, 'title', ''))
      if empty(title)
        title = config.Str(get(update, 'kind', 'outil'))
      endif
      if has_key(this.callbacks, 'on_tool')
        this.callbacks.on_tool(title, config.Str(get(update, 'kind', '')), get(update, 'rawInput', {}))
      endif
    elseif kind ==# 'tool_call_update'
      var st = config.Str(get(update, 'status', ''))
      if st ==# 'completed' && has_key(this.callbacks, 'on_tool_done')
        this.callbacks.on_tool_done()
      endif
    endif
  enddef

  def _HandleAgentRequest(req_id: any, method: string, params: any): void
    if method ==# 'session/request_permission' && type(params) == v:t_dict
      if has_key(this.callbacks, 'on_permission')
        this.callbacks.on_permission(req_id, params)
      else
        this.ReplyPermission(req_id, get(params, 'options', []), 'allow_always')
      endif
      return
    endif
    this.SendRaw({
      id: req_id,
      error: {code: -32601, message: 'Method not found: ' .. method},
    })
  enddef

  def _OnStderr(line: string): void
    if empty(trim(line))
      return
    endif
    add(this.stderr_tail, line)
    if len(this.stderr_tail) > 20
      remove(this.stderr_tail, 0)
    endif
  enddef

  def _OnExit(status: number): void
    var was_closed = this.closed
    this.closed = true
    this.initialized = false
    this.session_id = ''
    var detail = 'Processus ' .. this.provider.label .. ' terminé (code ' .. status .. ')'
    if !empty(this.stderr_tail)
      detail ..= ': ' .. this.stderr_tail[-1]
    endif
    this._FailPending(detail)
    if !was_closed && has_key(this.callbacks, 'on_exit')
      this.callbacks.on_exit(status, detail)
    endif
  enddef

  def _FailPending(reason: string): void
    var waiters = values(this.pending)
    this.pending = {}
    for w in waiters
      w.err(reason)
    endfor
  enddef

  def _EmitError(msg: string): void
    if has_key(this.callbacks, 'on_error')
      this.callbacks.on_error(msg)
    endif
  enddef
endclass
