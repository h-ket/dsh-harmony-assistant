import { createServer } from 'node:http'
import { existsSync, mkdirSync, appendFileSync, renameSync, statSync } from 'node:fs'
import { mkdir, readFile } from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { randomBytes, randomUUID } from 'node:crypto'
import { StateStore } from './store.js'
import {
  GATEWAY_VERSION,
  PROTOCOL_VERSION,
  Timeline,
  expandLiveBaseline,
  titleFromSummary,
  translateAssistantFrame,
} from './timeline.js'

const DEFAULT_PORT = 17890
const DEFAULT_HOST = '0.0.0.0'
const MAX_BODY_BYTES = 64 * 1024 * 1024
const MAX_TOOL_OUTPUT = 4000
const MAX_TOOL_ARGUMENTS = 4000

class HttpError extends Error {
  constructor(status, code, message) {
    super(message)
    this.status = status
    this.code = code
  }
}

function jsonSafe(value) {
  return JSON.parse(JSON.stringify(value))
}

function htmlEscape(value) {
  return String(value ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;')
}

function isLoopbackAddress(address) {
  return address === '127.0.0.1' || address === '::1' || address === '::ffff:127.0.0.1'
}

function normalizePath(value) {
  if (typeof value !== 'string' || !value) return ''
  try {
    return path.resolve(value).toLowerCase()
  } catch {
    return value.toLowerCase()
  }
}

function blockedIp(request) {
  return request.socket?.remoteAddress || 'unknown'
}

function messageText(content) {
  if (!Array.isArray(content)) return ''
  return content
    .filter(block => block && (block.type === 'text' || block.type === 'tool-result') && typeof block.text === 'string')
    .map(block => block.text)
    .join('\n')
}

function truncate(value, limit) {
  const text = typeof value === 'string' ? value : ''
  return text.length > limit ? `${text.slice(0, limit)}\n…` : text
}

function formatTime(ms) {
  if (!ms) return '—'
  try {
    return new Date(ms).toLocaleString('zh-CN', { hour12: false })
  } catch {
    return String(ms)
  }
}

export class HarmonyGateway {
  constructor(ctx, config = {}) {
    this.ctx = ctx
    this.config = {
      host: typeof config.host === 'string' && config.host ? config.host : DEFAULT_HOST,
      port: Number.isInteger(config.port) && config.port >= 0 ? config.port : DEFAULT_PORT,
      mobileWorkspacePath: typeof config.mobileWorkspacePath === 'string' && config.mobileWorkspacePath
        ? config.mobileWorkspacePath
        : path.join(os.homedir(), 'DSH', 'mobile-chat'),
      mobileWorkspaceTitle: typeof config.mobileWorkspaceTitle === 'string' && config.mobileWorkspaceTitle
        ? config.mobileWorkspaceTitle
        : '移动对话',
      stateDir: typeof config.stateDir === 'string' && config.stateDir
        ? config.stateDir
        : path.join(os.homedir(), '.dsh', 'harmony-assistant-gateway'),
      pairingCode: config.pairingCode,
      clientTimeZone: typeof config.clientTimeZone === 'string' && config.clientTimeZone
        ? config.clientTimeZone
        : 'Asia/Shanghai',
      maxBodyBytes: Number.isInteger(config.maxBodyBytes) && config.maxBodyBytes > 1024 * 1024
        ? config.maxBodyBytes
        : MAX_BODY_BYTES,
    }
    this.server = null
    this.port = 0
    this.store = null
    this.defaultWorkspace = null
    this.streams = new Set()
    this.pairFailures = new Map()
    this.titleCache = new Map()
    this.startedAt = 0
    this.saveSeenTimer = null
    this.stopping = false
  }

  log(level, message, extra) {
    const suffix = extra === undefined ? '' : ` ${typeof extra === 'string' ? extra : JSON.stringify(extra)}`
    const line = `${new Date().toISOString()} [${level}] ${message}${suffix}\n`
    try {
      const file = path.join(this.config.stateDir, 'gateway.log')
      mkdirSync(this.config.stateDir, { recursive: true })
      try {
        if (statSync(file).size > 2 * 1024 * 1024) renameSync(file, `${file}.1`)
      } catch {}
      appendFileSync(file, line, 'utf8')
    } catch {}
    if (level === 'error') console.error(`[harmony-assistant] ${message}${suffix}`)
    else if (level === 'info') console.log(`[harmony-assistant] ${message}${suffix}`)
  }

  async start() {
    this.startedAt = Date.now()
    mkdirSync(this.config.mobileWorkspacePath, { recursive: true })
    this.store = new StateStore(this.config.stateDir, { pairingCode: this.config.pairingCode })
    await this.store.load()
    // publish the mobile workspace in DSH's durable workspace registry
    const mobileWorkspace = await this.ctx.workspaceRegistry.create(
      this.config.mobileWorkspacePath,
      this.config.mobileWorkspaceTitle,
    )
    // The registry keeps an existing title when a workspace was first created
    // from its directory name. Repair that auto-derived default once; an
    // explicitly renamed workspace keeps the user's title.
    if (
      mobileWorkspace.title !== this.config.mobileWorkspaceTitle &&
      mobileWorkspace.title === path.basename(mobileWorkspace.path)
    ) {
      try {
        await mobileWorkspace.setTitle(this.config.mobileWorkspaceTitle)
        this.defaultWorkspace = this.ctx.workspaceRegistry.get(mobileWorkspace.id) || mobileWorkspace
        this.log('info', `renamed default workspace to ${this.config.mobileWorkspaceTitle}`)
      } catch (error) {
        this.defaultWorkspace = mobileWorkspace
        this.log('error', 'could not rename default workspace', error?.message || String(error))
      }
    } else {
      this.defaultWorkspace = mobileWorkspace
    }
    this.server = createServer((req, res) => {
      this.handle(req, res).catch(error => {
        if (!res.headersSent) this.sendError(res, error)
        else if (!res.writableEnded) res.end()
      })
    })
    this.server.requestTimeout = 0
    this.server.headersTimeout = 120000
    this.server.on('clientError', (error, socket) => {
      if (socket.writable) socket.end('HTTP/1.1 400 Bad Request\r\n\r\n')
    })
    await new Promise((resolve, reject) => {
      this.server.once('error', reject)
      this.server.listen(this.config.port, this.config.host, () => {
        this.server.off('error', reject)
        resolve()
      })
    })
    this.port = this.server.address().port
    this.startedAt = Date.now()
    this.log('info', `listening on http://${this.config.host}:${this.port}; mobile workspace ${this.defaultWorkspace.id} (${this.defaultWorkspace.path})`)
  }

  async stop() {
    this.stopping = true
    if (this.saveSeenTimer) clearTimeout(this.saveSeenTimer)
    for (const stream of this.streams) {
      try { stream.abort.abort() } catch {}
      try { clearInterval(stream.heartbeat) } catch {}
      try { stream.res.destroy() } catch {}
    }
    this.streams.clear()
    if (this.server) {
      await new Promise(resolve => {
        const timer = setTimeout(() => { try { this.server?.closeAllConnections?.() } catch {} ; resolve() }, 1000)
        this.server.close(() => { clearTimeout(timer); resolve() })
        try { this.server.closeIdleConnections?.() } catch {}
      })
    }
    this.server = null
  }

  sendJson(res, status, payload) {
    const body = Buffer.from(JSON.stringify(payload), 'utf8')
    res.writeHead(status, {
      'content-type': 'application/json; charset=utf-8',
      'content-length': body.length,
      'cache-control': 'no-store',
    })
    res.end(body)
  }

  sendError(res, error) {
    const status = error instanceof HttpError ? error.status : 500
    const code = error instanceof HttpError ? error.code : (error?.code || 'gateway/internal')
    const message = error?.message || String(error)
    if (status >= 500) this.log('error', 'request failed', `${code}: ${message}`)
    this.sendJson(res, status, { ok: false, error: { code: typeof code === 'string' ? code : 'gateway/internal', message } })
  }

  async readJson(req) {
    const chunks = []
    let total = 0
    for await (const chunk of req) {
      total += chunk.length
      if (total > this.config.maxBodyBytes) {
        throw new HttpError(413, 'gateway/body-too-large', '请求体过大')
      }
      chunks.push(chunk)
    }
    if (total === 0) return {}
    try {
      const value = JSON.parse(Buffer.concat(chunks).toString('utf8'))
      if (!value || typeof value !== 'object' || Array.isArray(value)) {
        throw new Error('expected object')
      }
      return value
    } catch {
      throw new HttpError(400, 'gateway/bad-json', '请求不是有效的 JSON 对象')
    }
  }

  bearer(req) {
    const header = req.headers.authorization
    if (typeof header !== 'string') return ''
    const match = /^Bearer\s+(.+)$/i.exec(header)
    return match ? match[1].trim() : ''
  }

  authenticate(req) {
    const device = this.store?.authenticate(this.bearer(req))
    if (!device) throw new HttpError(401, 'gateway/unauthorized', '需要配对设备令牌')
    if (this.saveSeenTimer === null) {
      this.saveSeenTimer = setTimeout(() => {
        this.saveSeenTimer = null
        this.store?.save().catch(() => {})
      }, 60_000)
      this.saveSeenTimer.unref?.()
    }
    return device
  }

  async handle(req, res) {
    const url = new URL(req.url || '/', 'http://gateway.local')
    const parts = url.pathname.split('/').filter(Boolean).map(part => decodeURIComponent(part))
    const method = req.method || 'GET'

    if (url.pathname === '/' || url.pathname === '/admin') {
      if (method !== 'GET') throw new HttpError(405, 'gateway/method', '仅支持 GET')
      this.requireLoopback(req)
      return this.sendAdminHtml(res)
    }
    if (url.pathname === '/admin/rotate-code' && method === 'POST') {
      this.requireLoopback(req)
      await this.store.rotatePairingCode()
      res.writeHead(303, { location: '/' })
      return res.end()
    }
    if (url.pathname === '/admin/revoke' && method === 'POST') {
      this.requireLoopback(req)
      const body = await this.readForm(req)
      await this.store.revokeDevice(String(body.get('id') || ''))
      res.writeHead(303, { location: '/' })
      return res.end()
    }
    if (!url.pathname.startsWith('/v1/')) {
      throw new HttpError(404, 'gateway/not-found', '接口不存在')
    }

    if (parts[1] === 'health' && method === 'GET') {
      return this.sendJson(res, 200, {
        ok: true,
        service: 'dsh-harmony-assistant-gateway',
        protocol: PROTOCOL_VERSION,
        version: GATEWAY_VERSION,
      })
    }
    if (parts[1] === 'pair' && method === 'POST') {
      return this.handlePair(req, res)
    }

    const device = this.authenticate(req)
    if (parts[1] === 'bootstrap' && method === 'GET') {
      const workspaces = this.listWorkspaces()
      return this.sendJson(res, 200, {
        ok: true,
        protocol: PROTOCOL_VERSION,
        gateway: { version: GATEWAY_VERSION, startedAt: this.startedAt },
        device: this.store.publicDevice(device),
        defaultWorkspaceId: this.defaultWorkspace.id,
        workspaces,
        sessions: await this.listSessions(),
      })
    }
    if (parts[1] === 'workspaces' && method === 'GET') {
      return this.sendJson(res, 200, { ok: true, workspaces: this.listWorkspaces() })
    }
    if (parts[1] === 'device' && parts[2] === 'revoke' && parts.length === 3 && method === 'POST') {
      await this.store.revokeDevice(device.id)
      this.log('info', `device revoked itself ${device.id}`)
      return this.sendJson(res, 200, { ok: true, revoked: true })
    }
    if (parts[1] === 'devices' && parts.length === 2 && method === 'GET') {
      return this.sendJson(res, 200, {
        ok: true,
        currentDeviceId: device.id,
        devices: this.store.listDevices(),
      })
    }
    if (parts[1] === 'devices' && parts[2] === 'revoke' && parts.length === 3 && method === 'POST') {
      const body = await this.readJson(req)
      const targetId = body && typeof body.id === 'string' ? body.id : ''
      if (!targetId) throw new HttpError(400, 'device/id-required', '需要设备 id')
      if (targetId === device.id) {
        throw new HttpError(400, 'device/current', '请使用 /v1/device/revoke 撤销当前设备')
      }
      const revoked = await this.store.revokeDevice(targetId)
      if (!revoked) throw new HttpError(404, 'device/not-found', '设备不存在')
      this.log('info', `device revoked another paired device ${targetId}`)
      return this.sendJson(res, 200, { ok: true, revoked: true })
    }
    if (parts[1] === 'sessions' && parts.length === 2) {
      if (method === 'GET') {
        const workspaceId = url.searchParams.get('workspaceId') || undefined
        const sessions = await this.listSessions()
        return this.sendJson(res, 200, {
          ok: true,
          sessions: workspaceId ? sessions.filter(session => session.workspaceId === workspaceId) : sessions,
        })
      }
      if (method === 'POST') {
        const body = await this.readJson(req)
        return this.handleCreateSession(res, body)
      }
      throw new HttpError(405, 'gateway/method', '不支持的请求方法')
    }
    if (parts[1] === 'sessions' && parts.length >= 3) {
      const sessionId = parts[2]
      if (parts[3] === 'prompts' && parts.length === 4 && method === 'POST') {
        return this.handlePrompt(req, res, sessionId)
      }
      if (parts[3] === 'cancel' && parts.length === 4 && method === 'POST') {
        const result = await this.ctx.sessionController.cancel({ sessionId })
        return this.sendJson(res, 200, { ok: true, ...jsonSafe(result) })
      }
      if (parts[3] === 'stream' && parts.length === 4 && method === 'GET') {
        return this.handleStream(req, res, sessionId)
      }
    }
    throw new HttpError(404, 'gateway/not-found', '接口不存在')
  }

  requireLoopback(req) {
    if (!isLoopbackAddress(req.socket?.remoteAddress)) {
      throw new HttpError(403, 'gateway/local-only', '配对管理页只能在电脑本机打开')
    }
  }

  async readForm(req) {
    const chunks = []
    let total = 0
    for await (const chunk of req) {
      total += chunk.length
      if (total > 64 * 1024) throw new HttpError(413, 'gateway/body-too-large', '表单过大')
      chunks.push(chunk)
    }
    return new URLSearchParams(Buffer.concat(chunks).toString('utf8'))
  }

  async handlePair(req, res) {
    const ip = blockedIp(req)
    const now = Date.now()
    const failure = this.pairFailures.get(ip)
    if (failure && failure.resetAt > now && failure.count >= 8) {
      throw new HttpError(429, 'gateway/rate-limited', '配对尝试过多，请稍后再试')
    }
    const body = await this.readJson(req)
    const code = typeof body.code === 'string' ? body.code.trim() : ''
    if (!code || code !== this.store.pairingCode) {
      const entry = failure && failure.resetAt > now ? failure : { count: 0, resetAt: now + 60_000 }
      entry.count += 1
      this.pairFailures.set(ip, entry)
      throw new HttpError(403, 'gateway/pair-denied', '配对码不正确')
    }
    this.pairFailures.delete(ip)
    const created = await this.store.addDevice({
      name: typeof body.deviceName === 'string' ? body.deviceName.trim().slice(0, 80) : '',
      platform: typeof body.platform === 'string' ? body.platform.slice(0, 40) : '',
      platformVersion: typeof body.platformVersion === 'string' ? body.platformVersion.slice(0, 40) : '',
    })
    this.log('info', `paired device ${created.device.id}`)
    return this.sendJson(res, 200, {
      ok: true,
      protocol: PROTOCOL_VERSION,
      token: created.token,
      device: created.device,
      server: { name: 'DSH', version: GATEWAY_VERSION },
      defaultWorkspaceId: this.defaultWorkspace.id,
    })
  }

  listWorkspaces() {
    const list = this.ctx.workspaceRegistry.list()
    return list.map(workspace => ({
      id: workspace.id,
      title: workspace.title,
      path: workspace.path,
      isDefault: workspace.id === this.defaultWorkspace?.id,
      sessionIds: Array.isArray(workspace.sessionIds) ? [...workspace.sessionIds] : [],
    }))
  }

  async listSessions() {
    const workspaces = this.ctx.workspaceRegistry.list()
    const bySession = new Map()
    for (const workspace of workspaces) {
      for (const sessionId of workspace.sessionIds || []) bySession.set(sessionId, workspace)
    }
    const byPath = new Map(workspaces.map(workspace => [normalizePath(workspace.path), workspace]))
    let response
    try {
      response = await this.ctx.sessionController.list({}, new AbortController().signal)
    } catch (error) {
      this.log('error', 'session list failed', error?.message || String(error))
      throw error
    }
    const rows = []
    for (const summary of response?.items ?? []) {
      if (summary.parentSessionId || summary.origin === 'subagent') continue
      if (summary.blank) continue
      const workspace = bySession.get(summary.sessionId) || byPath.get(normalizePath(summary.cwd))
      if (!workspace) continue
      const title = titleFromSummary(summary) || this.titleCache.get(summary.sessionId) || '新对话'
      this.titleCache.set(summary.sessionId, title)
      rows.push({
        id: summary.sessionId,
        title,
        workspaceId: workspace.id,
        running: summary.running === true,
        updatedAt: Number(summary.updatedAt) || 0,
        preset: typeof summary.agentPreset === 'string' ? summary.agentPreset : undefined,
      })
    }
    rows.sort((a, b) => b.updatedAt - a.updatedAt)
    return rows
  }

  async handleCreateSession(res, body) {
    const workspaceId = typeof body.workspaceId === 'string' && body.workspaceId
      ? body.workspaceId
      : this.defaultWorkspace.id
    const workspace = this.ctx.workspaceRegistry.list().find(item => item.id === workspaceId)
    if (!workspace) throw new HttpError(404, 'workspace/not-found', '工作区不存在')
    const created = await this.ctx.sessionController.create({ workspaceId: workspace.id })
    const session = {
      id: created.sessionId,
      title: '新对话',
      workspaceId: workspace.id,
      running: false,
      updatedAt: Date.now(),
      preset: created.agentPreset,
    }
    this.sendJson(res, 200, { ok: true, session })
  }

  buildPromptContent(body) {
    const content = []
    if (Array.isArray(body.images)) {
      for (const image of body.images.slice(0, 8)) {
        if (!image || typeof image !== 'object') continue
        const mediaType = typeof image.mediaType === 'string' ? image.mediaType : ''
        const data = typeof image.data === 'string' ? image.data : ''
        const allowed = ['image/png', 'image/jpeg', 'image/webp', 'image/gif']
        if (!allowed.includes(mediaType) || data.length === 0) {
          throw new HttpError(400, 'gateway/bad-image', '图片类型或数据无效')
        }
        const part = { type: 'image', mediaType, data }
        if (typeof image.name === 'string' && image.name.trim()) part.name = image.name.trim().slice(0, 120)
        content.push(part)
      }
    }
    const text = typeof body.text === 'string' ? body.text : ''
    if (text.trim()) content.push({ type: 'text', text })
    if (content.length === 0) throw new HttpError(400, 'gateway/empty-prompt', '消息不能为空')
    return content
  }

  async handlePrompt(req, res, sessionId) {
    const body = await this.readJson(req)
    const content = this.buildPromptContent(body)
    const requestId = typeof body.requestId === 'string' && body.requestId
      ? body.requestId.slice(0, 120)
      : randomUUID()
    try {
      await this.ctx.sessionController.prompt({
        requestId,
        sessionId,
        mode: body.mode === 'steer' ? 'steer' : 'queue',
        content,
        clientTimeZone: typeof body.clientTimeZone === 'string' && body.clientTimeZone
          ? body.clientTimeZone
          : this.config.clientTimeZone,
      }, new AbortController().signal)
    } catch (error) {
      throw new HttpError(400, error?.code || 'session/prompt-failed', error?.message || '发送失败')
    }
    return this.sendJson(res, 200, { ok: true, accepted: true, requestId })
  }

  async handleStream(req, res, sessionId) {
    res.writeHead(200, {
      'content-type': 'application/x-ndjson; charset=utf-8',
      'cache-control': 'no-cache, no-transform',
      'connection': 'keep-alive',
      'x-accel-buffering': 'no',
    })
    res.flushHeaders?.()
    req.socket?.setNoDelay?.(true)
    req.socket?.setTimeout?.(0)
    const abort = new AbortController()
    let closed = false
    const cleanup = () => {
      if (closed) return
      closed = true
      try { clearInterval(heartbeat) } catch {}
      try { abort.abort() } catch {}
      this.streams.delete(entry)
    }
    const send = (frame) => {
      if (closed || res.writableEnded) return
      try { res.write(`${JSON.stringify(frame)}\n`) } catch { cleanup() }
    }
    const heartbeat = setInterval(() => {
      if (closed || res.writableEnded) return
      try { res.write('\n') } catch { cleanup() }
    }, 15_000)
    const entry = { res, abort, heartbeat, sessionId }
    this.streams.add(entry)
    req.on('close', cleanup)
    res.on('close', cleanup)
    const timeline = new Timeline()
    try {
      const request = {
        address: { kind: 'session', sessionId },
        assistantStream: true,
        maxMessages: 500,
      }
      for await (const frame of this.ctx.sessionController.follow(request, abort.signal)) {
        if (closed || abort.signal.aborted) break
        if (frame?.type === 'snapshot') {
          timeline.applyRecords(frame.records)
          if (!timeline.title) timeline.title = this.titleCache.get(sessionId) || ''
          send(timeline.snapshot({
            id: sessionId,
            title: timeline.title,
            preset: frame.header?.agentPreset,
          }))
          const active = frame.assistantStream?.activeAttempt
          if (active) {
            const base = expandLiveBaseline(active.stream)
            if (base.reasoning) send({ type: 'delta', attemptId: active.attemptId, channel: 'reasoning', text: base.reasoning })
            if (base.text) send({ type: 'delta', attemptId: active.attemptId, channel: 'text', text: base.text })
          }
          if (timeline.title) this.titleCache.set(sessionId, timeline.title)
          continue
        }
        if (frame?.type === 'event') {
          const out = timeline.apply(frame.event, true)
          if (timeline.title) this.titleCache.set(sessionId, timeline.title)
          for (const item of out) send(item)
          continue
        }
        if (frame?.type === 'assistant-stream') {
          for (const item of translateAssistantFrame(frame.frame)) send(item)
        }
      }
    } catch (error) {
      if (!abort.signal.aborted && !this.stopping) {
        this.log('error', 'session stream failed', error?.message || String(error))
        send({ type: 'error', code: error?.code || 'gateway/stream-failed', message: error?.message || '会话流中断' })
      }
    } finally {
      cleanup()
      if (!res.writableEnded) {
        try { res.end() } catch {}
      }
    }
  }

  localUrls() {
    const protocolHost = this.config.host
    const port = this.port
    const result = []
    const addLoopback = () => {
      result.push(`http://127.0.0.1:${port}`)
      result.push(`http://localhost:${port}`)
    }
    if (protocolHost === '127.0.0.1' || protocolHost === 'localhost' || protocolHost === '::1') {
      addLoopback()
      return result
    }
    addLoopback()
    const interfaces = os.networkInterfaces()
    for (const list of Object.values(interfaces)) {
      for (const info of list || []) {
        if (info.family === 'IPv4' && !info.internal) result.push(`http://${info.address}:${port}`)
      }
    }
    return [...new Set(result)]
  }

  sendAdminHtml(res) {
    const code = htmlEscape(this.store.pairingCode)
    const urls = this.localUrls()
    const lanUrls = urls.filter(url => !url.includes('127.0.0.1') && !url.includes('localhost'))
    const devices = this.store.listDevices()
    const deviceRows = devices.length === 0
      ? '<p class="muted">还没有配对设备。</p>'
      : `<table><thead><tr><th>设备</th><th>平台</th><th>最近连接</th><th></th></tr></thead><tbody>${devices.map(device => `
        <tr>
          <td>${htmlEscape(device.name)}</td>
          <td>${htmlEscape([device.platform, device.platformVersion].filter(Boolean).join(' ') || 'HarmonyOS')}</td>
          <td>${htmlEscape(formatTime(device.lastSeenAt))}</td>
          <td><form method="post" action="/admin/revoke"><input type="hidden" name="id" value="${htmlEscape(device.id)}"><button class="danger" type="submit">撤销</button></form></td>
        </tr>`).join('')}</tbody></table>`
    const html = `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>DSH Harmony Assistant 网关</title>
<style>
:root{color-scheme:light dark;font-family:system-ui,-apple-system,"Microsoft YaHei",sans-serif}
body{margin:0;background:#f4f6fb;color:#182033}
main{max-width:760px;margin:40px auto;padding:0 20px}
.card{background:#fff;border:1px solid #dde3ef;border-radius:18px;padding:24px 28px;margin:0 0 18px;box-shadow:0 8px 30px rgba(30,50,90,.06)}
h1{font-size:24px;margin:0 0 6px}h2{font-size:16px;margin:0 0 14px}
.muted{color:#647089;font-size:13px}
.code{font-size:38px;letter-spacing:.18em;font-weight:700;padding:14px 20px;border-radius:12px;background:#eef2ff;color:#3451c7;display:inline-block;margin:10px 0 4px}
.urls{margin:8px 0 0;padding:0;list-style:none}.urls li{padding:8px 12px;background:#f6f8fc;border-radius:8px;margin:6px 0;font-family:ui-monospace,Consolas,monospace;word-break:break-all}
button{border:0;border-radius:9px;padding:9px 14px;background:#3451c7;color:#fff;cursor:pointer;font-size:13px}
button.danger{background:#fbe9e9;color:#b42828}button.danger:hover{background:#f6d4d4}
.row{display:flex;justify-content:space-between;align-items:center;gap:14px;flex-wrap:wrap}
table{width:100%;border-collapse:collapse;font-size:13px}td,th{text-align:left;padding:8px 6px;border-bottom:1px solid #ebeff6}th{color:#647089;font-weight:500}
.warn{background:#fff8e6;border-color:#f5dfae}
code{background:#f0f3f8;padding:2px 6px;border-radius:5px}
@media(prefers-color-scheme:dark){body{background:#101522;color:#e8edf8}.card{background:#171e2e;border-color:#28324b}.muted{color:#96a3be}.code{background:#1f2c55;color:#a9baff}.urls li{background:#121a2b}td,th{border-color:#28324b}code{background:#222c42}.warn{background:#2a2416;border-color:#5a4923}}
</style></head><body><main>
<div class="card">
  <h1>DSH Harmony Assistant 网关</h1>
  <div class="muted">在你的电脑上运行 · 局域网配对入口 · 端口 ${this.port}</div>
</div>
<div class="card">
  <h2>在 App 中配对</h2>
  <p>在保证电脑与手机/平板连接同一局域网后，在 App 的“连接电脑”页面填写地址和下面的配对码。</p>
  <div class="code">${code}</div>
  <div class="muted">配对码仅显示在本机管理页；所有设备令牌只保存摘要。</div>
 ${lanUrls.length ? `<p style="margin-bottom:4px"><strong>局域网地址：</strong></p><ul class="urls">${lanUrls.map(url => `<li>${htmlEscape(url)}</li>`).join('')}</ul>` : `<div class="warn card" style="margin-top:14px;padding:12px 16px"><strong>当前只监听本机。</strong> 手机或平板暂时无法通过局域网连接。要启用局域网访问，把插件配置的 <code>host</code> 改为 <code>0.0.0.0</code> 并重启/重载插件。</div>`}
</div>
<div class="card"><div class="row"><h2 style="margin:0">配对码</h2><form method="post" action="/admin/rotate-code"><button type="submit">${this.store.fixedPairingCode ? '固定配对码' : '更换配对码'}</button></form></div><p class="muted">更换后旧配对码立即失效，已配对设备不受影响。</p></div>
<div class="card"><h2>已配对设备</h2>${deviceRows}</div>
<div class="card muted">接口版本 v${PROTOCOL_VERSION} · 网关版本 ${GATEWAY_VERSION} · 默认工作区“${htmlEscape(this.config.mobileWorkspaceTitle)}”</div>
</main></body></html>`
    const body = Buffer.from(html, 'utf8')
    res.writeHead(200, {
      'content-type': 'text/html; charset=utf-8',
      'content-length': body.length,
      'cache-control': 'no-store',
    })
    res.end(body)
  }
}
