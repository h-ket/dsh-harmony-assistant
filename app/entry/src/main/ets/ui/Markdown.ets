// Dependency-free Markdown parser for native ArkUI rendering.
// Rendering and typography follow DSH's MarkdownText primitives (GFM subset:
// headings, paragraphs, lists/tasks, fenced code, blockquotes, rules, links,
// autolinks, strikethrough, tables with alignment). Raw HTML is never executed.

export interface MdListItem {
  id: string
  raw: string
  indent: number
  ordered: boolean
  marker: string
  task: boolean
  checked: boolean
}

export interface MdCodeToken {
  id: string
  text: string
  kind: string
}

export interface MdBlock {
  id: string
  kind: string
  level: number
  indent: number
  ordered: boolean
  marker: string
  lang: string
  raw: string
  rows: MdRow[]
  items: MdListItem[]
  alignments: string[]
  gapTop: number
}

export interface MdRow {
  id: string
  cells: string[]
  header: boolean
}

export interface MdSegment {
  id: string
  text: string
  bold: boolean
  italic: boolean
  code: boolean
  strike: boolean
  link: string
}

function block(id: number, kind: string, raw: string): MdBlock {
  return {
    id: 'b' + id,
    kind: kind,
    level: 0,
    indent: 0,
    ordered: false,
    marker: '',
    lang: '',
    raw: raw,
    rows: [],
    items: [],
    alignments: [],
    gapTop: 0
  }
}

function listItem(id: number, raw: string, indent: number, ordered: boolean, marker: string,
  task: boolean, checked: boolean): MdListItem {
  return {
    id: 'l' + id,
    raw: raw,
    indent: indent,
    ordered: ordered,
    marker: marker,
    task: task,
    checked: checked
  }
}

function headingLevel(line: string): number {
  const trimmed: string = line.trim()
  let level: number = 0
  while (level < trimmed.length && level < 6 && trimmed.charAt(level) === '#') {
    level++
  }
  if (level > 0 && level < trimmed.length && trimmed.charAt(level) === ' ') {
    return level
  }
  return 0
}

function isFenceLine(trimmed: string): boolean {
  return trimmed.startsWith('```') || trimmed.startsWith('~~~')
}

function isQuoteLine(line: string): boolean {
  return line.trim().startsWith('>')
}

function isRuleLine(trimmed: string): boolean {
  if (trimmed.length < 3) {
    return false
  }
  const mark: string = trimmed.charAt(0)
  if (mark !== '-' && mark !== '*' && mark !== '_') {
    return false
  }
  let count: number = 0
  for (let i: number = 0; i < trimmed.length; i++) {
    const ch: string = trimmed.charAt(i)
    if (ch === ' ') {
      continue
    }
    if (ch !== mark) {
      return false
    }
    count++
  }
  return count >= 3
}

function listIndent(line: string): number {
  let count: number = 0
  for (let i: number = 0; i < line.length; i++) {
    const ch: string = line.charAt(i)
    if (ch === ' ') {
      count++
    } else if (ch === '\t') {
      count += 4
    } else {
      break
    }
  }
  return count
}

function isListLine(line: string): boolean {
  let start: number = 0
  while (start < line.length && (line.charAt(start) === ' ' || line.charAt(start) === '\t')) {
    start++
  }
  const rest: string = line.substring(start)
  if (rest.length >= 2) {
    const first: string = rest.charAt(0)
    if ((first === '-' || first === '*' || first === '+') && rest.charAt(1) === ' ') {
      return true
    }
  }
  let digits: number = 0
  while (digits < rest.length && rest.charAt(digits) >= '0' && rest.charAt(digits) <= '9') {
    digits++
  }
  if (digits > 0 && digits + 1 < rest.length) {
    const sep: string = rest.charAt(digits)
    return (sep === '.' || sep === ')') && rest.charAt(digits + 1) === ' '
  }
  return false
}

function parseListItem(id: number, line: string): MdListItem | undefined {
  let start: number = 0
  while (start < line.length && (line.charAt(start) === ' ' || line.charAt(start) === '\t')) {
    start++
  }
  const rest: string = line.substring(start)
  const indent: number = Math.min(4, Math.floor(listIndent(line) / 2))
  let raw: string = ''
  let ordered: boolean = false
  let marker: string = ''
  if (rest.length >= 2) {
    const first: string = rest.charAt(0)
    if ((first === '-' || first === '*' || first === '+') && rest.charAt(1) === ' ') {
      raw = rest.substring(2).trim()
      marker = '•'
    }
  }
  if (marker.length === 0) {
    let digits: number = 0
    while (digits < rest.length && rest.charAt(digits) >= '0' && rest.charAt(digits) <= '9') {
      digits++
    }
    if (digits === 0 || digits + 1 >= rest.length) {
      return undefined
    }
    const sep: string = rest.charAt(digits)
    if ((sep !== '.' && sep !== ')') || rest.charAt(digits + 1) !== ' ') {
      return undefined
    }
    raw = rest.substring(digits + 2).trim()
    ordered = true
    marker = rest.substring(0, digits + 1)
  }
  let task: boolean = false
  let checked: boolean = false
  if (raw.length >= 4 && raw.charAt(0) === '[' && raw.charAt(2) === ']' &&
    (raw.charAt(3) === ' ' || raw.charAt(3) === '\t')) {
    const mark: string = raw.charAt(1).toLowerCase()
    if (mark === ' ' || mark === 'x') {
      task = true
      checked = mark === 'x'
      raw = raw.substring(4).trim()
    }
  }
  return listItem(id, raw, indent, ordered, marker, task, checked)
}

function splitTableRow(line: string): string[] {
  let text: string = line.trim()
  if (text.startsWith('|')) {
    text = text.substring(1)
  }
  if (text.endsWith('|')) {
    text = text.substring(0, text.length - 1)
  }
  const pieces: string[] = text.split('|')
  const cells: string[] = []
  for (let i: number = 0; i < pieces.length; i++) {
    cells.push(pieces[i].trim())
  }
  return cells
}

function normalizeTableRow(cells: string[], count: number): string[] {
  const normalized: string[] = []
  for (let i: number = 0; i < count; i++) {
    normalized.push(i < cells.length ? cells[i] : '')
  }
  return normalized
}

function isTableSeparator(line: string, expectedCells: number): boolean {
  const trimmed: string = line.trim()
  if (!trimmed.includes('|') || !trimmed.includes('-')) {
    return false
  }
  const cells: string[] = splitTableRow(line)
  if (cells.length !== expectedCells) {
    return false
  }
  for (let i: number = 0; i < cells.length; i++) {
    if (columnAlign(cells[i]).length === 0) {
      return false
    }
  }
  return true
}

function columnAlign(cell: string): string {
  const trimmed: string = cell.trim()
  if (trimmed.length === 0) {
    return ''
  }
  const left: boolean = trimmed.charAt(0) === ':'
  const right: boolean = trimmed.charAt(trimmed.length - 1) === ':'
  let start: number = left ? 1 : 0
  let end: number = right ? trimmed.length - 1 : trimmed.length
  if (end <= start) {
    return ''
  }
  let dashes: number = 0
  for (let i: number = start; i < end; i++) {
    const ch: string = trimmed.charAt(i)
    if (ch === '-') {
      dashes++
    } else if (ch !== ' ') {
      return ''
    }
  }
  if (dashes < 3) {
    return ''
  }
  if (left && right) {
    return 'center'
  }
  if (right) {
    return 'right'
  }
  return 'left'
}

function tableAlignments(line: string): string[] {
  const cells: string[] = splitTableRow(line)
  const aligns: string[] = []
  for (let i: number = 0; i < cells.length; i++) {
    const align: string = columnAlign(cells[i])
    aligns.push(align.length > 0 ? align : 'left')
  }
  return aligns
}

function blockTopMargin(item: MdBlock): number {
  if (item.kind === 'rule') {
    return 32
  }
  if (item.kind === 'heading' && item.level <= 3) {
    return 32
  }
  return 16
}

function blockBottomMargin(item: MdBlock): number {
  if (item.kind === 'rule') {
    return 32
  }
  if (item.kind === 'quote') {
    return 0
  }
  return 16
}

function applyBlockGaps(blocks: MdBlock[]): void {
  for (let i: number = 0; i < blocks.length; i++) {
    if (i === 0) {
      blocks[i].gapTop = 0
      continue
    }
    blocks[i].gapTop = Math.max(blockTopMargin(blocks[i]), blockBottomMargin(blocks[i - 1]))
  }
}

function tableStartsAt(lines: string[], index: number): boolean {
  if (index + 1 >= lines.length || !lines[index].includes('|')) {
    return false
  }
  const headerCells: string[] = splitTableRow(lines[index])
  return headerCells.length >= 2 && isTableSeparator(lines[index + 1], headerCells.length)
}

export function parseMarkdown(source: string): MdBlock[] {
  const normalized: string = source.split('\r\n').join('\n').split('\r').join('\n')
  const lines: string[] = normalized.split('\n')
  const blocks: MdBlock[] = []
  let i: number = 0
  while (i < lines.length) {
    const line: string = lines[i]
    const trimmed: string = line.trim()
    if (trimmed.length === 0) {
      i++
      continue
    }
    if (isFenceLine(trimmed)) {
      const fence: string = trimmed.substring(0, 3)
      let lang: string = trimmed.substring(3).trim()
      const space: number = lang.indexOf(' ')
      if (space >= 0) {
        lang = lang.substring(0, space)
      }
      i++
      const codeLines: string[] = []
      while (i < lines.length) {
        if (lines[i].trim().startsWith(fence)) {
          i++
          break
        }
        codeLines.push(lines[i])
        i++
      }
      const item: MdBlock = block(blocks.length, 'code', codeLines.join('\n'))
      item.lang = lang.toLowerCase()
      blocks.push(item)
      continue
    }
    const level: number = headingLevel(line)
    if (level > 0) {
      let title: string = line.trim().substring(level + 1).trim()
      while (title.endsWith('#')) {
        title = title.substring(0, title.length - 1).trim()
      }
      const item: MdBlock = block(blocks.length, 'heading', title)
      item.level = level
      blocks.push(item)
      i++
      continue
    }
    if (isRuleLine(trimmed)) {
      blocks.push(block(blocks.length, 'rule', ''))
      i++
      continue
    }
    if (isListLine(line)) {
      const item: MdBlock = block(blocks.length, 'list', '')
      let itemIndex: number = 0
      while (i < lines.length && isListLine(lines[i])) {
        const parsed: MdListItem | undefined = parseListItem(itemIndex, lines[i])
        if (parsed === undefined) {
          break
        }
        item.items.push(parsed)
        itemIndex++
        i++
      }
      if (item.items.length > 0) {
        blocks.push(item)
        continue
      }
    }
    if (isQuoteLine(line)) {
      const quoteLines: string[] = []
      while (i < lines.length && isQuoteLine(lines[i])) {
        const text: string = lines[i]
        let start: number = text.indexOf('>') + 1
        if (text.charAt(start) === ' ') {
          start++
        }
        quoteLines.push(text.substring(start))
        i++
      }
      blocks.push(block(blocks.length, 'quote', quoteLines.join('\n')))
      continue
    }
    if (tableStartsAt(lines, i)) {
      const headerCells: string[] = splitTableRow(line)
      const rows: MdRow[] = [{ id: 'r0', cells: headerCells, header: true }]
      const aligns: string[] = tableAlignments(lines[i + 1])
      i += 2
      while (i < lines.length) {
        const next: string = lines[i].trim()
        if (next.length === 0 || !next.includes('|')) {
          break
        }
        rows.push({
          id: 'r' + rows.length,
          cells: normalizeTableRow(splitTableRow(next), headerCells.length),
          header: false
        })
        i++
      }
      const item: MdBlock = block(blocks.length, 'table', '')
      item.rows = rows
      item.alignments = aligns
      blocks.push(item)
      continue
    }
    const paragraph: string[] = []
    while (i < lines.length) {
      const next: string = lines[i]
      const nextTrimmed: string = next.trim()
      if (nextTrimmed.length === 0 || isFenceLine(nextTrimmed) || headingLevel(next) > 0 ||
        isRuleLine(nextTrimmed) || isListLine(next) || isQuoteLine(next) ||
        tableStartsAt(lines, i)) {
        break
      }
      paragraph.push(nextTrimmed)
      i++
    }
    if (paragraph.length === 0) {
      paragraph.push(trimmed)
      i++
    }
    blocks.push(block(blocks.length, 'paragraph', paragraph.join('\n')))
  }
  applyBlockGaps(blocks)
  return blocks
}

function pushSegment(out: MdSegment[], text: string, bold: boolean, italic: boolean,
  code: boolean, strike: boolean, link: string): void {
  if (text.length === 0) {
    return
  }
  out.push({
    id: 's' + out.length,
    text: text,
    bold: bold,
    italic: italic,
    code: code,
    strike: strike,
    link: link
  })
}

function safeUrl(raw: string): string {
  let url: string = raw.trim()
  if (url.startsWith('<')) {
    const close: number = url.indexOf('>')
    if (close > 1) {
      url = url.substring(1, close)
    }
  }
  let cut: number = url.length
  for (let i: number = 0; i < url.length; i++) {
    const code: number = url.charCodeAt(i)
    if (code <= 32 || code === 127) {
      cut = i
      break
    }
  }
  if (cut < url.length) {
    url = url.substring(0, cut)
  }
  if (url.startsWith('https://') || url.startsWith('http://')) {
    return url
  }
  return ''
}

function findClosingBracket(text: string, start: number): number {
  for (let i: number = start; i < text.length; i++) {
    if (text.charAt(i) === '\\') {
      i++
      continue
    }
    if (text.charAt(i) === ']') {
      return i
    }
  }
  return -1
}

function findClosingParen(text: string, start: number): number {
  let depth: number = 0
  for (let i: number = start; i < text.length; i++) {
    const ch: string = text.charAt(i)
    if (ch === '\\') {
      i++
      continue
    }
    if (ch === '(') {
      depth++
    } else if (ch === ')') {
      if (depth === 0) {
        return i
      }
      depth--
    }
  }
  return -1
}

function isWordChar(ch: string): boolean {
  if (ch.length === 0) {
    return false
  }
  return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
    (ch >= '0' && ch <= '9') || ch > '\u007f'
}

function isBareUrlBoundary(ch: string): boolean {
  return ch.length === 0 || ch === ' ' || ch === '\n' || ch === '\t' ||
    ch === '(' || ch === '[' || ch === '{' || ch === '<' || ch === '"' ||
    ch === '\'' || ch === ':' || ch === '=' || ch === '，' || ch === '：'
}

function isUrlTerminator(ch: string): boolean {
  if (ch === ' ' || ch === '\n' || ch === '\t' || ch === '<' || ch === '>' ||
    ch === '"' || ch === '`' || ch === '，' || ch === '。' || ch === '；' ||
    ch === '：' || ch === '！' || ch === '？' || ch === '）' || ch === '】' ||
    ch === '》' || ch === '”' || ch === '’') {
    return true
  }
  return false
}

function findBareUrlEnd(text: string, start: number): number {
  let end: number = start
  while (end < text.length && !isUrlTerminator(text.charAt(end))) {
    end++
  }
  while (end > start) {
    const last: string = text.charAt(end - 1)
    if (last === '.' || last === ',' || last === ';' || last === ':' || last === '!' ||
      last === '?' || last === ']' || last === '}') {
      end--
      continue
    }
    if (last === ')') {
      let opens: number = 0
      let closes: number = 0
      for (let i: number = start; i < end; i++) {
        if (text.charAt(i) === '(') {
          opens++
        } else if (text.charAt(i) === ')') {
          closes++
        }
      }
      if (closes > opens) {
        end--
        continue
      }
    }
    break
  }
  return end
}

function findEmphasisClose(text: string, ch: string, start: number): number {
  for (let i: number = start; i < text.length; i++) {
    if (text.charAt(i) === '\\') {
      i++
      continue
    }
    if (text.charAt(i) === ch) {
      if (i === start || text.charAt(i - 1) === ' ' || text.charAt(i - 1) === '\n') {
        continue
      }
      if (ch === '_' && i + 1 < text.length && isWordChar(text.charAt(i + 1))) {
        continue
      }
      return i
    }
  }
  return -1
}

function parseInlineRange(text: string, out: MdSegment[], bold: boolean, italic: boolean,
  strike: boolean, link: string): void {
  let i: number = 0
  let plain: string = ''
  const flush = (): void => {
    if (plain.length > 0) {
      pushSegment(out, plain, bold, italic, false, strike, link)
      plain = ''
    }
  }
  while (i < text.length) {
    const ch: string = text.charAt(i)
    if (ch === '\\' && i + 1 < text.length) {
      plain += text.charAt(i + 1)
      i += 2
      continue
    }
    if (ch === '<') {
      const close: number = text.indexOf('>', i + 1)
      if (close > i + 1) {
        const url: string = safeUrl(text.substring(i + 1, close))
        if (url.length > 0) {
          flush()
          pushSegment(out, url, bold, italic, false, strike, url)
          i = close + 1
          continue
        }
      }
    }
    if ((ch === 'h') && (text.startsWith('http://', i) || text.startsWith('https://', i))) {
      const boundary: string = i > 0 ? text.charAt(i - 1) : ''
      if (isBareUrlBoundary(boundary)) {
        const end: number = findBareUrlEnd(text, i)
        if (end > i + 8) {
          flush()
          const url: string = text.substring(i, end)
          pushSegment(out, url, bold, italic, false, strike, url)
          i = end
          continue
        }
      }
    }
    if (ch === '`') {
      let ticks: number = 1
      while (i + ticks < text.length && text.charAt(i + ticks) === '`') {
        ticks++
      }
      const delim: string = text.substring(i, i + ticks)
      const close: number = text.indexOf(delim, i + ticks)
      if (close >= i + ticks) {
        flush()
        if (close > i + ticks) {
          pushSegment(out, text.substring(i + ticks, close), bold, italic, true, strike, link)
        }
        i = close + ticks
        continue
      }
      plain += ch
      i++
      continue
    }
    if (ch === '[' || (ch === '!' && i + 1 < text.length && text.charAt(i + 1) === '[')) {
      const isImage: boolean = ch === '!'
      const open: number = isImage ? i + 1 : i
      const closeLabel: number = findClosingBracket(text, open + 1)
      if (closeLabel > open && text.charAt(closeLabel + 1) === '(') {
        const closeUrl: number = findClosingParen(text, closeLabel + 2)
        if (closeUrl > closeLabel + 2) {
          const label: string = text.substring(open + 1, closeLabel)
          const url: string = safeUrl(text.substring(closeLabel + 2, closeUrl))
          if (label.length > 0) {
            flush()
            parseInlineRange(label, out, bold, italic, strike, url.length > 0 ? url : link)
            i = closeUrl + 1
            continue
          }
        }
      }
      plain += ch
      i++
      continue
    }
    if ((ch === '*' || ch === '_' || ch === '~') && i + 1 < text.length &&
      text.charAt(i + 1) === ch) {
      const delim: string = ch + ch
      const close: number = text.indexOf(delim, i + 2)
      if (close > i + 2) {
        flush()
        if (ch === '~') {
          parseInlineRange(text.substring(i + 2, close), out, bold, italic, true, link)
        } else if (ch === '*') {
          parseInlineRange(text.substring(i + 2, close), out, true, italic, strike, link)
        } else {
          parseInlineRange(text.substring(i + 2, close), out, true, italic, strike, link)
        }
        i = close + 2
        continue
      }
    }
    if (ch === '*' || ch === '_') {
      if (ch === '_' && i > 0 && isWordChar(text.charAt(i - 1))) {
        plain += ch
        i++
        continue
      }
      const next: string = i + 1 < text.length ? text.charAt(i + 1) : ''
      if (next.length > 0 && next !== ' ' && next !== '\n') {
        const close: number = findEmphasisClose(text, ch, i + 1)
        if (close > i + 1) {
          flush()
          parseInlineRange(text.substring(i + 1, close), out, bold, true, strike, link)
          i = close + 1
          continue
        }
      }
    }
    plain += ch
    i++
  }
  flush()
}

export function parseMarkdownInline(source: string): MdSegment[] {
  const segments: MdSegment[] = []
  parseInlineRange(source, segments, false, false, false, '')
  return segments
}

function pushCodeToken(out: MdCodeToken[], text: string, kind: string): void {
  if (text.length === 0) {
    return
  }
  out.push({ id: 'c' + out.length, text: text, kind: kind })
}

function isIdentStart(ch: string): boolean {
  return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch === '_' || ch === '$'
}

function isIdentPart(ch: string): boolean {
  return isIdentStart(ch) || (ch >= '0' && ch <= '9')
}

function isDigit(ch: string): boolean {
  return ch >= '0' && ch <= '9'
}

function codeLanguage(lang: string): string {
  const value: string = lang.trim().toLowerCase()
  if (value === 'ts' || value === 'tsx' || value === 'typescript' || value === 'js' ||
    value === 'jsx' || value === 'javascript' || value === 'mjs' || value === 'cjs') {
    return 'script'
  }
  if (value === 'json' || value === 'jsonc' || value === 'json5') {
    return 'json'
  }
  if (value === 'sh' || value === 'bash' || value === 'zsh' || value === 'shell' ||
    value === 'shellscript') {
    return 'shell'
  }
  if (value === 'py' || value === 'python') {
    return 'python'
  }
  return 'plain'
}

function scriptKeyword(word: string): boolean {
  const words: string[] = [
    'const', 'let', 'var', 'function', 'return', 'if', 'else', 'for', 'while', 'do', 'switch',
    'case', 'break', 'continue', 'new', 'class', 'extends', 'implements', 'interface', 'type',
    'enum', 'import', 'export', 'from', 'default', 'async', 'await', 'try', 'catch', 'finally',
    'throw', 'typeof', 'instanceof', 'in', 'of', 'as', 'void', 'delete', 'yield', 'static',
    'public', 'private', 'protected', 'readonly', 'declare', 'namespace', 'keyof', 'infer',
    'satisfies', 'this', 'super', 'with', 'debugger', 'get', 'set'
  ]
  return words.indexOf(word) >= 0
}

function shellKeyword(word: string): boolean {
  const words: string[] = [
    'if', 'then', 'else', 'elif', 'fi', 'for', 'while', 'until', 'do', 'done', 'case', 'esac',
    'function', 'in', 'select', 'time', 'coproc', 'return', 'exit', 'break', 'continue',
    'echo', 'printf', 'cd', 'export', 'local', 'readonly', 'unset', 'source'
  ]
  return words.indexOf(word) >= 0
}

function pythonKeyword(word: string): boolean {
  const words: string[] = [
    'def', 'class', 'return', 'if', 'elif', 'else', 'for', 'while', 'break', 'continue',
    'import', 'from', 'as', 'try', 'except', 'finally', 'raise', 'with', 'lambda', 'yield',
    'async', 'await', 'in', 'is', 'not', 'and', 'or', 'pass', 'global', 'nonlocal', 'assert',
    'del', 'match', 'case'
  ]
  return words.indexOf(word) >= 0
}

function literalWord(word: string): boolean {
  return word === 'true' || word === 'false' || word === 'null' || word === 'undefined' ||
    word === 'NaN' || word === 'Infinity' || word === 'None' || word === 'True' ||
    word === 'False' || word === 'nil'
}

function peekNextNonSpace(text: string, index: number): string {
  let i: number = index
  while (i < text.length && (text.charAt(i) === ' ' || text.charAt(i) === '\t')) {
    i++
  }
  return i < text.length ? text.charAt(i) : ''
}

// A compact, dependency-free highlighter using the same token palette as DSH's
// Shiki theme. TypeScript/JavaScript, JSON, shell and Python are recognized;
// other languages render as plain text (never as HTML).
export function highlightCode(source: string, lang: string): MdCodeToken[] {
  const group: string = codeLanguage(lang)
  const out: MdCodeToken[] = []
  if (group === 'plain') {
    pushCodeToken(out, source, 'plain')
    return out
  }
  let i: number = 0
  let plain: string = ''
  const flush = (): void => {
    if (plain.length > 0) {
      pushCodeToken(out, plain, 'plain')
      plain = ''
    }
  }
  while (i < source.length) {
    const ch: string = source.charAt(i)
    const next: string = i + 1 < source.length ? source.charAt(i + 1) : ''
    const prev: string = i > 0 ? source.charAt(i - 1) : ''
    if (ch === '/' && next === '/' && group !== 'shell' && group !== 'python') {
      let end: number = i + 2
      while (end < source.length && source.charAt(end) !== '\n') {
        end++
      }
      flush()
      pushCodeToken(out, source.substring(i, end), 'comment')
      i = end
      continue
    }
    if (ch === '/' && next === '*' && group !== 'shell' && group !== 'python') {
      const close: number = source.indexOf('*/', i + 2)
      const end: number = close >= 0 ? close + 2 : source.length
      flush()
      pushCodeToken(out, source.substring(i, end), 'comment')
      i = end
      continue
    }
    if ((group === 'shell' || group === 'python') && ch === '#') {
      let end: number = i + 1
      while (end < source.length && source.charAt(end) !== '\n') {
        end++
      }
      flush()
      pushCodeToken(out, source.substring(i, end), 'comment')
      i = end
      continue
    }
    if (ch === '"' || ch === '\'' || ch === '`') {
      const triple: boolean = group === 'python' && i + 2 < source.length &&
        source.charAt(i + 1) === ch && source.charAt(i + 2) === ch
      const delimiter: string = triple ? ch + ch + ch : ch
      let end: number = i + delimiter.length
      while (end < source.length) {
        if (source.charAt(end) === '\\') {
          end += 2
          continue
        }
        if (source.startsWith(delimiter, end)) {
          end += delimiter.length
          break
        }
        if (!triple && ch !== '`' && source.charAt(end) === '\n') {
          break
        }
        end++
      }
      if (end > source.length) {
        end = source.length
      }
      flush()
      let kind: string = 'string'
      if (group === 'json' && peekNextNonSpace(source, end) === ':') {
        kind = 'parameter'
      }
      pushCodeToken(out, source.substring(i, end), kind)
      i = end
      continue
    }
    if (isDigit(ch) || (ch === '.' && isDigit(next))) {
      let end: number = i + 1
      while (end < source.length) {
        const c: string = source.charAt(end)
        if (isDigit(c) || c === '.' || c === '_' || c === 'x' || c === 'X' ||
          (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')) {
          end++
        } else {
          break
        }
      }
      flush()
      pushCodeToken(out, source.substring(i, end), 'constant')
      i = end
      continue
    }
    if (group === 'shell' && ch === '$') {
      let end: number = i + 1
      if (end < source.length && source.charAt(end) === '{') {
        end++
        while (end < source.length && source.charAt(end) !== '}') {
          end++
        }
        if (end < source.length) {
          end++
        }
      } else {
        while (end < source.length && isIdentPart(source.charAt(end))) {
          end++
        }
      }
      flush()
      pushCodeToken(out, source.substring(i, end), 'parameter')
      i = end
      continue
    }
    if (group === 'shell' && ch === '-' && next === '-') {
      let end: number = i + 2
      while (end < source.length && isIdentPart(source.charAt(end))) {
        end++
      }
      flush()
      pushCodeToken(out, source.substring(i, end), 'parameter')
      i = end
      continue
    }
    if (isIdentStart(ch)) {
      let end: number = i + 1
      while (end < source.length && isIdentPart(source.charAt(end))) {
        end++
      }
      const word: string = source.substring(i, end)
      let kind: string = 'plain'
      if (literalWord(word)) {
        kind = 'constant'
      } else if (group === 'script' && scriptKeyword(word)) {
        kind = 'keyword'
      } else if (group === 'shell' && shellKeyword(word)) {
        kind = 'keyword'
      } else if (group === 'python' && pythonKeyword(word)) {
        kind = 'keyword'
      } else if (peekNextNonSpace(source, end) === '(') {
        kind = 'function'
      } else if (group === 'json' && peekNextNonSpace(source, end) === ':') {
        kind = 'parameter'
      }
      flush()
      pushCodeToken(out, word, kind)
      i = end
      continue
    }
    if ('{}[]();,.:=+-*/<>!&|?%^~@'.indexOf(ch) >= 0) {
      flush()
      pushCodeToken(out, ch, 'punct')
      i++
      continue
    }
    plain += ch
    i++
    if (prev === '\n' && plain.length > 0) {
      flush()
    }
  }
  flush()
  return out
}
