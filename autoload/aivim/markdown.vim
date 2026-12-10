vim9script

# Native Vim 9 Markdown interpreter & text-property renderer for aivim.vim.
# Converts Markdown text into clean display lines (without raw syntax noise)
# and attaches Vim 9 text properties for rich styling in both vsplit and popup UIs.

var initialized: bool = false

const PROP_DEFS: list<list<any>> = [
  ['aivim_md_h1', 'AivimMdH1', true],
  ['aivim_md_h2', 'AivimMdH2', true],
  ['aivim_md_h3', 'AivimMdH3', true],
  ['aivim_md_h4', 'AivimMdH4', true],
  ['aivim_md_bold', 'AivimMdBold', true],
  ['aivim_md_italic', 'AivimMdItalic', true],
  ['aivim_md_bold_italic', 'AivimMdBoldItalic', true],
  ['aivim_md_strike', 'AivimMdStrike', true],
  ['aivim_md_code', 'AivimMdCode', false],
  ['aivim_md_code_fence', 'AivimMdCodeFence', false],
  ['aivim_md_code_border', 'AivimMdCodeBorder', false],
  ['aivim_md_code_block', 'AivimMdCodeBlock', true],
  ['aivim_md_quote_bar', 'AivimMdQuoteBar', false],
  ['aivim_md_quote_text', 'AivimMdQuoteText', true],
  ['aivim_md_bullet', 'AivimMdBullet', false],
  ['aivim_md_link_text', 'AivimMdLinkText', true],
  ['aivim_md_link_url', 'AivimMdLinkUrl', false],
  ['aivim_md_rule', 'AivimMdRule', false],
  ['aivim_md_table_border', 'AivimMdTableBorder', false],
  ['aivim_md_table_header', 'AivimMdTableHeader', true],
  ['aivim_md_check_done', 'AivimMdCheckDone', false],
  ['aivim_md_check_todo', 'AivimMdCheckTodo', false],
  ['aivim_md_role_user', 'AivimMdRoleUser', true],
  ['aivim_md_role_assistant', 'AivimMdRoleAssistant', true],
  ['aivim_md_meta', 'AivimMdMeta', true],
  ['aivim_md_activity', 'AivimMdActivity', true],
]

export def EnsureHighlights(): void
  if initialized
    return
  endif
  initialized = true

  var is_light = &background ==# 'light'

  if is_light
    highlight default AivimMdH1 cterm=bold,underline gui=bold,underline ctermfg=25 guifg=#1d4ed8
    highlight default AivimMdH2 cterm=bold gui=bold ctermfg=31 guifg=#0369a1
    highlight default AivimMdH3 cterm=bold gui=bold ctermfg=28 guifg=#15803d
    highlight default AivimMdH4 cterm=bold gui=bold ctermfg=130 guifg=#b45309
    highlight default AivimMdCode ctermfg=166 ctermbg=254 guifg=#c2410c guibg=#e5e7eb
    highlight default AivimMdCodeFence cterm=bold gui=bold ctermfg=31 guifg=#0369a1
    highlight default AivimMdCodeBorder ctermfg=248 guifg=#9ca3af
    highlight default AivimMdCodeBlock ctermfg=236 guifg=#1f2937
    highlight default AivimMdQuoteBar ctermfg=31 guifg=#0284c7
    highlight default AivimMdQuoteText cterm=italic gui=italic ctermfg=242 guifg=#4b5563
    highlight default AivimMdBullet cterm=bold gui=bold ctermfg=31 guifg=#0284c7
    highlight default AivimMdLinkText cterm=underline gui=underline ctermfg=25 guifg=#1d4ed8
    highlight default AivimMdLinkUrl ctermfg=245 guifg=#6b7280
    highlight default AivimMdRule ctermfg=248 guifg=#9ca3af
    highlight default AivimMdTableBorder ctermfg=248 guifg=#9ca3af
    highlight default AivimMdTableHeader cterm=bold gui=bold ctermfg=31 guifg=#0369a1
    highlight default AivimMdCheckDone ctermfg=28 guifg=#15803d
    highlight default AivimMdCheckTodo ctermfg=245 guifg=#6b7280
    highlight default AivimMdRoleUser cterm=bold gui=bold ctermfg=130 guifg=#b45309
    highlight default AivimMdRoleAssistant cterm=bold gui=bold ctermfg=25 guifg=#1d4ed8
    highlight default AivimMdMeta ctermfg=244 guifg=#6b7280
    highlight default AivimMdActivity cterm=italic gui=italic ctermfg=244 guifg=#6b7280
  else
    highlight default AivimMdH1 cterm=bold,underline gui=bold,underline ctermfg=111 guifg=#7aa2f7
    highlight default AivimMdH2 cterm=bold gui=bold ctermfg=117 guifg=#7dcfff
    highlight default AivimMdH3 cterm=bold gui=bold ctermfg=150 guifg=#9ece6a
    highlight default AivimMdH4 cterm=bold gui=bold ctermfg=222 guifg=#e0af68
    highlight default AivimMdCode ctermfg=215 ctermbg=236 guifg=#ff9e64 guibg=#292e42
    highlight default AivimMdCodeFence cterm=bold gui=bold ctermfg=117 guifg=#7dcfff
    highlight default AivimMdCodeBorder ctermfg=240 guifg=#565f89
    highlight default AivimMdCodeBlock ctermfg=252 guifg=#c0caf5
    highlight default AivimMdQuoteBar ctermfg=111 guifg=#7aa2f7
    highlight default AivimMdQuoteText cterm=italic gui=italic ctermfg=248 guifg=#a9b1d6
    highlight default AivimMdBullet cterm=bold gui=bold ctermfg=117 guifg=#7dcfff
    highlight default AivimMdLinkText cterm=underline gui=underline ctermfg=111 guifg=#7aa2f7
    highlight default AivimMdLinkUrl ctermfg=244 guifg=#565f89
    highlight default AivimMdRule ctermfg=240 guifg=#565f89
    highlight default AivimMdTableBorder ctermfg=240 guifg=#565f89
    highlight default AivimMdTableHeader cterm=bold gui=bold ctermfg=117 guifg=#7dcfff
    highlight default AivimMdCheckDone ctermfg=114 guifg=#9ece6a
    highlight default AivimMdCheckTodo ctermfg=245 guifg=#737aa2
    highlight default AivimMdRoleUser cterm=bold gui=bold ctermfg=222 guifg=#e0af68
    highlight default AivimMdRoleAssistant cterm=bold gui=bold ctermfg=117 guifg=#7dcfff
    highlight default AivimMdMeta ctermfg=245 guifg=#737aa2
    highlight default AivimMdActivity cterm=italic gui=italic ctermfg=245 guifg=#737aa2
  endif

  highlight default AivimMdBold cterm=bold gui=bold
  highlight default AivimMdItalic cterm=italic gui=italic
  highlight default AivimMdBoldItalic cterm=bold,italic gui=bold,italic
  highlight default AivimMdStrike cterm=strikethrough gui=strikethrough ctermfg=244 guifg=#737aa2

  for defn in PROP_DEFS
    var pname: string = defn[0]
    var hl: string = defn[1]
    var combine: bool = defn[2]
    if empty(prop_type_get(pname))
      prop_type_add(pname, {highlight: hl, combine: combine})
    endif
  endfor
enddef

# Parse inline markdown into {text: string, spans: list<dict<any>>}
# Each span is {col: 1-based byte col, len: byte length, type: prop_type_name}.
export def ParseInline(src: string): dict<any>
  var out = ''
  var spans: list<dict<any>> = []
  var n = strlen(src)
  var i = 0

  while i < n
    var ch = strpart(src, i, 1)

    # Backslash escape for markdown punctuation
    if ch ==# '\' && i + 1 < n && strpart(src, i + 1, 1) =~# '[\\`*_{}\[\]()#+\-.!~|]'
      out ..= strpart(src, i + 1, 1)
      i += 2
      continue
    endif

    # Inline code: `...` or ``...``
    if ch ==# '`'
      var ticks = 1
      while i + ticks < n && strpart(src, i + ticks, 1) ==# '`'
        ticks += 1
      endwhile
      var delim = repeat('`', ticks)
      var close_pos = stridx(src, delim, i + ticks)
      if close_pos > i + ticks
        var code_txt = strpart(src, i + ticks, close_pos - (i + ticks))
        if ticks > 1 && code_txt =~# '^ .* $'
          code_txt = strpart(code_txt, 1, strlen(code_txt) - 2)
        endif
        var start_col = strlen(out) + 1
        out ..= code_txt
        if strlen(code_txt) > 0
          add(spans, {col: start_col, len: strlen(code_txt), type: 'aivim_md_code'})
        endif
        i = close_pos + ticks
        continue
      endif
    endif

    # Link: [label](url) or image ![alt](url)
    if ch ==# '[' || (ch ==# '!' && i + 1 < n && strpart(src, i + 1, 1) ==# '[')
      var is_img = ch ==# '!'
      var open_b = is_img ? i + 1 : i
      var close_b = stridx(src, ']', open_b + 1)
      if close_b > open_b && close_b + 1 < n && strpart(src, close_b + 1, 1) ==# '('
        var close_p = stridx(src, ')', close_b + 2)
        if close_p > close_b + 2
          var label = strpart(src, open_b + 1, close_b - open_b - 1)
          var url = strpart(src, close_b + 2, close_p - close_b - 2)
          var display_label = empty(label) ? url : label
          if is_img
            display_label = '🖼 ' .. display_label
          endif
          var start_col = strlen(out) + 1
          out ..= display_label
          add(spans, {col: start_col, len: strlen(display_label), type: 'aivim_md_link_text'})
          if !empty(url) && url !=# label
            var u_start = strlen(out) + 1
            var u_str = ' (' .. url .. ')'
            out ..= u_str
            add(spans, {col: u_start, len: strlen(u_str), type: 'aivim_md_link_url'})
          endif
          i = close_p + 1
          continue
        endif
      endif
    endif

    # Bold + Italic: ***text***
    if strpart(src, i, 3) ==# '***' && i + 3 < n && strpart(src, i + 3, 1) !=# ' '
      var close_bi = stridx(src, '***', i + 3)
      if close_bi > i + 3
        var inner = ParseInline(strpart(src, i + 3, close_bi - (i + 3)))
        var base_offset = strlen(out)
        out ..= inner.text
        if strlen(inner.text) > 0
          add(spans, {col: base_offset + 1, len: strlen(inner.text), type: 'aivim_md_bold_italic'})
        endif
        for sp in inner.spans
          add(spans, {col: base_offset + sp.col, len: sp.len, type: sp.type})
        endfor
        i = close_bi + 3
        continue
      endif
    endif

    # Bold: **text** or __text__
    if (strpart(src, i, 2) ==# '**' || strpart(src, i, 2) ==# '__') && i + 2 < n && strpart(src, i + 2, 1) !=# ' '
      var delim2 = strpart(src, i, 2)
      var prev_ok = delim2 ==# '**' || i == 0 || strpart(src, i - 1, 1) !~# '[A-Za-z0-9_]'
      if prev_ok
        var close_b2 = stridx(src, delim2, i + 2)
        var next_ok = close_b2 > i + 2 && (delim2 ==# '**' || close_b2 + 2 >= n || strpart(src, close_b2 + 2, 1) !~# '[A-Za-z0-9_]')
        if next_ok
          var inner = ParseInline(strpart(src, i + 2, close_b2 - (i + 2)))
          var base_offset = strlen(out)
          out ..= inner.text
          if strlen(inner.text) > 0
            add(spans, {col: base_offset + 1, len: strlen(inner.text), type: 'aivim_md_bold'})
          endif
          for sp in inner.spans
            add(spans, {col: base_offset + sp.col, len: sp.len, type: sp.type})
          endfor
          i = close_b2 + 2
          continue
        endif
      endif
    endif

    # Strikethrough: ~~text~~
    if strpart(src, i, 2) ==# '~~' && i + 2 < n && strpart(src, i + 2, 1) !=# ' '
      var close_st = stridx(src, '~~', i + 2)
      if close_st > i + 2
        var inner = ParseInline(strpart(src, i + 2, close_st - (i + 2)))
        var base_offset = strlen(out)
        out ..= inner.text
        if strlen(inner.text) > 0
          add(spans, {col: base_offset + 1, len: strlen(inner.text), type: 'aivim_md_strike'})
        endif
        for sp in inner.spans
          add(spans, {col: base_offset + sp.col, len: sp.len, type: sp.type})
        endfor
        i = close_st + 2
        continue
      endif
    endif

    # Italic: *text* or _text_ (word-boundary safe for _ so snake_case stays intact)
    if (ch ==# '*' || ch ==# '_') && i + 1 < n && strpart(src, i + 1, 1) !=# ' ' && strpart(src, i + 1, 1) !=# ch
      var prev_ok = ch ==# '*' || i == 0 || strpart(src, i - 1, 1) !~# '[A-Za-z0-9_]'
      if prev_ok
        var close_it = stridx(src, ch, i + 1)
        var next_ok = close_it > i + 1 && strpart(src, close_it - 1, 1) !=# ' ' && (ch ==# '*' || close_it + 1 >= n || strpart(src, close_it + 1, 1) !~# '[A-Za-z0-9_]')
        if next_ok
          var inner = ParseInline(strpart(src, i + 1, close_it - (i + 1)))
          var base_offset = strlen(out)
          out ..= inner.text
          if strlen(inner.text) > 0
            add(spans, {col: base_offset + 1, len: strlen(inner.text), type: 'aivim_md_italic'})
          endif
          for sp in inner.spans
            add(spans, {col: base_offset + sp.col, len: sp.len, type: sp.type})
          endfor
          i = close_it + 1
          continue
        endif
      endif
    endif

    # Default: emit one byte (UTF-8 multi-byte sequences pass through intact)
    out ..= ch
    i += 1
  endwhile

  return {text: out, spans: spans}
enddef

def IsTableSeparator(line: string): bool
  var trimmed = trim(line)
  if empty(trimmed) || stridx(trimmed, '-') < 0
    return false
  endif
  return trimmed =~# '^|\?\s*:\?-\+:\?\s*\(|\s*:\?-\+:\?\s*\)*|\?$'
enddef

def SplitTableCells(line: string): list<string>
  var s = trim(line)
  if s =~# '^|'
    s = strpart(s, 1)
  endif
  if s =~# '|$'
    s = strpart(s, 0, strlen(s) - 1)
  endif
  var raw = split(s, '|', true)
  return map(raw, (_, c) => trim(c))
enddef

def RenderTable(raw_lines: list<string>, out_lines: list<string>, out_props: list<dict<any>>): void
  var parsed_rows: list<list<dict<any>>> = []
  var num_cols = 0

  for idx in range(len(raw_lines))
    if idx == 1
      continue
    endif
    var cells = SplitTableCells(raw_lines[idx])
    var row_parsed: list<dict<any>> = []
    for c in cells
      add(row_parsed, ParseInline(c))
    endfor
    if len(row_parsed) > num_cols
      num_cols = len(row_parsed)
    endif
    add(parsed_rows, row_parsed)
  endfor

  if num_cols == 0 || empty(parsed_rows)
    return
  endif

  var widths: list<number> = repeat([1], num_cols)
  for row in parsed_rows
    for c in range(len(row))
      var w = strdisplaywidth(row[c].text)
      if w > widths[c]
        widths[c] = w
      endif
    endfor
  endfor

  var MakeBorder = (left: string, mid: string, right: string): string => {
    var segs = map(copy(widths), (_, w) => repeat('─', w + 2))
    return left .. join(segs, mid) .. right
  }

  # Top border
  var top_b = MakeBorder('┌', '┬', '┐')
  add(out_lines, top_b)
  add(out_props, {lnum: len(out_lines), col: 1, len: strlen(top_b), type: 'aivim_md_table_border'})

  for r_idx in range(len(parsed_rows))
    var row = parsed_rows[r_idx]
    var line_text = ''
    var line_spans: list<dict<any>> = []

    for c in range(num_cols)
      var b_col = strlen(line_text) + 1
      line_text ..= '│ '
      add(line_spans, {col: b_col, len: strlen('│'), type: 'aivim_md_table_border'})

      var cell = c < len(row) ? row[c] : {text: '', spans: []}
      var cell_offset = strlen(line_text)
      line_text ..= cell.text
      if r_idx == 0 && strlen(cell.text) > 0
        add(line_spans, {col: cell_offset + 1, len: strlen(cell.text), type: 'aivim_md_table_header'})
      endif
      for sp in cell.spans
        add(line_spans, {col: cell_offset + sp.col, len: sp.len, type: sp.type})
      endfor

      var pad = widths[c] - strdisplaywidth(cell.text)
      line_text ..= repeat(' ', max([0, pad])) .. ' '
    endfor

    var end_col = strlen(line_text) + 1
    line_text ..= '│'
    add(line_spans, {col: end_col, len: strlen('│'), type: 'aivim_md_table_border'})

    add(out_lines, line_text)
    var lnum = len(out_lines)
    for sp in line_spans
      add(out_props, {lnum: lnum, col: sp.col, len: sp.len, type: sp.type})
    endfor

    # Header separator after first row
    if r_idx == 0 && len(parsed_rows) > 1
      var mid_b = MakeBorder('├', '┼', '┤')
      add(out_lines, mid_b)
      add(out_props, {lnum: len(out_lines), col: 1, len: strlen(mid_b), type: 'aivim_md_table_border'})
    endif
  endfor

  # Bottom border
  var bot_b = MakeBorder('└', '┴', '┘')
  add(out_lines, bot_b)
  add(out_props, {lnum: len(out_lines), col: 1, len: strlen(bot_b), type: 'aivim_md_table_border'})
enddef

# Render a Markdown string into {lines: list<string>, props: list<dict<any>>}
# Props have 1-based lnum relative to the returned lines list.
export def Render(text: string, max_width: number = 64): dict<any>
  EnsureHighlights()
  var raw = split(text, "\n", true)
  var out_lines: list<string> = []
  var out_props: list<dict<any>> = []
  var bar_width = max([24, min([60, max_width - 4])])

  var in_code = false
  var fence_char = '`'
  var i = 0
  var total = len(raw)

  while i < total
    var line = raw[i]

    # Inside fenced code block
    if in_code
      var close_pat = fence_char ==# '~' ? '^\s*\~\~\~\+\s*$' : '^\s*```\+\s*$'
      if line =~# close_pat
        var footer = '╰' .. repeat('─', bar_width)
        add(out_lines, footer)
        add(out_props, {lnum: len(out_lines), col: 1, len: strlen(footer), type: 'aivim_md_code_border'})
        in_code = false
      else
        var prefix = '│ '
        var code_line = prefix .. line
        add(out_lines, code_line)
        var lnum = len(out_lines)
        add(out_props, {lnum: lnum, col: 1, len: strlen('│'), type: 'aivim_md_code_border'})
        if strlen(line) > 0
          add(out_props, {lnum: lnum, col: strlen(prefix) + 1, len: strlen(line), type: 'aivim_md_code_block'})
        endif
      endif
      i += 1
      continue
    endif

    # Opening fenced code block: ```lang or ~~~lang
    var fence_m = matchlist(line, '^\s*\(```\+\|\~\~\~\+\)\s*\(.*\)$')
    if !empty(fence_m)
      in_code = true
      fence_char = fence_m[1][0]
      var lang = trim(fence_m[2])
      if empty(lang)
        var hdr = '╭' .. repeat('─', bar_width)
        add(out_lines, hdr)
        add(out_props, {lnum: len(out_lines), col: 1, len: strlen(hdr), type: 'aivim_md_code_border'})
      else
        var left = '╭─ '
        var mid = ' '
        var rem = max([4, bar_width - strdisplaywidth(lang) - 3])
        var right = repeat('─', rem)
        var hdr = left .. lang .. mid .. right
        add(out_lines, hdr)
        var lnum = len(out_lines)
        add(out_props, {lnum: lnum, col: 1, len: strlen(left), type: 'aivim_md_code_border'})
        add(out_props, {lnum: lnum, col: strlen(left) + 1, len: strlen(lang), type: 'aivim_md_code_fence'})
        add(out_props, {lnum: lnum, col: strlen(left) + strlen(lang) + strlen(mid) + 1, len: strlen(right), type: 'aivim_md_code_border'})
      endif
      i += 1
      continue
    endif

    # GFM Table detection: current line has '|', next line is separator
    if i + 1 < total && stridx(line, '|') >= 0 && IsTableSeparator(raw[i + 1])
      var tbl_lines: list<string> = [line, raw[i + 1]]
      var j = i + 2
      while j < total && stridx(raw[j], '|') >= 0 && !empty(trim(raw[j]))
        add(tbl_lines, raw[j])
        j += 1
      endwhile
      RenderTable(tbl_lines, out_lines, out_props)
      i = j
      continue
    endif

    # Horizontal rule: --- / *** / ___
    if line =~# '^\s*\(-\s*-\s*-\+\|\*\s*\*\s*\*\+\|_\s*_\s*_\+\)\s*$'
      var rule = repeat('─', bar_width)
      add(out_lines, rule)
      add(out_props, {lnum: len(out_lines), col: 1, len: strlen(rule), type: 'aivim_md_rule'})
      i += 1
      continue
    endif

    # Headings: # .. ######
    var h_m = matchlist(line, '^\s*\(#\{1,6}\)\s\+\(.*\)$')
    if !empty(h_m)
      var level = strlen(h_m[1])
      var h_type = level == 1 ? 'aivim_md_h1'
        : level == 2 ? 'aivim_md_h2'
        : level == 3 ? 'aivim_md_h3'
        : 'aivim_md_h4'
      var h_prefix = level == 1 ? '' : (level == 2 ? '▎ ' : '')
      var parsed = ParseInline(trim(h_m[2]))
      var full = h_prefix .. parsed.text
      add(out_lines, full)
      var lnum = len(out_lines)
      if strlen(full) > 0
        add(out_props, {lnum: lnum, col: 1, len: strlen(full), type: h_type})
      endif
      var p_off = strlen(h_prefix)
      for sp in parsed.spans
        add(out_props, {lnum: lnum, col: p_off + sp.col, len: sp.len, type: sp.type})
      endfor
      i += 1
      continue
    endif

    # Blockquotes: > text
    var q_m = matchlist(line, '^\s*\(>\+\)\s\?\(.*\)$')
    if !empty(q_m)
      var depth = strlen(q_m[1])
      var bars = repeat('│ ', depth)
      var parsed = ParseInline(q_m[2])
      var full = bars .. parsed.text
      add(out_lines, full)
      var lnum = len(out_lines)
      add(out_props, {lnum: lnum, col: 1, len: strlen(bars), type: 'aivim_md_quote_bar'})
      var b_off = strlen(bars)
      if strlen(parsed.text) > 0
        add(out_props, {lnum: lnum, col: b_off + 1, len: strlen(parsed.text), type: 'aivim_md_quote_text'})
      endif
      for sp in parsed.spans
        add(out_props, {lnum: lnum, col: b_off + sp.col, len: sp.len, type: sp.type})
      endfor
      i += 1
      continue
    endif

    # Task list: - [x] / - [ ]
    var task_m = matchlist(line, '^\(\s*\)[-*+]\s\+\[\([ xX]\)\]\s\+\(.*\)$')
    if !empty(task_m)
      var indent = task_m[1]
      var checked = tolower(task_m[2]) ==# 'x'
      var icon = checked ? '☑ ' : '☐ '
      var parsed = ParseInline(task_m[3])
      var full = indent .. icon .. parsed.text
      add(out_lines, full)
      var lnum = len(out_lines)
      var i_off = strlen(indent)
      add(out_props, {lnum: lnum, col: i_off + 1, len: strlen(icon), type: checked ? 'aivim_md_check_done' : 'aivim_md_check_todo'})
      var t_off = i_off + strlen(icon)
      for sp in parsed.spans
        add(out_props, {lnum: lnum, col: t_off + sp.col, len: sp.len, type: sp.type})
      endfor
      i += 1
      continue
    endif

    # Unordered list: - / * / +
    var ul_m = matchlist(line, '^\(\s*\)[-*+]\s\+\(.*\)$')
    if !empty(ul_m)
      var indent = ul_m[1]
      var level = strlen(indent) / 2
      var bullet = level == 0 ? '• ' : (level == 1 ? '◦ ' : '▪ ')
      var parsed = ParseInline(ul_m[2])
      var full = indent .. bullet .. parsed.text
      add(out_lines, full)
      var lnum = len(out_lines)
      var i_off = strlen(indent)
      add(out_props, {lnum: lnum, col: i_off + 1, len: strlen(bullet), type: 'aivim_md_bullet'})
      var t_off = i_off + strlen(bullet)
      for sp in parsed.spans
        add(out_props, {lnum: lnum, col: t_off + sp.col, len: sp.len, type: sp.type})
      endfor
      i += 1
      continue
    endif

    # Ordered list: 1. item
    var ol_m = matchlist(line, '^\(\s*\)\(\d\+[.)]\)\s\+\(.*\)$')
    if !empty(ol_m)
      var indent = ol_m[1]
      var num_lbl = ol_m[2] .. ' '
      var parsed = ParseInline(ol_m[3])
      var full = indent .. num_lbl .. parsed.text
      add(out_lines, full)
      var lnum = len(out_lines)
      var i_off = strlen(indent)
      add(out_props, {lnum: lnum, col: i_off + 1, len: strlen(num_lbl), type: 'aivim_md_bullet'})
      var t_off = i_off + strlen(num_lbl)
      for sp in parsed.spans
        add(out_props, {lnum: lnum, col: t_off + sp.col, len: sp.len, type: sp.type})
      endfor
      i += 1
      continue
    endif

    # Regular paragraph line
    var parsed = ParseInline(line)
    add(out_lines, parsed.text)
    var lnum = len(out_lines)
    for sp in parsed.spans
      add(out_props, {lnum: lnum, col: sp.col, len: sp.len, type: sp.type})
    endfor
    i += 1
  endwhile

  return {lines: out_lines, props: out_props}
enddef

# Apply rendered props to a buffer starting at line `base_lnum` (1-based).
export def ApplyProps(bnr: number, props: list<dict<any>>, base_lnum: number = 1): void
  EnsureHighlights()
  var max_line = len(getbufline(bnr, 1, '$'))
  for p in props
    var lnum = base_lnum + p.lnum - 1
    if lnum >= 1 && lnum <= max_line && p.len > 0
      prop_add(lnum, p.col, {
        length: p.len,
        type: p.type,
        bufnr: bnr,
      })
    endif
  endfor
enddef
