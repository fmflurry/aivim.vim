vim9script

# Context capture (visual selection), project file index, @current & @{file} resolver.

import './config.vim'

var file_cache: dict<any> = {}
const CACHE_TTL_SEC = 10

export def ProjectRoot(bufnr: number = -1): string
  var start_dir = getcwd()
  if bufnr > 0 && bufexists(bufnr)
    var bname = bufname(bufnr)
    if !empty(bname) && getbufvar(bufnr, '&buftype', '') ==# ''
      var dir = fnamemodify(fnamemodify(bname, ':p'), ':h')
      if isdirectory(dir)
        start_dir = dir
      endif
    endif
  endif

  var git_dir = finddir('.git', start_dir .. ';')
  if !empty(git_dir)
    return fnamemodify(git_dir, ':p:h:h')
  endif
  var git_file = findfile('.git', start_dir .. ';')
  if !empty(git_file)
    return fnamemodify(git_file, ':p:h')
  endif
  return start_dir
enddef

export def RelativePath(fullpath: string, cwd: string): string
  if empty(fullpath)
    return ''
  endif
  var abs_file = fnamemodify(fullpath, ':p')
  var abs_cwd = fnamemodify(cwd, ':p')
  if abs_cwd !~# '/$'
    abs_cwd ..= '/'
  endif
  if stridx(abs_file, abs_cwd) == 0
    return substitute(strpart(abs_file, strlen(abs_cwd)), '^/\+', '', '')
  endif
  return fnamemodify(abs_file, ':~:.')
enddef

export def ProjectFiles(cwd: string, force: bool = false): list<string>
  var now = localtime()
  if !force && has_key(file_cache, cwd) && (now - file_cache[cwd].ts) < CACHE_TTL_SEC
    return file_cache[cwd].files
  endif

  var files: list<string> = []
  var esc_cwd = shellescape(cwd)
  if executable('git') && isdirectory(cwd .. '/.git') || filereadable(cwd .. '/.git')
    var out = systemlist('git -C ' .. esc_cwd .. ' ls-files --cached --others --exclude-standard 2>/dev/null')
    if v:shell_error == 0
      files = filter(out, (_, v) => !empty(v))
    endif
  endif

  if empty(files) && executable('rg')
    var out = systemlist('rg --files --hidden --glob "!.git/*" ' .. esc_cwd .. ' 2>/dev/null')
    if v:shell_error == 0
      files = map(filter(out, (_, v) => !empty(v)), (_, v) => RelativePath(v, cwd))
    endif
  endif

  if empty(files)
    var raw = globpath(cwd, '**/*', false, true)
    for p in raw
      if filereadable(p) && p !~# '/\.git/' && p !~# '/node_modules/'
        add(files, RelativePath(p, cwd))
      endif
    endfor
  endif

  file_cache[cwd] = {ts: now, files: files}
  return files
enddef

export def FuzzyCandidates(cwd: string, query: string, limit: number = 25): list<dict<string>>
  var results: list<dict<string>> = []
  var q = substitute(query, '^{', '', '')

  if empty(q) || !empty(matchfuzzy(['current'], q))
    add(results, {
      word: '@current',
      abbr: '@current',
      menu: '[buffer actif]',
      kind: 'B',
    })
  endif

  var files = ProjectFiles(cwd)
  var matched: list<string>
  if empty(q)
    matched = files[: limit - 1]
  else
    matched = matchfuzzy(files, q, {limit: limit})
  endif

  for f in matched
    add(results, {
      word: '@{' .. f .. '}',
      abbr: f,
      menu: '[file]',
      kind: 'F',
    })
  endfor
  return results
enddef

export def CaptureSelection(bufnr: number, line1: number, line2: number): dict<any>
  if bufnr <= 0 || !bufexists(bufnr)
    return {}
  endif
  var cwd = ProjectRoot(bufnr)
  var fullpath = fnamemodify(bufname(bufnr), ':p')
  var relpath = RelativePath(fullpath, cwd)
  if empty(relpath)
    relpath = '[No Name]'
  endif
  var l1 = max([1, min([line1, line2])])
  var l2 = max([line1, line2])
  var lines = getbufline(bufnr, l1, l2)
  if empty(lines)
    return {}
  endif
  return {
    bufnr: bufnr,
    file: fullpath,
    relpath: relpath,
    filetype: getbufvar(bufnr, '&filetype', ''),
    start_line: l1,
    end_line: l2,
    line_count: len(lines),
    text: join(lines, "\n"),
  }
enddef

export def FormatSelectionBadge(sel: dict<any>): string
  if empty(sel)
    return ''
  endif
  return printf('%s:L%d-L%d (%dL)', sel.relpath, sel.start_line, sel.end_line, sel.line_count)
enddef

def ReadFileSnippet(path: string, bufnr: number = -1): dict<any>
  var lines: list<string> = []
  if bufnr > 0 && bufexists(bufnr)
    lines = getbufline(bufnr, 1, '$')
  elseif filereadable(path)
    lines = readfile(path)
  else
    return {ok: false, error: 'introuvable'}
  endif

  var max_lines = config.MaxFileLines()
  var max_bytes = config.MaxFileBytes()
  var total = len(lines)
  var truncated = false
  if total > max_lines
    lines = lines[: max_lines - 1]
    truncated = true
  endif

  var numbered: list<string> = []
  var bytes = 0
  for i in range(len(lines))
    var entry = printf('%4d | %s', i + 1, lines[i])
    bytes += strlen(entry) + 1
    if bytes > max_bytes
      truncated = true
      break
    endif
    add(numbered, entry)
  endfor

  return {
    ok: true,
    content: join(numbered, "\n"),
    total_lines: total,
    shown_lines: len(numbered),
    truncated: truncated,
  }
enddef

export def ExtractMentions(text: string): dict<any>
  var has_current = text =~# '\(^\|[ \t\n(,;:]\)@current\($\|[ \t\n),;:!?]\)'
  var files: list<string> = []
  var seen: dict<bool> = {}
  var pos = 0
  while true
    var m = matchstrpos(text, '@{\([^}]\+\)}', pos)
    if m[1] < 0
      break
    endif
    var raw = substitute(m[0], '^@{\(.*\)}$', '\1', '')
    if !empty(raw) && !has_key(seen, raw)
      seen[raw] = true
      add(files, raw)
    endif
    pos = m[2]
  endwhile
  return {current: has_current, files: files}
enddef

export def BuildPrompt(
  user_text: string,
  selection: dict<any>,
  source_buf: number,
  cwd: string
): dict<any>
  var blocks: list<string> = []
  var resolved_refs: list<string> = []

  if !empty(selection)
    var lang = get(selection, 'filetype', '')
    add(blocks, printf(
      "### Selected code (%s, lines %d-%d)\n```%s\n%s\n```",
      selection.relpath,
      selection.start_line,
      selection.end_line,
      lang,
      selection.text
    ))
    add(resolved_refs, FormatSelectionBadge(selection))
  endif

  var mentions = ExtractMentions(user_text)
  var added_paths: dict<bool> = {}

  if mentions.current && source_buf > 0 && bufexists(source_buf)
    var bname = bufname(source_buf)
    var full = empty(bname) ? '' : fnamemodify(bname, ':p')
    var rel = empty(full) ? '[current buffer]' : RelativePath(full, cwd)
    var ft = getbufvar(source_buf, '&filetype', '')
    var snippet = ReadFileSnippet(full, source_buf)
    if snippet.ok
      var note = snippet.truncated
        ? printf(' (truncated: %d/%d lines)', snippet.shown_lines, snippet.total_lines)
        : ''
      add(blocks, printf("### Current file (@current: %s%s)\n```%s\n%s\n```", rel, note, ft, snippet.content))
      add(resolved_refs, '@current -> ' .. rel)
      if !empty(rel)
        added_paths[rel] = true
      endif
    endif
  endif

  for rel in mentions.files
    if has_key(added_paths, rel)
      continue
    endif
    var full = rel[0] ==# '/' ? rel : (cwd .. '/' .. rel)
    var bnr = bufnr(full)
    var snippet = ReadFileSnippet(full, bnr)
    if snippet.ok
      var ext = fnamemodify(rel, ':e')
      var note = snippet.truncated
        ? printf(' (truncated: %d/%d lines)', snippet.shown_lines, snippet.total_lines)
        : ''
      add(blocks, printf("### File (%s%s)\n```%s\n%s\n```", rel, note, ext, snippet.content))
      add(resolved_refs, '@{' .. rel .. '}')
      added_paths[rel] = true
    else
      add(blocks, printf("### File (%s): not found on disk", rel))
    endif
  endfor

  var full_prompt = empty(blocks)
    ? user_text
    : join(blocks, "\n\n") .. "\n\n### Request\n" .. user_text

  return {
    prompt: full_prompt,
    refs: resolved_refs,
  }
enddef
