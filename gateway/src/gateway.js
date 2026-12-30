import { createServer } from 'node:http'
import { existsSync, mkdirSync, appendFileSync, renameSync, statSync } from 'node:fs'
import { mkdir, readFile, readdir, realpath } from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { pathToFileURL } from 'node:url'
import { randomBytes, randomUUID } from 'node:crypto'
import { StateStore } from './store.js'
import { ModelSettingsService, ModelSettingsError } from './model-settings.js'
import { ModelChannelError } from './secure-channel.js'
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
const PREFERENCE_DEFINITIONS = [
  { name: 'language', namespace: 'locale', field: 'preference', fallback: null },
  { name: 'appearance', namespace: 'ui-theme', field: 'preference', fallback: 'system' },
]
const LANGUAGE_PREFERENCES = new Set(['zh', 'en', 'ja', 'es', 'fr', 'de', 'ru', 'pt'])
const APPEARANCE_PREFERENCES = new Set(['system', 'light', 'dark'])
const PREFERENCE_REQUEST_KEYS = new Set(['language', 'appearance', 'expectedRevision'])
// Mirrors EXPERIMENTAL_BUNDLES from DSH 0.4.0-rc.2
// (@deepseek-ai/dsh-official-bundles). The running DSH package is preferred
// when it can be imported; this set is only the fallback for other hosts.
const MIRRORED_EXPERIMENTAL_BUNDLES = new Set([
  '@deepseek-ai/dsh-timeline',
  '@deepseek-ai/dsh-experimental-terminal-bundle',
  '@deepseek-ai/dsh-experimental-voice-input-bundle',
  '@deepseek-ai/dsh-read-aloud-bundle',
  '@deepseek-ai/dsh-experimental-auto-review',
  '@deepseek-ai/dsh-experimental-inspector-profile',
  '@deepseek-ai/dsh-experimental-forge-bundle',
  '@deepseek-ai/dsh-experimental-tool-worktree',
  '@deepseek-ai/dsh-experimental-cot-translation-bundle',
  '@deepseek-ai/dsh-experimental-session-search',
  '@deepseek-ai/dsh-experimental-session-titles-bundle',
  '@deepseek-ai/dsh-experimental-badge-skill-bundle',
  '@deepseek-ai/dsh-experimental-plugin-market-bundle',
  '@deepseek-ai/dsh-experimental-liveshare',
  '@deepseek-ai/dsh-session-auto-resume',
  '@deepseek-ai/dsh-client-ui-connectors',
  '@deepseek-ai/dsh-client-ui-exec-host',
  '@deepseek-ai/dsh-office-frame-forwarding-bundle',
])
// Mirrors HIDDEN_BUNDLES from DSH 0.4.0-rc.2: built-in bundles the DSH plugin
// manager does not show on its page. The mobile list omits them as well.
const MIRRORED_HIDDEN_BUNDLES = new Set([
  '@deepseek-ai/dsh-base',
  '@deepseek-ai/dsh-web-app',
  '@deepseek-ai/dsh-desktop-host',
  '@deepseek-ai/dsh-headless',
  '@deepseek-ai/dsh-sdk-app',
  '@deepseek-ai/dsh-sdk-preset',
  '@deepseek-ai/dsh-acp-app',
  '@deepseek-ai/dsh-sdk-minimal',
  '@deepseek-ai/dsh-cua-mcp',
  '@deepseek-ai/dsh-experimental-tool-worktree',
  '@deepseek-ai/dsh-client-ui-exec-host',
])
// Mirrors the client-slot `plugins.item` entries DSH 0.4.0-rc.2 shows in its
// "Built-in" group. These are client plugin settings items, not bundles, so
// the host plugin manager cannot enumerate them; keep this small list purely
// for read-only display beside the bundle groups.
const MIRRORED_BUILTIN_ITEMS = [
  { id: 'subagent', titleZh: '子智能体', titleEn: 'Subagents' },
  { id: 'web-search', titleZh: '网页搜索与获取', titleEn: 'Web search & fetch' },
  { id: 'agent-loop', titleZh: 'Agent 循环', titleEn: 'Agent loop' },
  { id: 'shell', titleZh: '终端', titleEn: 'Terminal' },
  { id: 'ui-cua', titleZh: '自动电脑操作', titleEn: 'Computer use' },
  { id: 'auxiliary-model:session-title', titleZh: '会话标题', titleEn: 'Session title' },
]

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
    this.modelSettings = null
    this.archiveStateWarned = false
    this.approvals = new Map()
    this.approvalDisposer = null
  }

  log(level, message, extra) {
    // Flatten control characters in both message and extra so one event cannot
    // forge extra log lines.
    const clean = value => String(value).replace(/[\r\n\x00-\x1f\x7f]+/g, ' ')
    const suffix = extra === undefined
      ? ''
      : ` ${clean(typeof extra === 'string' ? extra : JSON.stringify(extra))}`
    const line = `${new Date().toISOString()} [${level}] ${clean(message)}${suffix}\n`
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
    this.installApprovalListener()
    mkdirSync(this.config.mobileWorkspacePath, { recursive: true })
    this.store = new StateStore(this.config.stateDir, { pairingCode: this.config.pairingCode })
    await this.store.load()
    await this.resetClosedArchiveDomainCache()
    // publish the mobile workspace in DSH's durable workspace registry
    const mobileWorkspace = await this.ctx.workspaceRegistry.create(
      this.config.mobileWorkspacePath,
      this.config.mobileWorkspaceTitle,
    )
    const mobileDirectory = this.workspaceMainDirectory(mobileWorkspace) || this.config.mobileWorkspacePath
    // The registry keeps an existing title when a workspace was first created
    // from its directory name. Repair that auto-derived default once; an
    // explicitly renamed workspace keeps the user's title.
    if (
      mobileWorkspace.title !== this.config.mobileWorkspaceTitle &&
      mobileWorkspace.title === path.basename(mobileDirectory)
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
    this.log('info', `listening on http://${this.config.host}:${this.port}; mobile workspace ${this.defaultWorkspace.id} (${this.workspaceMainDirectory(this.defaultWorkspace) || mobileDirectory})`)
  }

  async stop() {
    this.stopping = true
    if (typeof this.approvalDisposer === 'function') {
      try { this.approvalDisposer() } catch {}
      this.approvalDisposer = null
    }
    for (const pending of this.approvals.values()) {
      try { pending.resolve('cancelled') } catch {}
    }
    this.approvals.clear()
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

  installApprovalListener() {
    if (this.approvalDisposer) return
    const handler = (req, next) => this.handleApprovalRequest(req, next)
    try {
      this.approvalDisposer = this.ctx.on('approval/request', handler, { prepend: true })
    } catch (error) {
      try {
        this.approvalDisposer = this.ctx.on('approval/request', handler)
      } catch (inner) {
        this.log('warn', 'could not register mobile approval listener', inner?.message || String(inner))
      }
    }
  }

  // Answerers are a waterfall: keep asking the mobile device and also let the
  // desktop answerer (next()) decide. A real desktop allow/reject wins too; a
  // missing desktop answerer or a cancel caused by an aborted signal is left to
  // the mobile decision instead of immediately failing the request.
  handleApprovalRequest(req, next) {
    if (this.stopping || !req || !req.agent || typeof req.agent.id !== 'string') {
      return typeof next === 'function' ? next() : Promise.resolve('unavailable')
    }
    const id = randomUUID()
    return new Promise(resolve => {
      let settled = false
      const item = {
        id,
        sessionId: req.agent.id,
        toolName: typeof req.toolName === 'string' ? req.toolName : '',
        callId: typeof req.callId === 'string' ? req.callId : '',
        reason: typeof req.reason === 'string' ? req.reason : '',
        createdAt: Date.now(),
        signal: req.signal,
        resolve: null,
      }
      const onAbort = () => finish('cancelled')
      const finish = (outcome) => {
        if (settled) return
        settled = true
        this.approvals.delete(id)
        if (item.signal && typeof item.signal.removeEventListener === 'function') {
          item.signal.removeEventListener('abort', onAbort)
        }
        resolve(outcome)
      }
      item.resolve = finish
      this.approvals.set(id, item)
      if (item.signal) {
        if (item.signal.aborted) {
          finish('cancelled')
          return
        }
        if (typeof item.signal.addEventListener === 'function') {
          item.signal.addEventListener('abort', onAbort, { once: true })
        }
      }
      if (typeof next !== 'function') return
      Promise.resolve().then(() => next()).then(outcome => {
        if (outcome === 'allowed-once' || outcome === 'rejected') finish(outcome)
      }).catch(() => {})
    })
  }

  publicApprovals() {
    return Array.from(this.approvals.values())
      .sort((left, right) => left.createdAt - right.createdAt)
      .map(item => ({
        id: item.id,
        sessionId: item.sessionId,
        toolName: item.toolName,
        callId: item.callId,
        reason: item.reason,
        createdAt: item.createdAt,
      }))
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
    if (status >= 500 && code !== 'preferences/unavailable') {
      this.log('error', 'request failed', `${code}: ${message}`)
    }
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
    let parts
    try {
      parts = url.pathname.split('/').filter(Boolean).map(part => decodeURIComponent(part))
    } catch {
      throw new HttpError(400, 'gateway/bad-path', '请求路径编码无效')
    }
    const method = req.method || 'GET'

    if (url.pathname === '/' || url.pathname === '/admin') {
      if (method !== 'GET') throw new HttpError(405, 'gateway/method', '仅支持 GET')
      this.requireLoopback(req)
      return this.sendAdminHtml(res)
    }
    if (url.pathname === '/admin/rotate-code' && method === 'POST') {
      this.requireLoopback(req)
      this.requireAdminRequest(req)
      await this.store.rotatePairingCode()
      res.writeHead(303, { location: '/' })
      return res.end()
    }
    if (url.pathname === '/admin/revoke' && method === 'POST') {
      this.requireLoopback(req)
      this.requireAdminRequest(req)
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
    if (parts[1] === 'approvals' && parts.length === 2 && method === 'GET') {
      return this.sendJson(res, 200, { ok: true, approvals: this.publicApprovals() })
    }
    if (parts[1] === 'approvals' && parts.length === 3 && method === 'POST') {
      const body = await this.readJson(req)
      const outcome = body.outcome
      if (outcome !== 'allowed-once' && outcome !== 'rejected') {
        throw new HttpError(400, 'approvals/invalid', '审批结果无效')
      }
      const pending = this.approvals.get(parts[2])
      if (!pending) {
        throw new HttpError(404, 'approvals/not-found', '该审批请求已处理或不存在')
      }
      pending.resolve(outcome)
      this.log('info', `mobile approval ${outcome} for ${pending.toolName || 'tool'} in session ${pending.sessionId}`)
      return this.sendJson(res, 200, { ok: true, id: parts[2], outcome })
    }
    if (parts[1] === 'bootstrap' && method === 'GET') {
      // Read the archive overlay once so workspaces, sessions and the
      // availability flag in this response describe the same state.
      const archivedWorkspaceIds = await this.archivedWorkspaceIds()
      const workspaces = await this.listWorkspaces(archivedWorkspaceIds)
      const workspaceLists = this.workspaceLists()
      return this.sendJson(res, 200, {
        ok: true,
        protocol: PROTOCOL_VERSION,
        gateway: { version: GATEWAY_VERSION, startedAt: this.startedAt },
        device: this.store.publicDevice(device),
        defaultWorkspaceId: this.defaultWorkspace.id,
        workspaces,
        sessions: await this.listSessions(archivedWorkspaceIds),
        archivedSessionIds: workspaceLists.archivedSessionIds,
        pinnedSessionIds: workspaceLists.pinnedSessionIds,
        archiveStateAvailable: archivedWorkspaceIds !== null,
      })
    }
    if (parts[1] === 'workspaces' && method === 'GET') {
      return this.sendJson(res, 200, { ok: true, workspaces: await this.listWorkspaces() })
    }
    if (parts[1] === 'workspaces' && parts.length === 2 && method === 'POST') {
      return this.handleWorkspaceCreate(req, res)
    }
    if (parts[1] === 'workspaces' && parts.length === 4 && method === 'POST') {
      const workspaceId = parts[2]
      if (parts[3] === 'edit') return this.handleWorkspaceEdit(req, res, workspaceId)
      if (parts[3] === 'rename') return this.handleWorkspaceRename(req, res, workspaceId)
      if (parts[3] === 'archive-all-sessions') return this.handleWorkspaceArchiveAll(req, res, workspaceId)
      if (parts[3] === 'archive') return this.handleWorkspaceArchive(req, res, workspaceId)
      if (parts[3] === 'delete') return this.handleWorkspaceDelete(req, res, workspaceId)
    }
    if (parts[1] === 'options' && parts.length === 2 && method === 'GET') {
      return this.sendJson(res, 200, await this.conversationOptions())
    }
    if (parts[1] === 'model-settings') {
      return this.handleModelSettings(req, res, parts, method, device)
    }
    if (parts[1] === 'plugins') {
      return this.handlePlugins(req, res, parts, method)
    }
    if (parts[1] === 'speech') {
      return this.handleSpeech(req, res, parts, method)
    }
    if (parts[1] === 'fs' && parts[2] === 'directories' && parts.length === 3 && method === 'GET') {
      const directory = await this.listDirectory(url.searchParams.get('path') || '')
      return this.sendJson(res, 200, { ok: true, ...directory })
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
    if (parts[1] === 'preferences' && parts.length === 2) {
      if (method === 'GET') {
        return this.sendJson(res, 200, { ok: true, settings: this.readPreferenceSnapshot() })
      }
      if (method === 'PATCH') {
        return this.handleUpdatePreferences(req, res)
      }
      throw new HttpError(405, 'gateway/method', '不支持的请求方法')
    }
    if (parts[1] === 'sessions' && parts.length === 2) {
      if (method === 'GET') {
        const workspaceId = url.searchParams.get('workspaceId') || undefined
        const sessions = await this.listSessions()
        const workspaceLists = this.workspaceLists()
        return this.sendJson(res, 200, {
          ok: true,
          sessions: workspaceId ? sessions.filter(session => session.workspaceId === workspaceId) : sessions,
          archivedSessionIds: workspaceLists.archivedSessionIds,
          pinnedSessionIds: workspaceLists.pinnedSessionIds,
        })
      }
      if (method === 'POST') {
        const body = await this.readJson(req)
        return this.handleCreateSession(res, body)
      }
      throw new HttpError(405, 'gateway/method', '不支持的请求方法')
    }
    if (parts[1] === 'sessions' && parts[2] === 'actions' && parts.length === 3 && method === 'POST') {
      return this.handleSessionActions(req, res)
    }
    if (parts[1] === 'sessions' && parts.length >= 3) {
      const sessionId = parts[2]
      if (parts[3] === 'prompts' && parts.length === 4 && method === 'POST') {
        return this.handlePrompt(req, res, sessionId)
      }
      if (parts[3] === 'cancel' && parts.length === 4 && method === 'POST') {
        await this.requireArchiveState()
        const result = await this.ctx.sessionController.cancel({ sessionId })
        return this.sendJson(res, 200, { ok: true, ...jsonSafe(result) })
      }
      if (parts[3] === 'stream' && parts.length === 4 && method === 'GET') {
        return this.handleStream(req, res, sessionId)
      }
      if (parts[3] === 'rename' && parts.length === 4 && method === 'POST') {
        return this.handleSessionRename(req, res, sessionId)
      }
      if (parts[3] === 'delete' && parts.length === 4 && method === 'POST') {
        return this.handleSessionDelete(req, res, sessionId)
      }
      if (parts[3] === 'model' && parts.length === 4 && method === 'POST') {
        return this.handleSessionModel(req, res, sessionId)
      }
      if (parts[3] === 'permission' && parts.length === 4 && method === 'POST') {
        return this.handleSessionPermission(req, res, sessionId)
      }
    }
    throw new HttpError(404, 'gateway/not-found', '接口不存在')
  }

  settingsService() {
    const ctx = this.ctx
    try {
      if (ctx && typeof ctx.get === 'function') {
        const service = ctx.get('settings')
        if (service && typeof service.describe === 'function') return service
      }
      if (ctx && ctx.settings && typeof ctx.settings.describe === 'function') return ctx.settings
    } catch {}
    return null
  }

  service(name) {
    const ctx = this.ctx
    try {
      if (ctx && typeof ctx.get === 'function') {
        const value = ctx.get(name)
        if (value) return value
      }
    } catch {}
    try {
      return ctx ? ctx[name] : null
    } catch {
      return null
    }
  }

  async conversationOptions() {
    const result = {
      ok: true,
      defaultWorkspaceId: this.defaultWorkspace ? this.defaultWorkspace.id : '',
      presets: { available: false, items: [] },
      permissions: { available: false, options: [], defaultPreset: '' },
      models: { available: false, default: null, groups: [], failures: [] },
    }

    const presets = this.service('agentPresets')
    if (presets && (typeof presets.remoteExportList === 'function' || typeof presets.list === 'function')) {
      try {
        const roster = typeof presets.remoteExportList === 'function'
          ? await presets.remoteExportList()
          : { presets: await presets.list() }
        result.presets = {
          available: true,
          items: (roster && Array.isArray(roster.presets) ? roster.presets : []).map(item => ({
            id: String(item.id),
            name: typeof item.name === 'string' && item.name ? item.name : String(item.id),
            description: typeof item.description === 'string' ? item.description : '',
            isDefault: item.isDefault === true,
            available: item.broken === undefined,
          })),
        }
      } catch (error) {
        this.log('warn', 'could not read agent presets', error?.message || String(error))
      }
    }

    const permissionPresets = this.service('permissionPresets')
    if (permissionPresets && typeof permissionPresets.catalog === 'function') {
      try {
        const catalog = permissionPresets.catalog()
        result.permissions = {
          available: true,
          options: Array.isArray(catalog && catalog.options) ? catalog.options : [],
          defaultPreset: catalog && typeof catalog.defaultPreset === 'string' ? catalog.defaultPreset : '',
        }
      } catch (error) {
        this.log('warn', 'could not read permission presets', error?.message || String(error))
      }
    }

    const modelController = this.service('modelController')
    if (modelController && typeof modelController.catalog === 'function') {
      try {
        const catalog = await modelController.catalog()
        result.models = {
          available: true,
          default: catalog && catalog.default ? catalog.default : null,
          groups: Array.isArray(catalog && catalog.groups) ? catalog.groups : [],
          failures: Array.isArray(catalog && catalog.failures) ? catalog.failures : [],
        }
      } catch (error) {
        this.log('warn', 'could not read model catalog', error?.message || String(error))
      }
    }

    return result
  }

  modelSettingsService() {
    if (!this.modelSettings) this.modelSettings = new ModelSettingsService(this)
    return this.modelSettings
  }

  async handleModelSettings(req, res, parts, method, device) {
    try {
      const service = this.modelSettingsService()
      if (parts.length === 2 && method === 'GET') {
        return this.sendJson(res, 200, await service.snapshot())
      }
      if (parts.length === 3 && parts[2] === 'channel' && method === 'GET') {
        return this.sendJson(res, 200, await service.channelFor(device.id))
      }
      if (parts.length === 3 && parts[2] === 'apply' && method === 'POST') {
        const body = await this.readJson(req)
        return this.sendJson(res, 200, await service.apply(device.id, body.envelope))
      }
      if (parts.length === 3 && parts[2] === 'discover' && method === 'POST') {
        const body = await this.readJson(req)
        return this.sendJson(res, 200, await service.discover(device.id, body.envelope))
      }
      throw new HttpError(404, 'gateway/not-found', '接口不存在')
    } catch (error) {
      if (error instanceof ModelChannelError || error instanceof ModelSettingsError) {
        throw new HttpError(error.status, error.code, error.message)
      }
      throw error
    }
  }

  pluginManagerService() {
    const manager = this.service('pluginManager')
    if (!manager || typeof manager.listBundles !== 'function' ||
      typeof manager.setBundleEnabled !== 'function') {
      throw new HttpError(503, 'plugins/unavailable', '当前 DSH 不支持插件管理')
    }
    return manager
  }

  pluginText(value) {
    if (typeof value === 'string') return value
    if (value && typeof value === 'object') {
      for (const key of ['zh', 'zh-CN', 'zh-Hans', 'en']) {
        if (typeof value[key] === 'string' && value[key]) return value[key]
      }
      for (const key of Object.keys(value)) {
        if (typeof value[key] === 'string' && value[key]) return value[key]
      }
    }
    return ''
  }

  async bundleClassification() {
    if (this.bundleClassificationCache) return this.bundleClassificationCache
    const candidates = ['@deepseek-ai/dsh-official-bundles']
    try {
      if (process.resourcesPath) {
        candidates.push(pathToFileURL(path.join(process.resourcesPath, 'app.asar', 'dsh',
          'node_modules', '@deepseek-ai', 'dsh-official-bundles', 'lib', 'index.js')).href)
      }
    } catch {}
    let experimental = MIRRORED_EXPERIMENTAL_BUNDLES
    let hidden = MIRRORED_HIDDEN_BUNDLES
    for (const specifier of candidates) {
      try {
        const loaded = await import(specifier)
        if (loaded && loaded.EXPERIMENTAL_BUNDLES instanceof Set) {
          experimental = loaded.EXPERIMENTAL_BUNDLES
          if (loaded.HIDDEN_BUNDLES instanceof Set) hidden = loaded.HIDDEN_BUNDLES
          break
        }
      } catch {}
    }
    this.bundleClassificationCache = { experimental, hidden }
    return this.bundleClassificationCache
  }

  publicPluginBundle(bundle, experimentalBundles) {
    const rows = Array.isArray(bundle?.rows) ? bundle.rows : []
    const meta = bundle?.meta
    const name = typeof bundle?.name === 'string' ? bundle.name : ''
    return {
      name,
      experimental: experimentalBundles instanceof Set ? experimentalBundles.has(name) : false,
      title: this.pluginText(meta?.title),
      description: this.pluginText(meta?.description),
      version: typeof bundle?.version === 'string' ? bundle.version : '',
      enabled: bundle?.enabled === true,
      official: bundle?.official === true,
      installed: bundle?.installed === true,
      removable: bundle?.removable === true,
      availability: typeof bundle?.availability === 'string' ? bundle.availability : '',
      readOnlyReason: typeof bundle?.readOnlyReason === 'string' ? bundle.readOnlyReason : '',
      rowCount: rows.length,
    }
  }

  visiblePluginBundle(bundle, hiddenBundles) {
    const name = typeof bundle?.name === 'string' ? bundle.name : ''
    if (!name || hiddenBundles.has(name)) return false
    if (bundle?.listedByDefault === false && bundle?.enabled !== true && bundle?.installed !== true) {
      return false
    }
    return bundle?.official === true || bundle?.installed === true || bundle?.error !== undefined
  }

  publicPluginChange(result) {
    return {
      changed: result?.changed === true,
      application: typeof result?.application === 'string' ? result.application : '',
      stage: typeof result?.stage === 'string' ? result.stage : '',
      target: typeof result?.target === 'string' ? result.target : '',
      enabled: typeof result?.enabled === 'boolean' ? result.enabled : null,
      restartReason: typeof result?.restartReason === 'string' ? result.restartReason : '',
      warnings: Array.isArray(result?.warnings) ? result.warnings.filter(item => typeof item === 'string') : [],
      error: result?.error && typeof result.error === 'object'
        ? {
            code: typeof result.error.code === 'string' ? result.error.code : '',
            diagnostic: typeof result.error.diagnostic === 'string' ? result.error.diagnostic : '',
          }
        : null,
    }
  }

  speechService() {
    const service = this.service('speechController')
    if (!service || typeof service.catalog !== 'function' || typeof service.transcribe !== 'function') {
      throw new HttpError(503, 'speech/unavailable', '当前 DSH 不支持语音输入')
    }
    return service
  }

  publicSpeechCatalog(catalog) {
    const providers = Array.isArray(catalog?.providers) ? catalog.providers : []
    const selection = catalog?.selection && typeof catalog.selection === 'object' ? catalog.selection : {}
    return {
      providers: providers.map(provider => {
        const preparation = provider?.preparation && typeof provider.preparation === 'object'
          ? provider.preparation : {}
        return {
          id: typeof provider?.id === 'string' ? provider.id : '',
          name: typeof provider?.name === 'string' ? provider.name : '',
          location: provider?.location === 'cloud' ? 'cloud' : 'host-local',
          languages: Array.isArray(provider?.languages)
            ? provider.languages.filter(item => typeof item === 'string') : [],
          preparation: {
            phase: typeof preparation.phase === 'string' ? preparation.phase : 'unprepared',
            message: typeof preparation.message === 'string' ? preparation.message : '',
            reason: typeof preparation.reason === 'string' ? preparation.reason : '',
          },
        }
      }),
      selection: {
        mode: selection.mode === 'explicit' ? 'explicit' : 'auto',
        providerId: typeof selection.providerId === 'string' ? selection.providerId : '',
        language: typeof selection.language === 'string' ? selection.language : '',
      },
      maxAudioBytes: typeof catalog?.maxAudioBytes === 'number' ? catalog.maxAudioBytes : 0,
      maxDurationSeconds: typeof catalog?.maxDurationSeconds === 'number' ? catalog.maxDurationSeconds : 0,
    }
  }

  async handleSpeech(req, res, parts, method) {
    if (parts.length === 3 && parts[2] === 'catalog' && method === 'GET') {
      const service = this.speechService()
      let catalog
      try {
        catalog = await service.catalog()
      } catch (error) {
        throw new HttpError(502, 'speech/unavailable', '无法读取语音服务')
      }
      return this.sendJson(res, 200, { ok: true, ...this.publicSpeechCatalog(catalog) })
    }
    if (parts.length === 3 && parts[2] === 'transcribe' && method === 'POST') {
      const service = this.speechService()
      const body = await this.readJson(req)
      const audioBase64 = typeof body.audioBase64 === 'string' ? body.audioBase64 : ''
      if (audioBase64.length === 0) {
        throw new HttpError(400, 'speech/invalid', '缺少音频数据')
      }
      const request = { audioBase64 }
      if (typeof body.providerId === 'string' && body.providerId.length > 0) request.providerId = body.providerId
      if (typeof body.language === 'string' && body.language.length > 0) request.language = body.language
      const abort = new AbortController()
      res.on('close', () => {
        if (!res.writableEnded) abort.abort()
      })
      let transcript
      try {
        transcript = await service.transcribe(request, abort.signal)
      } catch (error) {
        throw new HttpError(502, 'speech/failed', '语音识别失败')
      }
      return this.sendJson(res, 200, {
        ok: true,
        transcript: {
          text: typeof transcript?.text === 'string' ? transcript.text : '',
          audioSeconds: typeof transcript?.audioSeconds === 'number' ? transcript.audioSeconds : 0,
          inferenceSeconds: typeof transcript?.inferenceSeconds === 'number' ? transcript.inferenceSeconds : 0,
        },
      })
    }
    throw new HttpError(404, 'gateway/not-found', '接口不存在')
  }

  async handlePlugins(req, res, parts, method) {
    const manager = this.pluginManagerService()
    if (parts.length === 2 && method === 'GET') {
      let bundles = []
      try {
        bundles = await manager.listBundles()
      } catch (error) {
        throw new HttpError(502, 'plugins/unavailable', '无法读取插件列表')
      }
      const classification = await this.bundleClassification()
      return this.sendJson(res, 200, {
        ok: true,
        bundles: (Array.isArray(bundles) ? bundles : [])
          .filter(bundle => this.visiblePluginBundle(bundle, classification.hidden))
          .map(bundle => this.publicPluginBundle(bundle, classification.experimental)),
        builtin: MIRRORED_BUILTIN_ITEMS.map(item => ({ ...item })),
      })
    }
    if (parts.length === 3 && parts[2] === 'bundle' && method === 'POST') {
      const body = await this.readJson(req)
      const name = typeof body.name === 'string' ? body.name.trim() : ''
      const enabled = body.enabled
      if (!name || typeof enabled !== 'boolean') {
        throw new HttpError(400, 'plugins/invalid', '缺少插件名或启用状态')
      }
      let result
      try {
        result = await manager.setBundleEnabled(name, enabled)
      } catch (error) {
        throw new HttpError(502, 'plugins/failed', error?.message || '插件状态切换失败')
      }
      return this.sendJson(res, 200, { ok: true, result: this.publicPluginChange(result) })
    }
    throw new HttpError(404, 'gateway/not-found', '接口不存在')
  }

  directoryRoots() {
    const roots = [{ kind: 'home', name: path.basename(os.homedir()) || 'Home', path: os.homedir() }]
    if (process.platform === 'win32') {
      for (let code = 65; code <= 90; code += 1) {
        const drive = `${String.fromCharCode(code)}:\\`
        if (existsSync(drive)) roots.push({ kind: 'drive', name: drive.slice(0, 2), path: drive })
      }
    } else {
      roots.push({ kind: 'root', name: '/', path: '/' })
    }
    return roots
  }

  async listDirectory(requestedPath) {
    const requested = typeof requestedPath === 'string' && requestedPath.trim()
      ? requestedPath.trim()
      : os.homedir()
    if (!path.isAbsolute(requested)) {
      throw new HttpError(400, 'filesystem/path-invalid', '文件夹路径必须是绝对路径')
    }
    let directory
    try {
      directory = await realpath(requested)
      if (!statSync(directory).isDirectory()) throw new Error('not a directory')
    } catch {
      throw new HttpError(400, 'filesystem/directory-unavailable', '无法打开该文件夹')
    }
    let items
    try {
      items = await readdir(directory, { withFileTypes: true })
    } catch {
      throw new HttpError(400, 'filesystem/directory-unavailable', '无法打开该文件夹')
    }
    const all = items
      .filter(item => item.isDirectory())
      .map(item => ({ name: item.name, path: path.join(directory, item.name) }))
      .sort((left, right) => left.name.localeCompare(right.name, undefined, { sensitivity: 'base' }))
    const root = path.parse(directory).root
    return {
      path: directory,
      parent: directory !== root ? path.dirname(directory) : null,
      roots: this.directoryRoots(),
      entries: all.slice(0, 500),
      total: all.length,
      truncated: all.length > 500,
    }
  }

  // DSH's own HTTP server is created before HMR starts a load transaction, but
  // a plugin-owned HTTP server inherits the HMR AsyncLocalStorage context.
  // Config writes go through HMR's serialization guard, so leave that context
  // for the write. `executing` is the HMR service's AsyncLocalStorage instance;
  // provided by the installed DSH 0.4 runtime.
  runOutsideHmr(operation) {
    let hmr = null
    try {
      hmr = typeof this.ctx.get === 'function' ? this.ctx.get('hmr') : this.ctx.hmr
    } catch {}
    if (hmr && hmr.executing && typeof hmr.executing.exit === 'function') {
      return hmr.executing.exit(operation)
    }
    return operation()
  }

  readPreferenceSnapshot() {
    const settings = this.settingsService()
    const snapshot = {}
    for (const definition of PREFERENCE_DEFINITIONS) {
      const entry = { available: false, value: null, revision: 0, hasUserValue: false }
      if (!settings) {
        snapshot[definition.name] = entry
        continue
      }
      try {
        const descriptors = settings.describe({ redactSecrets: true })
        const descriptor = this.findPreferenceDescriptor(descriptors, definition)
        if (!descriptor) {
          snapshot[definition.name] = entry
          continue
        }
        const value = descriptor.value
        const raw = value && typeof value === 'object' ? value[definition.field] : undefined
        const user = descriptor.user
        entry.available = true
        entry.value = typeof raw === 'string' ? raw : definition.fallback
        entry.revision = Number.isInteger(descriptor.revision) && descriptor.revision >= 0 ? descriptor.revision : 0
        entry.hasUserValue = Boolean(user && typeof user === 'object' &&
          Object.prototype.hasOwnProperty.call(user, definition.field))
      } catch (error) {
        this.log('error', 'could not read DSH preferences', error?.message || String(error))
      }
      snapshot[definition.name] = entry
    }
    return snapshot
  }

  findPreferenceDescriptor(descriptors, definition) {
    if (!Array.isArray(descriptors)) return null
    const exact = descriptors.find(item => item && item.ns === definition.namespace)
    if (exact) return exact
    const matches = descriptors.filter(item =>
      item && typeof item.ns === 'string' && item.ns.endsWith(':' + definition.namespace))
    return matches.length === 1 ? matches[0] : null
  }

  sendPreferenceConflict(res, message) {
    return this.sendJson(res, 409, {
      ok: false,
      error: { code: 'preferences/conflict', message },
      settings: this.readPreferenceSnapshot(),
    })
  }

  async handleUpdatePreferences(req, res) {
    const body = await this.readJson(req)
    for (const key of Object.keys(body)) {
      if (!PREFERENCE_REQUEST_KEYS.has(key)) {
        throw new HttpError(400, 'preferences/unknown-field', '只能修改语言或外观')
      }
    }
    const selected = PREFERENCE_DEFINITIONS.filter(definition =>
      Object.prototype.hasOwnProperty.call(body, definition.name))
    if (selected.length !== 1) {
      throw new HttpError(400, 'preferences/one-field', '一次只能修改语言或外观其中一项')
    }
    const definition = selected[0]
    const value = body[definition.name]
    if (definition.name === 'language') {
      if (value !== null && (typeof value !== 'string' || !LANGUAGE_PREFERENCES.has(value))) {
        throw new HttpError(400, 'preferences/bad-language', '不支持的语言')
      }
    } else if (typeof value !== 'string' || !APPEARANCE_PREFERENCES.has(value)) {
      throw new HttpError(400, 'preferences/bad-appearance', '不支持的外观设置')
    }
    let expected
    if (Object.prototype.hasOwnProperty.call(body, 'expectedRevision')) {
      const revision = body.expectedRevision
      if (!revision || typeof revision !== 'object' || Array.isArray(revision)) {
        throw new HttpError(400, 'preferences/bad-revision', 'revision 必须是对象')
      }
      for (const key of Object.keys(revision)) {
        if (key !== definition.name) {
          throw new HttpError(400, 'preferences/bad-revision', 'revision 与修改字段不匹配')
        }
      }
      if (Object.prototype.hasOwnProperty.call(revision, definition.name)) {
        const candidate = revision[definition.name]
        if (!Number.isInteger(candidate) || candidate < 0) {
          throw new HttpError(400, 'preferences/bad-revision', 'revision 必须是非负整数')
        }
        expected = candidate
      }
    }

    const settings = this.settingsService()
    if (!settings) {
      throw new HttpError(503, 'preferences/unavailable', '当前 DSH 不提供共享设置')
    }
    let descriptor
    try {
      descriptor = this.findPreferenceDescriptor(settings.describe({ redactSecrets: true }), definition)
    } catch (error) {
      throw new HttpError(503, 'preferences/unavailable', '当前 DSH 不提供共享设置')
    }
    if (!descriptor) {
      throw new HttpError(503, 'preferences/unavailable', '当前 DSH 不提供共享设置')
    }
    const currentRevision = Number.isInteger(descriptor.revision) ? descriptor.revision : 0
    if (expected !== undefined && expected !== currentRevision) {
      return this.sendPreferenceConflict(res, 'DSH 设置已变化，请刷新后重试')
    }
    try {
      if (definition.name === 'language' && value === null) {
        await this.runOutsideHmr(() =>
          settings.mutate(descriptor.ns, [{ op: 'unset', path: [definition.field] }], expected))
      } else {
        await this.runOutsideHmr(() =>
          settings.update(descriptor.ns, { [definition.field]: value }, expected))
      }
    } catch (error) {
      if (error?.code === 'SETTINGS_CONFLICT') {
        return this.sendPreferenceConflict(res, 'DSH 设置已变化，请刷新后重试')
      }
      throw new HttpError(400, 'preferences/rejected', error?.message || 'DSH 拒绝了设置修改')
    }
    return this.sendJson(res, 200, { ok: true, settings: this.readPreferenceSnapshot() })
  }

  requireLoopback(req) {
    if (!isLoopbackAddress(req.socket?.remoteAddress)) {
      throw new HttpError(403, 'gateway/local-only', '配对管理页只能在电脑本机打开')
    }
  }

  // Reject cross-site form POSTs to loopback admin routes. The admin HTML is
  // served from this origin, so Origin or Sec-Fetch-Site must stay local.
  requireAdminRequest(req) {
    const origin = req.headers.origin
    if (typeof origin === 'string' && origin.length > 0) {
      let host
      try {
        host = new URL(origin).host
      } catch {
        throw new HttpError(403, 'gateway/csrf', '管理请求来源无效')
      }
      if (host !== req.headers.host) {
        throw new HttpError(403, 'gateway/csrf', '管理请求只能来自本机页面')
      }
    }
    const site = req.headers['sec-fetch-site']
    if (typeof site === 'string' && site !== 'same-origin' && site !== 'none') {
      throw new HttpError(403, 'gateway/csrf', '管理请求只能来自本机页面')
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

  /**
   * Resolve archived workspace ids. A missing overlay service means "nothing
   * archived"; a failing overlay returns null so read routes can degrade
   * explicitly. Mutations call requireArchiveState() and fail closed.
   */
  async archivedWorkspaceIds() {
    const registry = this.ctx.workspaceRegistry
    if (!registry || typeof registry.archivedWorkspacesReadOnly !== 'function') return new Set()
    try {
      const result = await registry.archivedWorkspacesReadOnly()
      const rows = result && Array.isArray(result.archivedWorkspaces) ? result.archivedWorkspaces : []
      this.archiveStateWarned = false
      return new Set(rows.map(row => String(row.workspaceId)))
    } catch (error) {
      if (!this.archiveStateWarned) {
        this.archiveStateWarned = true
        this.log('error', 'workspace archive metadata failed', error?.message || String(error))
      }
      return null
    }
  }

  /**
   * Archive Manager (1.12.x) overlays its methods onto DSH's workspace registry
   * and memoizes the opened storage domain on that registry. Disabling and
   * re-enabling the bundle closes the domain without dropping the memo, so
   * later calls observe "domain ... is closed" even though the bundle is back.
   * When that specific stale state is detected, drop only that memo so the
   * plugin can open the domain again; every other failure stays untouched.
   */
  async resetClosedArchiveDomainCache() {
    const registry = this.ctx.workspaceRegistry
    if (!registry || typeof registry.archivedWorkspacesReadOnly !== 'function') return
    try {
      await registry.archivedWorkspacesReadOnly()
      return
    } catch (error) {
      const message = error?.message || String(error)
      if (!/domain '.*' is closed/.test(message)) {
        this.log('warn', 'archive workspace check failed during startup', message)
        return
      }
    }
    let dropped = false
    try {
      if (Object.prototype.hasOwnProperty.call(registry, 'archivedWorkspacesDomainPromise')) {
        dropped = delete registry.archivedWorkspacesDomainPromise
      }
    } catch {}
    if (!dropped) {
      this.log('warn', 'archive workspace domain is closed and its cache could not be reset')
      return
    }
    try {
      await registry.archivedWorkspacesReadOnly()
      this.log('warn', 'reset stale archive workspace domain cache')
    } catch (error) {
      this.log('warn', 'archive workspace domain reset did not recover', error?.message || String(error))
    }
  }

  async requireArchiveState() {
    const archived = await this.archivedWorkspaceIds()
    if (archived === null) {
      throw new HttpError(503, 'archive-state/unavailable',
        '无法确认 DSH 已归档工作区，已拒绝本次修改')
    }
    return archived
  }

  async listWorkspaces(archivedWorkspaceIds) {
    const all = this.ctx.workspaceRegistry.list()
    const archived = archivedWorkspaceIds === undefined
      ? await this.archivedWorkspaceIds()
      : archivedWorkspaceIds
    const list = archived === null
      ? all.slice()
      : all.filter(workspace => !archived.has(String(workspace.id)))
    return list.map(workspace => {
      const paths = this.workspaceDirectories(workspace)
      return {
        id: workspace.id,
        title: workspace.title,
        path: paths[0] || this.workspaceMainDirectory(workspace),
        paths,
        isDefault: workspace.id === this.defaultWorkspace?.id,
        sessionIds: Array.isArray(workspace.sessionIds) ? [...workspace.sessionIds] : [],
        parentId: this.workspaceParentId(workspace, list),
      }
    })
  }

  workspaceParentId(workspace, list) {
    const target = normalizePath(this.workspaceMainDirectory(workspace))
    if (!target) return undefined
    let parentId
    let parentLength = -1
    for (const candidate of list) {
      if (!candidate || candidate.id === workspace.id) continue
      const base = normalizePath(this.workspaceMainDirectory(candidate))
      if (!base || base === target) continue
      const prefix = base.endsWith(path.sep) ? base : base + path.sep
      if (target.startsWith(prefix) && base.length > parentLength) {
        parentId = candidate.id
        parentLength = base.length
      }
    }
    return parentId
  }

  workspaceLists() {
    const registry = this.ctx.workspaceRegistry
    const archives = registry && Array.isArray(registry.archivedSessionIds) ? registry.archivedSessionIds : []
    const pins = registry && Array.isArray(registry.pinnedSessionIds) ? registry.pinnedSessionIds : []
    return {
      archivedSessionIds: archives.map(String),
      pinnedSessionIds: pins.map(String),
    }
  }

  async listSessions(archivedWorkspaceIds) {
    const workspaces = this.ctx.workspaceRegistry.list()
    const archivedWorkspaces = archivedWorkspaceIds === undefined
      ? await this.archivedWorkspaceIds()
      : archivedWorkspaceIds
    const bySession = new Map()
    for (const workspace of workspaces) {
      for (const sessionId of workspace.sessionIds || []) bySession.set(sessionId, workspace)
    }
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
      const workspace = bySession.get(summary.sessionId)
      if (workspace && archivedWorkspaces !== null && archivedWorkspaces.has(String(workspace.id))) continue
      const title = titleFromSummary(summary) || this.titleCache.get(summary.sessionId) || '新对话'
      this.titleCache.set(summary.sessionId, title)
      const projections = summary.projections && summary.projections.values
        ? summary.projections.values
        : {}
      const modelProjection = projections.modelSelection
      const currentModel = modelProjection ? (modelProjection.next || modelProjection.lastUsed) : null
      const model = currentModel && typeof currentModel.provider === 'string' && typeof currentModel.model === 'string'
        ? {
            provider: currentModel.provider,
            model: currentModel.model,
            ...(typeof currentModel.reasoningEffort === 'string'
              ? { reasoningEffort: currentModel.reasoningEffort }
              : {}),
          }
        : undefined
      const permission = projections.permissions && typeof projections.permissions.currentValue === 'string'
        ? projections.permissions.currentValue
        : undefined
      const preset = typeof projections.agentPreset === 'string'
        ? projections.agentPreset
        : (typeof summary.agentPreset === 'string' ? summary.agentPreset : undefined)
      rows.push({
        id: summary.sessionId,
        title,
        workspaceId: workspace ? workspace.id : '',
        running: summary.running === true,
        updatedAt: Number(summary.updatedAt) || 0,
        preset,
        ...(model ? { model } : {}),
        ...(permission ? { permission } : {}),
        ...(typeof projections.agentPresetSelectable === 'boolean'
          ? { presetSelectable: projections.agentPresetSelectable }
          : {}),
      })
    }
    rows.sort((a, b) => b.updatedAt - a.updatedAt)
    return rows
  }

  registryFailure(error, fallbackCode, fallbackMessage) {
    const name = error && typeof error.name === 'string' ? error.name : ''
    let code = error && typeof error.code === 'string' && error.code ? error.code : fallbackCode
    let status = 400
    let message = error && typeof error.message === 'string' && error.message ? error.message : fallbackMessage
    if (name === 'WorkspaceActiveSessionError' || code === 'workspace/session-active') {
      code = 'workspace/session-active'
      status = 409
      message = '进行中的对话不能归档，请先停止生成'
    } else if (name === 'WorkspaceActiveSessionsError' || code === 'workspace/sessions-active') {
      code = 'workspace/sessions-active'
      status = 409
      message = '工作区中有进行中的对话，请先停止生成'
    } else if (name === 'WorkspaceArchivedSessionPinError' || code === 'sessions/archived') {
      code = 'sessions/archived'
      status = 409
      message = '已归档的对话不能置顶，请先取消归档'
    } else if (name === 'WorkspaceUnknownSessionError' || code === 'sessions/not-found') {
      code = 'sessions/not-found'
      status = 404
      message = '对话不存在'
    }
    return new HttpError(status, code, message)
  }

  workspaceFor(workspaceId) {
    const registry = this.ctx.workspaceRegistry
    const workspace = registry && typeof registry.list === 'function'
      ? registry.list().find(item => item.id === workspaceId)
      : undefined
    if (!workspace) throw new HttpError(404, 'workspace/not-found', '工作区不存在')
    return workspace
  }

  workspaceMainDirectory(workspace) {
    if (!workspace) return ''
    const registry = this.ctx.workspaceRegistry
    const environments = registry && registry.environments
    if (environments && typeof environments.mainDirectory === 'function' &&
      workspace.defaultEnvironmentId !== undefined) {
      try {
        return environments.mainDirectory(workspace.defaultEnvironmentId)
      } catch (error) {
        this.log('error', `could not read directory of workspace ${workspace.id}`, error?.message || String(error))
        return ''
      }
    }
    // Compatibility shim for test doubles and pre-0.4 snapshots.
    return typeof workspace.path === 'string' ? workspace.path : ''
  }

  workspaceDirectories(workspace) {
    if (!workspace) return []
    const environments = this.ctx.workspaceRegistry && this.ctx.workspaceRegistry.environments
    if (environments && typeof environments.require === 'function' &&
      workspace.defaultEnvironmentId !== undefined) {
      try {
        const environment = environments.require(workspace.defaultEnvironmentId)
        const paths = (environment && Array.isArray(environment.resources) ? environment.resources : [])
          .filter(resource => resource && resource.kind === 'dir' && typeof resource.path === 'string')
          .map(resource => resource.path)
        if (paths.length > 0) return paths
      } catch (error) {
        this.log('error', `could not read directories of workspace ${workspace.id}`, error?.message || String(error))
      }
    }
    const main = this.workspaceMainDirectory(workspace)
    return main ? [main] : []
  }

  async handleWorkspaceCreate(req, res) {
    const body = await this.readJson(req)
    const directory = body && typeof body.path === 'string' ? body.path.trim() : ''
    if (!directory) {
      throw new HttpError(400, 'workspaces/path-required', '请输入电脑上的目录路径')
    }
    const title = body && typeof body.title === 'string' ? body.title.trim() : ''
    const registry = this.ctx.workspaceRegistry
    if (!registry || typeof registry.create !== 'function') {
      throw new HttpError(503, 'workspaces/create-unavailable', '当前 DSH 不支持添加工作区')
    }
    const before = new Set(registry.list().map(workspace => workspace.id))
    let created
    try {
      created = await registry.create(directory, title.length > 0 ? title : undefined)
    } catch (error) {
      this.log('warn', 'workspace add failed', error?.message || String(error))
      throw new HttpError(400, 'workspaces/create-failed', '无法添加工作区，请确认目录存在且可访问')
    }
    if (!created || !created.id) {
      throw new HttpError(400, 'workspaces/create-failed', '无法添加工作区，请确认目录存在且可访问')
    }
    return this.sendJson(res, 200, {
      ok: true,
      created: !before.has(created.id),
      workspaceId: created.id,
      title: created.title,
      path: this.workspaceMainDirectory(created),
    })
  }

  async handleWorkspaceEdit(req, res, workspaceId) {
    const body = await this.readJson(req)
    const title = body && typeof body.title === 'string' ? body.title.trim() : ''
    if (!title) throw new HttpError(400, 'workspaces/title-required', '工作区标题不能为空')
    const workspace = this.workspaceFor(workspaceId)
    const existingPaths = this.workspaceDirectories(workspace)
    const rawPaths = Array.isArray(body.paths) ? body.paths : existingPaths
    if (rawPaths.length === 0) {
      throw new HttpError(400, 'workspaces/paths-required', '工作区至少需要一个文件夹')
    }
    if (rawPaths.length > 64) {
      throw new HttpError(400, 'workspaces/paths-limit', '一个工作区最多挂载 64 个文件夹')
    }
    const paths = []
    const seen = new Set()
    for (const rawPath of rawPaths) {
      const value = typeof rawPath === 'string' ? rawPath.trim() : ''
      if (!value || !path.isAbsolute(value)) {
        throw new HttpError(400, 'workspaces/paths-invalid', '文件夹路径必须是电脑上的绝对路径')
      }
      const key = normalizePath(value)
      if (seen.has(key)) {
        throw new HttpError(400, 'workspaces/paths-duplicate', '同一个文件夹不能重复添加')
      }
      let info
      try {
        info = statSync(value)
      } catch {
        throw new HttpError(400, 'workspaces/paths-invalid', '无法访问该文件夹，请确认目录存在')
      }
      if (!info.isDirectory()) {
        throw new HttpError(400, 'workspaces/paths-invalid', '所选路径不是文件夹')
      }
      seen.add(key)
      paths.push(value)
    }
    if (workspaceId === this.defaultWorkspace.id &&
      normalizePath(paths[0]) !== normalizePath(this.workspaceMainDirectory(workspace))) {
      throw new HttpError(409, 'workspace/default-primary-protected', '默认移动对话工作区的主文件夹不能更改')
    }
    const registry = this.ctx.workspaceRegistry
    const environments = registry && registry.environments
    if (!environments || typeof environments.setResources !== 'function' ||
      typeof environments.require !== 'function' || workspace.defaultEnvironmentId === undefined) {
      throw new HttpError(503, 'workspaces/paths-unavailable', '当前 DSH 不支持编辑工作区文件夹')
    }
    const titleChanged = workspace.title !== title
    if (titleChanged && typeof workspace.setTitle !== 'function') {
      throw new HttpError(503, 'workspaces/rename-unavailable', '当前 DSH 不支持重命名工作区')
    }
    let previousResources
    try {
      previousResources = environments.require(workspace.defaultEnvironmentId).resources.map(resource => ({ ...resource }))
    } catch (error) {
      throw this.registryFailure(error, 'workspaces/paths-unavailable', '无法读取工作区文件夹')
    }
    const resources = paths.map(directory => ({ kind: 'dir', path: directory }))
    try {
      await environments.setResources(workspace.defaultEnvironmentId, resources)
    } catch (error) {
      this.log('warn', 'workspace folders update failed', error?.message || String(error))
      throw new HttpError(400, 'workspaces/paths-invalid', '无法更新工作区文件夹，请确认目录存在且可访问')
    }
    if (titleChanged) {
      try {
        await workspace.setTitle(title)
      } catch (error) {
        try {
          await environments.setResources(workspace.defaultEnvironmentId, previousResources)
        } catch (rollbackError) {
          this.log('error', 'workspace folders rollback failed', rollbackError?.message || String(rollbackError))
        }
        throw this.registryFailure(error, 'workspaces/rename-failed', '重命名工作区失败')
      }
    }
    const updated = this.workspaceFor(workspaceId)
    const directories = this.workspaceDirectories(updated)
    return this.sendJson(res, 200, {
      ok: true,
      workspaceId,
      title: updated.title,
      path: directories[0] || '',
      paths: directories,
    })
  }

  async handleSessionRename(req, res, sessionId) {
    const body = await this.readJson(req)
    const title = body && typeof body.title === 'string' ? body.title.trim() : ''
    if (!title) throw new HttpError(400, 'sessions/title-required', '标题不能为空')
    const rows = await this.listSessions()
    if (!rows.some(session => session.id === sessionId)) {
      throw new HttpError(404, 'sessions/not-found', '对话不存在')
    }
    const controller = this.ctx.sessionController
    if (!controller || typeof controller.rename !== 'function') {
      throw new HttpError(503, 'sessions/rename-unavailable', '当前 DSH 不支持重命名对话')
    }
    try {
      const accepted = await controller.rename({ sessionId, title })
      const finalTitle = accepted && typeof accepted.title === 'string' && accepted.title
        ? accepted.title
        : title
      this.titleCache.set(sessionId, finalTitle)
      return this.sendJson(res, 200, { ok: true, sessionId, title: finalTitle })
    } catch (error) {
      const rawCode = error && typeof error.code === 'string' && error.code ? error.code : ''
      if (rawCode === 'session/not-found') {
        throw new HttpError(404, 'sessions/not-found', '对话不存在')
      }
      if (rawCode === 'session/title-invalid') {
        throw new HttpError(400, 'session/title-invalid', '标题无效')
      }
      if (rawCode === 'gateway/internal') {
        throw new HttpError(503, 'sessions/rename-unavailable', '当前 DSH 不支持重命名对话')
      }
      throw new HttpError(400, 'sessions/rename-failed', '重命名失败')
    }
  }

  async handleSessionDelete(req, res, sessionId) {
    const rows = await this.listSessions()
    const row = rows.find(session => session.id === sessionId)
    if (!row) throw new HttpError(404, 'sessions/not-found', '对话不存在')
    if (row.running) {
      throw new HttpError(409, 'workspace/session-active', '进行中的对话不能删除，请先停止生成')
    }
    const registry = this.ctx.workspaceRegistry
    if (!registry || typeof registry.deleteSession !== 'function') {
      throw new HttpError(503, 'sessions/delete-unavailable', '需要启用 DSH 归档管理插件才能永久删除对话')
    }
    try {
      await registry.deleteSession(sessionId)
    } catch (error) {
      throw this.registryFailure(error, 'sessions/delete-failed', '删除失败')
    }
    this.titleCache.delete(sessionId)
    return this.sendJson(res, 200, { ok: true, deleted: true, sessionId })
  }

  async handleWorkspaceRename(req, res, workspaceId) {
    const body = await this.readJson(req)
    const title = body && typeof body.title === 'string' ? body.title.trim() : ''
    if (!title) throw new HttpError(400, 'workspaces/title-required', '工作区标题不能为空')
    const workspace = this.workspaceFor(workspaceId)
    if (workspace.title !== title) {
      if (typeof workspace.setTitle !== 'function') {
        throw new HttpError(503, 'workspaces/rename-unavailable', '当前 DSH 不支持重命名工作区')
      }
      try {
        await workspace.setTitle(title)
      } catch (error) {
        throw this.registryFailure(error, 'workspaces/rename-failed', '重命名工作区失败')
      }
    }
    return this.sendJson(res, 200, { ok: true, workspaceId, title })
  }

  async handleWorkspaceArchiveAll(req, res, workspaceId) {
    this.workspaceFor(workspaceId)
    const registry = this.ctx.workspaceRegistry
    if (!registry || typeof registry.archiveAllSessions !== 'function') {
      throw new HttpError(503, 'workspaces/archive-all-unavailable', '当前 DSH 不支持归档工作区内的全部对话')
    }
    try {
      const archived = await registry.archiveAllSessions(workspaceId)
      if (archived === undefined) throw new HttpError(404, 'workspace/not-found', '工作区不存在')
      return this.sendJson(res, 200, {
        ok: true,
        workspaceId,
        newlyArchivedSessionIds: Array.from(archived, String),
        archivedSessionIds: this.workspaceLists().archivedSessionIds,
      })
    } catch (error) {
      if (error instanceof HttpError) throw error
      throw this.registryFailure(error, 'workspaces/archive-all-failed', '归档工作区对话失败')
    }
  }

  async handleWorkspaceArchive(req, res, workspaceId) {
    this.workspaceFor(workspaceId)
    if (workspaceId === this.defaultWorkspace.id) {
      throw new HttpError(409, 'workspace/default-protected', '默认移动对话工作区不能归档')
    }
    const rows = await this.listSessions()
    if (rows.some(session => session.workspaceId === workspaceId && session.running)) {
      throw new HttpError(409, 'workspace/sessions-active', '工作区中有进行中的对话，请先停止生成')
    }
    const registry = this.ctx.workspaceRegistry
    if (!registry || typeof registry.archiveWorkspace !== 'function') {
      throw new HttpError(503, 'workspaces/archive-unavailable', '需要启用 DSH 归档管理插件才能归档工作区')
    }
    try {
      await registry.archiveWorkspace({ workspaceId })
    } catch (error) {
      throw this.registryFailure(error, 'workspaces/archive-failed', '归档工作区失败')
    }
    return this.sendJson(res, 200, { ok: true, workspaceId, archived: true })
  }

  async handleWorkspaceDelete(req, res, workspaceId) {
    this.workspaceFor(workspaceId)
    if (workspaceId === this.defaultWorkspace.id) {
      throw new HttpError(409, 'workspace/default-protected', '默认移动对话工作区不能删除')
    }
    const rows = await this.listSessions()
    if (rows.some(session => session.workspaceId === workspaceId && session.running)) {
      throw new HttpError(409, 'workspace/sessions-active', '工作区中有进行中的对话，请先停止生成')
    }
    const ungroupedSessionIds = rows
      .filter(session => session.workspaceId === workspaceId)
      .map(session => session.id)
    try {
      const deleted = await this.ctx.workspaceRegistry.delete(workspaceId)
      if (!deleted) throw new HttpError(404, 'workspace/not-found', '工作区不存在')
    } catch (error) {
      if (error instanceof HttpError) throw error
      throw this.registryFailure(error, 'workspaces/delete-failed', '删除工作区失败')
    }
    return this.sendJson(res, 200, {
      ok: true,
      workspaceId,
      deleted: true,
      ungroupedSessionIds,
    })
  }

  async handleSessionActions(req, res) {
    await this.requireArchiveState()
    const body = await this.readJson(req)
    const action = body && typeof body.action === 'string' ? body.action : ''
    const methods = {
      pin: 'pinSession',
      unpin: 'unpinSession',
      archive: 'archiveSession',
      unarchive: 'unarchiveSession',
    }
    const method = Object.prototype.hasOwnProperty.call(methods, action) ? methods[action] : ''
    if (!method) throw new HttpError(400, 'sessions/action-invalid', '不支持的会话操作')
    const inputIds = body && Array.isArray(body.sessionIds) ? body.sessionIds : []
    const sessionIds = []
    for (const rawId of inputIds) {
      if (typeof rawId !== 'string' || rawId.length === 0) {
        throw new HttpError(400, 'sessions/id-invalid', '会话 id 无效')
      }
      if (!sessionIds.includes(rawId)) sessionIds.push(rawId)
    }
    if (sessionIds.length === 0) throw new HttpError(400, 'sessions/ids-required', '请选择对话')
    if (sessionIds.length > 500) throw new HttpError(400, 'sessions/ids-limit', '一次最多操作 500 个对话')
    const registry = this.ctx.workspaceRegistry
    if (!registry || typeof registry[method] !== 'function') {
      throw new HttpError(503, 'sessions/actions-unavailable', 'DSH 暂不支持该会话操作')
    }
    const lists = this.workspaceLists()
    const archived = new Set(lists.archivedSessionIds)
    const pinned = new Set(lists.pinnedSessionIds)
    if (action === 'pin' || action === 'archive') {
      const rows = await this.listSessions()
      const visible = new Set(rows.map(session => session.id))
      if (action === 'pin') {
        for (const sessionId of sessionIds) {
          if (archived.has(sessionId)) {
            throw new HttpError(409, 'sessions/archived', '已归档的对话不能置顶，请先取消归档')
          }
          if (!visible.has(sessionId) && !pinned.has(sessionId)) {
            throw new HttpError(404, 'sessions/not-found', '对话不存在')
          }
        }
      } else {
        for (const sessionId of sessionIds) {
          if (archived.has(sessionId)) continue
          const row = rows.find(session => session.id === sessionId)
          if (!row) throw new HttpError(404, 'sessions/not-found', '对话不存在')
          if (row.running) {
            throw new HttpError(409, 'workspace/session-active', '进行中的对话不能归档，请先停止生成')
          }
        }
      }
    }
    const processed = []
    try {
      for (const sessionId of sessionIds) {
        if (action === 'pin' && pinned.has(sessionId)) {
          processed.push(sessionId)
          continue
        }
        if (action === 'unpin' && !pinned.has(sessionId)) {
          processed.push(sessionId)
          continue
        }
        if (action === 'archive' && archived.has(sessionId)) {
          processed.push(sessionId)
          continue
        }
        if (action === 'unarchive' && !archived.has(sessionId)) {
          processed.push(sessionId)
          continue
        }
        await registry[method](sessionId)
        processed.push(sessionId)
      }
    } catch (error) {
      throw this.registryFailure(error, 'sessions/action-failed', '会话操作失败')
    }
    const after = this.workspaceLists()
    return this.sendJson(res, 200, {
      ok: true,
      action,
      processedSessionIds: processed,
      archivedSessionIds: after.archivedSessionIds,
      pinnedSessionIds: after.pinnedSessionIds,
    })
  }

  normalizeModelSelection(input) {
    if (!input || typeof input !== 'object' || Array.isArray(input)) {
      throw new HttpError(400, 'sessions/model-invalid', '请选择有效的模型')
    }
    const provider = typeof input.provider === 'string' ? input.provider.trim() : ''
    const model = typeof input.model === 'string' ? input.model.trim() : ''
    if (!provider || !model) {
      throw new HttpError(400, 'sessions/model-invalid', '请选择有效的模型')
    }
    const selection = { provider, model }
    const effort = typeof input.reasoningEffort === 'string' ? input.reasoningEffort.trim() : ''
    if (effort) selection.reasoningEffort = effort
    return selection
  }

  async handleCreateSession(res, body) {
    const workspaceId = typeof body.workspaceId === 'string' && body.workspaceId
      ? body.workspaceId
      : this.defaultWorkspace.id
    const workspace = this.ctx.workspaceRegistry.list().find(item => item.id === workspaceId)
    if (!workspace) throw new HttpError(404, 'workspace/not-found', '工作区不存在')
    const requestedPreset = typeof body.agentPreset === 'string' ? body.agentPreset.trim() : ''
    const requestedPermission = typeof body.permission === 'string' ? body.permission.trim() : ''
    const requestedModel = body.model === undefined ? null : this.normalizeModelSelection(body.model)
    let options
    const readOptions = async () => {
      if (!options) options = await this.conversationOptions()
      return options
    }
    if (requestedPreset) {
      const snapshot = await readOptions()
      if (!snapshot.presets.available) {
        throw new HttpError(503, 'sessions/presets-unavailable', '当前 DSH 不支持选择预设模式')
      }
      const preset = snapshot.presets.items.find(item => item.id === requestedPreset && item.available)
      if (!preset) throw new HttpError(400, 'sessions/preset-invalid', '所选预设模式不可用')
    }
    if (requestedPermission) {
      const snapshot = await readOptions()
      if (!snapshot.permissions.available) {
        throw new HttpError(503, 'sessions/permissions-unavailable', '当前 DSH 不支持选择对话权限')
      }
      if (!snapshot.permissions.options.some(option => option.value === requestedPermission)) {
        throw new HttpError(400, 'sessions/permission-invalid', '所选对话权限不可用')
      }
    }
    if (requestedModel) {
      const snapshot = await readOptions()
      if (!snapshot.models.available) {
        throw new HttpError(503, 'sessions/models-unavailable', '当前 DSH 不支持选择模型')
      }
      const group = snapshot.models.groups.find(item => item.id === requestedModel.provider)
      const entry = group && Array.isArray(group.models)
        ? group.models.find(item => item.id === requestedModel.model)
        : null
      if (!entry) throw new HttpError(400, 'sessions/model-invalid', '所选模型不可用')
      if (requestedModel.reasoningEffort) {
        const efforts = entry.reasoning && Array.isArray(entry.reasoning.efforts)
          ? entry.reasoning.efforts
          : []
        if (!efforts.some(effort => effort.id === requestedModel.reasoningEffort)) {
          throw new HttpError(400, 'sessions/model-invalid', '所选思考强度不可用')
        }
      }
    }
    const createRequest = { workspaceId: workspace.id }
    if (requestedPreset) createRequest.agentPreset = requestedPreset
    let created
    try {
      created = await this.ctx.sessionController.create(createRequest)
    } catch (error) {
      const code = error && typeof error.code === 'string' ? error.code : ''
      this.log('warn', 'session create failed', `${code || 'unknown'}: ${error?.message || String(error)}`)
      if (code.startsWith('agent-preset/')) {
        throw new HttpError(400, 'sessions/preset-invalid', '所选预设模式不可用')
      }
      throw new HttpError(500, 'sessions/create-failed', '创建对话失败')
    }
    let appliedPermission = ''
    let appliedModel
    try {
      if (requestedPermission) {
        const permissionPresets = this.service('permissionPresets')
        if (!permissionPresets || typeof permissionPresets.setPreset !== 'function') {
          throw new Error('permission service unavailable')
        }
        const selected = await permissionPresets.setPreset({
          sessionId: created.sessionId,
          preset: requestedPermission,
        })
        appliedPermission = selected && typeof selected.currentValue === 'string'
          ? selected.currentValue
          : requestedPermission
      }
      if (requestedModel) {
        const selected = await this.ctx.sessionController.selectModel({
          sessionId: created.sessionId,
          ...requestedModel,
        })
        appliedModel = selected && selected.selected
          ? this.normalizeModelSelection(selected.selected)
          : requestedModel
      }
    } catch (error) {
      try {
        if (this.ctx.workspaceRegistry && typeof this.ctx.workspaceRegistry.deleteSession === 'function') {
          await this.ctx.workspaceRegistry.deleteSession(created.sessionId)
        }
      } catch (cleanupError) {
        this.log('warn', 'could not clean up newly created session', cleanupError?.message || String(cleanupError))
      }
      this.log('warn', 'session options apply failed', error?.message || String(error))
      const message = /permission service unavailable/i.test(error?.message || '')
        ? '当前 DSH 不支持选择对话权限'
        : '无法应用新对话选项，请确认模型、权限和预设模式仍可用'
      throw new HttpError(400, 'sessions/options-failed', message)
    }
    const session = {
      id: created.sessionId,
      title: '新对话',
      workspaceId: workspace.id,
      running: false,
      updatedAt: Date.now(),
      preset: created.agentPreset || requestedPreset || undefined,
      ...(appliedModel ? { model: appliedModel } : {}),
      ...(appliedPermission ? { permission: appliedPermission } : {}),
    }
    this.sendJson(res, 200, { ok: true, session })
  }

  async requireVisibleSession(sessionId) {
    const rows = await this.listSessions()
    if (!rows.some(session => session.id === sessionId)) {
      throw new HttpError(404, 'sessions/not-found', '对话不存在')
    }
  }

  async handleSessionModel(req, res, sessionId) {
    await this.requireVisibleSession(sessionId)
    const selection = this.normalizeModelSelection(await this.readJson(req))
    const controller = this.ctx.sessionController
    if (!controller || typeof controller.selectModel !== 'function') {
      throw new HttpError(503, 'sessions/models-unavailable', '当前 DSH 不支持选择模型')
    }
    try {
      const result = await controller.selectModel({ sessionId, ...selection })
      const selected = result && result.selected
        ? this.normalizeModelSelection(result.selected)
        : selection
      return this.sendJson(res, 200, { ok: true, sessionId, model: selected })
    } catch (error) {
      const code = error && typeof error.code === 'string' ? error.code : ''
      this.log('warn', 'session model update failed', `${code || 'unknown'}: ${error?.message || String(error)}`)
      if (code === 'session/not-found') throw new HttpError(404, 'sessions/not-found', '对话不存在')
      throw new HttpError(400, 'sessions/model-invalid', '无法切换到所选模型')
    }
  }

  async handleSessionPermission(req, res, sessionId) {
    await this.requireVisibleSession(sessionId)
    const body = await this.readJson(req)
    const preset = body && typeof body.preset === 'string' ? body.preset.trim() : ''
    if (!preset) throw new HttpError(400, 'sessions/permission-invalid', '请选择对话权限')
    const snapshot = await this.conversationOptions()
    if (!snapshot.permissions.available) {
      throw new HttpError(503, 'sessions/permissions-unavailable', '当前 DSH 不支持选择对话权限')
    }
    if (!snapshot.permissions.options.some(option => option.value === preset)) {
      throw new HttpError(400, 'sessions/permission-invalid', '所选对话权限不可用')
    }
    const permissionPresets = this.service('permissionPresets')
    if (!permissionPresets || typeof permissionPresets.setPreset !== 'function') {
      throw new HttpError(503, 'sessions/permissions-unavailable', '当前 DSH 不支持选择对话权限')
    }
    let selected
    let lastError
    try {
      selected = await permissionPresets.setPreset({ sessionId, preset })
    } catch (error) {
      lastError = error
      if (/no live session/i.test(error?.message || '')) {
        try {
          const agents = this.service('agents')
          if (agents && typeof agents.resolveAgent === 'function') {
            const found = await agents.resolveAgent(sessionId)
            if (found && found.error) throw found.error
            selected = await permissionPresets.setPreset({ sessionId, preset })
            lastError = null
          }
        } catch (retryError) {
          lastError = retryError
        }
      }
    }
    if (!selected) {
      const notLive = /no live session/i.test(lastError?.message || '')
      this.log('warn', 'session permission update failed', lastError?.message || String(lastError))
      throw new HttpError(
        notLive ? 409 : 400,
        notLive ? 'sessions/permission-not-live' : 'sessions/permission-invalid',
        notLive ? '请先打开该对话，再更改权限' : '无法切换到所选对话权限',
      )
    }
    return this.sendJson(res, 200, {
      ok: true,
      sessionId,
      permission: selected && typeof selected.currentValue === 'string' ? selected.currentValue : preset,
    })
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
    await this.requireArchiveState()
    if (this.workspaceLists().archivedSessionIds.includes(sessionId)) {
      throw new HttpError(409, 'sessions/archived-readonly', '已归档的对话只读，取消归档后才能继续')
    }
    const body = await this.readJson(req)
    const content = this.buildPromptContent(body)
    const requestId = typeof body.requestId === 'string' && body.requestId
      ? body.requestId.slice(0, 120)
      : randomUUID()
    const mode = body.mode === 'steer' ? 'steer' : 'queue'
    try {
      await this.ctx.sessionController.prompt({
        requestId,
        sessionId,
        mode,
        content,
        clientTimeZone: typeof body.clientTimeZone === 'string' && body.clientTimeZone
          ? body.clientTimeZone
          : this.config.clientTimeZone,
      }, new AbortController().signal)
    } catch (error) {
      throw new HttpError(400, error?.code || 'session/prompt-failed', error?.message || '发送失败')
    }
    return this.sendJson(res, 200, { ok: true, accepted: true, requestId, mode })
  }

  async handleStream(req, res, sessionId) {
    await this.requireArchiveState()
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
