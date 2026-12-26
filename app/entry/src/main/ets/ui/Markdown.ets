// Small, dependency-free Markdown parser for native ArkUI rendering.
// It intentionally covers the block/inline subset used by assistant replies
// and never interprets raw HTML or loads remote images.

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
    rows: []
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
      count += 2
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

function parseListLine(line: string): MdBlock | undefined {
  let start: number = 0
  while (start < line.length && (line.charAt(start) === ' ' || line.charAt(start) === '\t')) {
    start++
  }
  const rest: string = line.substring(start)
  const indent: number = Math.min(4, Math.floor(listIndent(line) / 2))
  if (rest.length >= 2) {
    const first: string = rest.charAt(0)
    if ((first === '-' || first === '*' || first === '+') && rest.charAt(1) === ' ') {
      const item: MdBlock = block(0, 'list', rest.substring(2).trim())
      item.marker = '•'
      item.indent = indent
      return item
    }
  }
  let digits: number = 0
  while (digits < rest.length && rest.charAt(digits) >= '0' && rest.charAt(digits) <= '9') {
    digits++
  }
  if (digits > 0 && digits + 1 < rest.length) {
    const sep: string = rest.charAt(digits)
    if ((sep === '.' || sep === ')') && rest.charAt(digits + 1) === ' ') {
      const item: MdBlock = block(0, 'list', rest.substring(digits + 2).trim())
      item.marker = rest.substring(0, digits + 1)
      item.ordered = true
      item.indent = indent
      return item
    }
  }
  return undefined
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
    const cell: string = cells[i]
    let dashes: number = 0
    for (let j: number = 0; j < cell.length; j++) {
      const ch: string = cell.charAt(j)
      if (ch === '-') {
        dashes++
      } else if (ch !== ':' && ch !== ' ') {
        return false
      }
    }
    if (dashes < 3) {
      return false
    }
  }
  return true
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
      item.lang = lang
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
      const item: MdBlock | undefined = parseListLine(line)
      if (item !== undefined) {
        item.id = 'b' + blocks.length
        blocks.push(item)
        i++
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
    if (line.includes('|') && i + 1 < lines.length) {
      const headerCells: string[] = splitTableRow(line)
      if (headerCells.length >= 2 && isTableSeparator(lines[i + 1], headerCells.length)) {
        const rows: MdRow[] = [{ id: 'r0', cells: headerCells, header: true }]
        i += 2
        while (i < lines.length) {
          const next: string = lines[i].trim()
          if (next.length === 0 || !next.includes('|')) {
            break
          }
          rows.push({ id: 'r' + rows.length, cells: splitTableRow(next), header: false })
          i++
        }
        const item: MdBlock = block(blocks.length, 'table', '')
        item.rows = rows
        blocks.push(item)
        continue
      }
    }
    const paragraph: string[] = []
    while (i < lines.length) {
      const next: string = lines[i]
      const nextTrimmed: string = next.trim()
      if (nextTrimmed.length === 0 || isFenceLine(nextTrimmed) || headingLevel(next) > 0 ||
        isRuleLine(nextTrimmed) || isListLine(next) || isQuoteLine(next)) {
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
  const space: number = url.indexOf(' ')
  if (space >= 0) {
    url = url.substring(0, space)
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
    if ((ch === '*' || ch === '_') && i + 1 < text.length && text.charAt(i + 1) === ch) {
      const delim: string = ch + ch
      const close: number = text.indexOf(delim, i + 2)
      if (close > i + 2) {
        flush()
        parseInlineRange(text.substring(i + 2, close), out, true, italic, strike, link)
        i = close + 2
        continue
      }
    }
    if (ch === '~' && i + 1 < text.length && text.charAt(i + 1) === '~') {
      const close: number = text.indexOf('~~', i + 2)
      if (close > i + 2) {
        flush()
        parseInlineRange(text.substring(i + 2, close), out, bold, italic, true, link)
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
