/**
 * DSH session events -> mobile timeline.
 *
 * The mobile protocol deliberately exposes a small, stable vocabulary instead
 * of DSH's raw session log. Unknown event types are ignored here; the gateway
 * never fails a stream because an installed plugin contributes an event type
 * the phone does not know yet.
 */

export const PROTOCOL_VERSION = 1
export const GATEWAY_VERSION = '0.7.0-alpha.4'

const MAX_TOOL_ARGUMENTS = 4000
const MAX_TOOL_OUTPUT = 4000

function asString(value) {
  return typeof value === 'string' ? value : ''
}

function truncate(value, limit) {
  const text = asString(value)
  return text.length > limit ? `${text.slice(0, limit)}\n…` : text
}

function blocksToText(blocks, allowed = ['text']) {
  if (!Array.isArray(blocks)) return ''
  return blocks
    .filter(block => block && allowed.includes(block.type) && typeof block.text === 'string')
    .map(block => block.text)
    .join('\n')
}

function normalizeImages(blocks) {
  if (!Array.isArray(blocks)) return []
  const images = []
  for (const block of blocks) {
    if (!block || block.type !== 'image' || !block.attachment || typeof block.attachment !== 'object') continue
    const ref = block.attachment
    images.push({
      attachmentId: asString(ref.attachmentId),
      mediaType: asString(ref.mediaType) || 'image/png',
      width: Number(ref.width) || 0,
      height: Number(ref.height) || 0,
      bytes: Number(ref.bytes) || 0,
      name: asString(ref.name) || undefined,
    })
  }
  return images
}

export function titleFromSummary(summary) {
  const values = summary?.projections?.values
  if (!values || typeof values !== 'object') return ''
  const candidate = values.title ?? values.titleSnapshot?.title ?? values.sessionTitle
  if (typeof candidate === 'string') return candidate
  if (candidate && typeof candidate.title === 'string') return candidate.title
  return ''
}

function failureText(reason) {
  if (!reason || typeof reason !== 'object') return ''
  const failure = reason.failure
  if (failure && typeof failure === 'object' && typeof failure.message === 'string') {
    return failure.message
  }
  return typeof reason.message === 'string' ? reason.message : ''
}

/**
 * Stateful fold over durable DSH session events. It is used both for building
 * a reconnect snapshot and for translating live events into mobile frames.
 */
export class Timeline {
  constructor() {
    this.items = []
    this.byId = new Map()
    this.byCallId = new Map()
    this.cursor = 0
    this.running = false
    this.title = ''
    this.seen = new Set()
  }

  /** Insert or replace an item while preserving timeline order. */
  upsert(item) {
    const previous = this.byId.get(item.id)
    if (previous) {
      const index = this.items.indexOf(previous)
      if (index >= 0) this.items[index] = item
    } else {
      this.items.push(item)
    }
    this.byId.set(item.id, item)
    return item
  }

  /**
   * Fold one durable SessionWireEvent.
   * @param event raw DSH session event
   * @param live when true, return mobile stream frames for what changed
   * @returns {Array<object>} mobile stream frames
   */
  apply(event, live = false) {
    if (!event || typeof event !== 'object' || typeof event.type !== 'string') return []
    const seq = Number.isFinite(event.seq) ? Number(event.seq) : 0
    if (seq > 0) {
      if (this.seen.has(seq)) return []
      this.seen.add(seq)
      if (seq > this.cursor) this.cursor = seq
    }

    const data = event.data && typeof event.data === 'object' ? event.data : {}
    const frames = []
    const emitItem = (item) => {
      if (live) frames.push({ type: 'item', seq: seq || undefined, item })
    }

    switch (event.type) {
      case 'user/message': {
        const source = data.source && typeof data.source === 'object' ? data.source : {}
        if (source.kind !== 'user') break
        const blocks = Array.isArray(data.content) ? data.content : []
        const text = blocksToText(blocks).trim()
        const images = normalizeImages(blocks)
        if (!text && images.length === 0) break
        const messageId = asString(data.id) || `seq-${seq}`
        const item = {
          id: `user:${messageId}`,
          kind: 'user',
          messageId,
          requestId: asString(source.rpcId) || undefined,
          time: Number(event.time) || 0,
          text,
          images,
        }
        this.upsert(item)
        emitItem(item)
        break
      }

      case 'assistant/message': {
        const message = data.message && typeof data.message === 'object' ? data.message : null
        const blocks = Array.isArray(message?.content) ? message.content : []
        const text = blocksToText(blocks).trim()
        if (message && text) {
          const messageId = asString(message.id) || `seq-${seq}`
          const item = {
            id: `assistant:${messageId}`,
            kind: 'assistant',
            messageId,
            time: Number(event.time) || 0,
            text,
          }
          this.upsert(item)
          emitItem(item)
        }
        // A durable assistant message ends the live bubble for this step.
        if (live) frames.push({ type: 'live-clear', reason: 'assistant-final' })
        break
      }

      case 'tool/call': {
        const callId = asString(data.callId)
        if (!callId) break
        const previous = this.byCallId.get(callId)
        const item = {
          id: `tool:${callId}`,
          kind: 'tool',
          callId,
          name: asString(data.name) || previous?.name || '工具',
          arguments: truncate(data.arguments, MAX_TOOL_ARGUMENTS),
          status: 'running',
          time: previous?.time ?? (Number(event.time) || 0),
          updatedAt: Number(event.time) || 0,
          turn: Number(data.turn) || undefined,
          step: Number(data.step) || undefined,
        }
        this.upsert(item)
        this.byCallId.set(callId, item)
        emitItem(item)
        break
      }

      case 'tool/result': {
        const message = data.message && typeof data.message === 'object' ? data.message : {}
        const callId = asString(message.toolCallId) || asString(data.callId)
        if (!callId) break
        const previous = this.byCallId.get(callId)
        const item = {
          id: `tool:${callId}`,
          kind: 'tool',
          callId,
          name: previous?.name || '工具',
          arguments: previous?.arguments || '',
          status: message.isError === true ? 'error' : 'done',
          output: truncate(blocksToText(message.content), MAX_TOOL_OUTPUT),
          time: previous?.time ?? (Number(event.time) || 0),
          updatedAt: Number(event.time) || 0,
        }
        this.upsert(item)
        this.byCallId.set(callId, item)
        emitItem(item)
        break
      }

      case 'turn/start': {
        this.running = true
        if (live) frames.push({ type: 'status', running: true, cursor: this.cursor })
        break
      }

      case 'turn/end': {
        this.running = false
        const reason = data.reason && typeof data.reason === 'object' ? data.reason : { kind: 'completed' }
        if (reason.kind && reason.kind !== 'completed') {
          const detail = failureText(reason)
          const item = {
            id: `notice:turn:${seq || this.cursor}`,
            kind: 'notice',
            level: reason.kind === 'aborted' ? 'info' : 'error',
            time: Number(event.time) || 0,
            text: detail || `本轮已结束（${reason.kind}）`,
          }
          this.upsert(item)
          emitItem(item)
        }
        if (live) frames.push({ type: 'status', running: false, cursor: this.cursor })
        break
      }

      case 'session/title': {
        const title = asString(data.title).trim()
        if (title) {
          this.title = title
          if (live) frames.push({ type: 'title', title })
        }
        break
      }

      case 'approval/asked': {
        const id = asString(data.id)
        if (!id) break
        const toolName = asString(data.toolName) || '工具操作'
        const reason = asString(data.reason).trim()
        const item = {
          id: `approval:${id}`,
          kind: 'notice',
          level: 'warning',
          time: Number(event.time) || 0,
          text: `等待电脑端确认：${toolName}${reason.length > 0 ? ' · ' + reason : ''}`,
          state: 'pending',
        }
        this.upsert(item)
        emitItem(item)
        break
      }

      case 'approval/decided': {
        const id = asString(data.id)
        if (!id) break
        const previous = this.byId.get(`approval:${id}`)
        const outcome = asString(data.outcome)
        const outcomeLabel = outcome === 'allowed-once' ? '已允许'
          : outcome === 'rejected' ? '已拒绝'
            : outcome === 'cancelled' ? '已取消'
              : outcome === 'unavailable' ? '不可用' : (outcome || '已决定')
        const item = {
          id: `approval:${id}`,
          kind: 'notice',
          level: 'info',
          time: previous?.time ?? (Number(event.time) || 0),
          text: `电脑端已处理审批：${outcomeLabel}`,
          state: 'decided',
        }
        this.upsert(item)
        emitItem(item)
        break
      }

      default:
        break
    }

    return frames
  }

  applyRecords(records) {
    if (!Array.isArray(records)) return
    for (const record of records) {
      if (record?.type === 'event') this.apply(record.event, false)
      else if (record?.type) this.apply(record, false)
    }
  }

  snapshot(meta = {}) {
    return {
      type: 'snapshot',
      protocol: PROTOCOL_VERSION,
      session: {
        id: meta.id || '',
        title: this.title || meta.title || '',
        workspaceId: meta.workspaceId || undefined,
        preset: meta.preset || undefined,
      },
      cursor: this.cursor,
      running: this.running,
      items: this.items,
    }
  }
}

/**
 * Expand the compact process-local stream attached to a follow snapshot.
 * Only visible text and reasoning are needed by the mobile live bubble.
 */
export function expandLiveBaseline(stream) {
  let text = ''
  let reasoning = ''
  for (const record of Array.isArray(stream) ? stream : []) {
    if (!record || typeof record !== 'object') continue
    if (record.type === 'text-chunks' && Array.isArray(record.texts)) {
      text += record.texts.join('')
    } else if (record.type === 'reasoning-chunks' && Array.isArray(record.texts)) {
      reasoning += record.texts.join('')
    } else if (record.type === 'chunk' && record.chunk && typeof record.chunk === 'object') {
      if (record.chunk.type === 'text-delta') text += asString(record.chunk.text)
      else if (record.chunk.type === 'reasoning-delta') reasoning += asString(record.chunk.text)
    }
  }
  return { text, reasoning }
}

/**
 * Translate one live `assistant-stream` frame from sessionController.follow.
 */
export function translateAssistantFrame(frame) {
  if (!frame || typeof frame !== 'object') return []
  if (frame.type === 'start') {
    return [{ type: 'live-reset', attemptId: frame.attemptId }]
  }
  if (frame.type === 'chunk') {
    const chunk = frame.chunk && typeof frame.chunk === 'object' ? frame.chunk : null
    if (!chunk) return []
    if (chunk.type === 'text-delta' && asString(chunk.text)) {
      return [{ type: 'delta', attemptId: frame.attemptId, channel: 'text', text: chunk.text, index: chunk.index }]
    }
    if (chunk.type === 'reasoning-delta' && asString(chunk.text)) {
      return [{ type: 'delta', attemptId: frame.attemptId, channel: 'reasoning', text: chunk.text, index: chunk.index }]
    }
    return []
  }
  if (frame.type === 'end') {
    return [{ type: 'live-clear', attemptId: frame.attemptId, reason: frame.outcome?.kind || 'ended' }]
  }
  return []
}
