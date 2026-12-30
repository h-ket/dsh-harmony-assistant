import test from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, mkdirSync, statSync } from 'node:fs'
import { mkdir, mkdtemp, readFile, realpath, rm, writeFile } from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { HarmonyGateway } from '../src/gateway.js'
import { sealModelPayload } from '../src/secure-channel.js'

const PAIR_CODE = '12345678'

function createFakeSettings(options = {}) {
  const prefix = options.namespacePrefix === undefined ? 'include:' : options.namespacePrefix
  const omitted = new Set(options.omitNamespaces || [])
  const calls = { update: [], mutate: [] }
  const entries = new Map()
  const defaults = {
    'locale': { base: {}, user: {}, revision: 5 },
    'ui-theme': {
      base: { preference: 'system', fontSize: 14, codeFontSize: 11, terminalFontSize: 13 },
      user: {},
      revision: 9,
    },
  }
  for (const key of Object.keys(defaults)) {
    const entry = defaults[key]
    entries.set(key, {
      id: key,
      ns: prefix + key,
      base: JSON.parse(JSON.stringify(entry.base)),
      user: JSON.parse(JSON.stringify(entry.user)),
      revision: entry.revision,
    })
  }
  function entryFor(ns) {
    const entry = Array.from(entries.values()).find(candidate => candidate.ns === ns)
    if (!entry) throw new Error(`unknown settings namespace ${ns}`)
    return entry
  }
  function assertRevision(entry, expected) {
    if (expected !== undefined && expected !== entry.revision) {
      const error = new Error('settings revision conflict')
      error.code = 'SETTINGS_CONFLICT'
      throw error
    }
  }
  const service = {
    describe() {
      const result = []
      for (const entry of entries.values()) {
        if (omitted.has(entry.id)) continue
        result.push({
          ns: entry.ns,
          autoGenerate: true,
          schema: {},
          value: { ...entry.base, ...entry.user },
          revision: entry.revision,
          base: { ...entry.base },
          user: { ...entry.user },
          applies: 'live',
        })
      }
      // A settings service may expose many unrelated providers. The gateway must filter them out.
      result.push({ ns: prefix + 'unrelated', value: { apiKey: 'must-not-leak' }, revision: 1 })
      return result
    },
    async update(ns, patch, expected) {
      calls.update.push({ ns, patch: { ...patch }, expected })
      const entry = entryFor(ns)
      assertRevision(entry, expected)
      entry.user = { ...entry.user, ...patch }
      entry.revision += 1
    },
    async mutate(ns, ops, expected) {
      calls.mutate.push({ ns, ops: JSON.parse(JSON.stringify(ops)), expected })
      const entry = entryFor(ns)
      assertRevision(entry, expected)
      for (const op of ops) {
        if (op.op === 'set') entry.user[op.path[0]] = op.value
        else delete entry.user[op.path[0]]
      }
      entry.revision += 1
    },
  }
  return { service, entries, calls }
}

async function setup(options = {}) {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'dsh-harmony-gateway-'))
  const mobilePath = path.join(temp, 'mobile-chat')
  const stateDir = path.join(temp, 'state')
  const workspace = {
    id: 'ws-mobile', title: '移动对话', path: mobilePath, sessionIds: ['session-existing'],
    defaultEnvironmentId: 'env-mobile', directories: [mobilePath],
    async setTitle(title) { workspace.title = title },
  }
  const workspaces = [workspace]
  const sessionItems = [{
    sessionId: 'session-existing', updatedAt: 500,
    running: Array.isArray(options.runningSessionIds) && options.runningSessionIds.includes('session-existing'),
    blank: false,
    agentAvailable: true, cwd: mobilePath, projections: { kind: 'sequenced', asOfSeq: 3, values: { title: '旧会话' } },
  }]
  const calls = {
    prompt: [], cancel: [], create: [], sessionActions: [], workspaceActions: [],
    sessionRenames: [], sessionDeletes: [], selectModel: [], permissionSet: [], pluginActions: [],
    speechActions: [],
  }
  const modelGroups = [
    {
      id: 'deepseek', name: 'DeepSeek',
      models: [
        {
          id: 'deepseek-chat', name: 'DeepSeek Chat',
          reasoning: {
            efforts: [{ id: 'high', name: 'High' }, { id: 'low', name: 'Low' }],
            defaultEffort: 'high',
          },
        },
        { id: 'deepseek-reasoner', name: 'DeepSeek Reasoner' },
      ],
    },
  ]
  const permissionOptions = [
    { value: 'workspace-write', name: 'Workspace write', description: 'Write inside the workspace' },
    { value: 'danger-full-access', name: 'Full access', description: 'No approval prompts' },
  ]
  const followRequests = []
  const controller = {
    async list() {
      return {
        items: [
          ...sessionItems,
          { sessionId: 'session-blank', updatedAt: 600, running: false, blank: true, agentAvailable: true },
          { sessionId: 'session-child', parentSessionId: 'session-existing', updatedAt: 700, running: false, blank: false, agentAvailable: false },
        ],
      }
    },
    async create(request) {
      calls.create.push(request)
      return { sessionId: 'session-created', agentPreset: request.agentPreset || 'chat' }
    },
    async selectModel(request) {
      calls.selectModel.push(request)
      const group = modelGroups.find(item => item.id === request.provider)
      const model = group && group.models.find(item => item.id === request.model)
      if (!model) {
        const error = new Error('model unavailable')
        error.code = 'session/model-unavailable'
        throw error
      }
      const selected = {
        provider: request.provider,
        model: request.model,
        ...(request.reasoningEffort ? { reasoningEffort: request.reasoningEffort } : {}),
      }
      const item = sessionItems.find(session => session.sessionId === request.sessionId)
      if (item) {
        item.projections = item.projections || { kind: 'sequenced', asOfSeq: 4, values: {} }
        item.projections.values = item.projections.values || {}
        item.projections.values.modelSelection = { next: selected, lastUsed: selected }
      }
      return { selected }
    },
    async prompt(request) {
      calls.prompt.push(request)
      return { accepted: true }
    },
    async cancel(request) {
      calls.cancel.push(request)
      return { accepted: true }
    },
    async rename(request) {
      calls.sessionRenames.push(request)
      if (!request.title || !request.title.trim()) {
        const error = new Error('title must not be blank')
        error.code = 'session/title-invalid'
        throw error
      }
      const item = sessionItems.find(session => session.sessionId === request.sessionId)
      if (item) item.projections.values.title = request.title
      return { title: request.title, seq: 10 }
    },
    async *follow(request, signal) {
      followRequests.push(request)
      yield {
        type: 'snapshot',
        header: { id: request.address.sessionId, agentPreset: 'chat' },
        cursor: 2,
        records: [
          { type: 'event', event: { type: 'turn/start', seq: 1, time: 10, data: {} } },
          { type: 'event', event: { type: 'user/message', seq: 2, time: 11, data: { id: 'u1', source: { kind: 'user' }, content: [{ type: 'text', text: '你好' }] } } },
        ],
        projections: { asOfSeq: 2, values: {} },
      }
      await new Promise(resolve => signal.addEventListener('abort', resolve, { once: true }))
    },
  }
  let archivedIds = [...(options.archivedSessionIds || [])]
  let pinnedIds = [...(options.pinnedSessionIds || [])]
  let archivedWorkspaceIds = []
  const registry = {
    list: () => workspaces,
    get(id) {
      return workspaces.find(item => item.id === id)
    },
    environments: {
      mainDirectory(environmentId) {
        const owner = workspaces.find(item => item.defaultEnvironmentId === environmentId)
        if (!owner || typeof owner.path !== 'string') throw new Error(`unknown environment ${environmentId}`)
        return owner.path
      },
      require(environmentId) {
        const owner = workspaces.find(item => item.defaultEnvironmentId === environmentId)
        if (!owner) {
          const error = new Error(`unknown environment ${environmentId}`)
          error.code = 'ENVIRONMENT_UNKNOWN'
          throw error
        }
        const directories = Array.isArray(owner.directories) ? owner.directories : [owner.path]
        return { id: environmentId, resources: directories.map(directory => ({ kind: 'dir', path: directory })) }
      },
      async setResources(environmentId, resources) {
        const owner = workspaces.find(item => item.defaultEnvironmentId === environmentId)
        if (!owner) {
          const error = new Error(`unknown environment ${environmentId}`)
          error.code = 'ENVIRONMENT_UNKNOWN'
          throw error
        }
        const directories = Array.isArray(resources) ? resources.map(resource => resource && resource.path) : []
        if (directories.length === 0 || directories.some(directory => {
          try {
            return typeof directory !== 'string' || !existsSync(directory) || !statSync(directory).isDirectory()
          } catch {
            return true
          }
        })) {
          const error = new Error('environment directories are invalid')
          error.code = 'ENVIRONMENT_RESOURCES_INVALID'
          throw error
        }
        const keys = directories.map(directory => path.resolve(directory).toLowerCase())
        if (new Set(keys).size !== keys.length) {
          const error = new Error('environment directory listed twice')
          error.code = 'ENVIRONMENT_RESOURCES_INVALID'
          throw error
        }
        owner.directories = directories
        owner.path = directories[0]
        calls.workspaceActions.push({ action: 'set-resources', workspaceId: owner.id, paths: directories })
        return { id: environmentId, resources: directories.map(directory => ({ kind: 'dir', path: directory })) }
      },
    },
    async create(dir, title) {
      if (dir === mobilePath) {
        workspace.title = title
        return workspace
      }
      const existing = workspaces.find(item => item.path === dir)
      if (existing) return existing
      if (!existsSync(dir)) throw new Error('path is not a directory')
      const created = {
        id: 'ws-created-' + String(workspaces.length + 1),
        title: title || path.basename(dir),
        path: dir,
        defaultEnvironmentId: 'env-created-' + String(workspaces.length + 1),
        directories: [dir],
        sessionIds: [],
        async setTitle(next) { this.title = next },
      }
      workspaces.unshift(created)
      return created
    },
    async delete(workspaceId) {
      const index = workspaces.findIndex(item => item.id === workspaceId)
      if (index < 0) return false
      workspaces.splice(index, 1)
      return true
    },
    get archivedSessionIds() {
      return archivedIds
    },
    get pinnedSessionIds() {
      return pinnedIds
    },
    async pinSession(sessionId) {
      calls.sessionActions.push({ action: 'pin', sessionId })
      pinnedIds = [sessionId, ...pinnedIds.filter(id => id !== sessionId)]
    },
    async unpinSession(sessionId) {
      calls.sessionActions.push({ action: 'unpin', sessionId })
      pinnedIds = pinnedIds.filter(id => id !== sessionId)
    },
    async archiveSession(sessionId) {
      calls.sessionActions.push({ action: 'archive', sessionId })
      if (!archivedIds.includes(sessionId)) archivedIds = [...archivedIds, sessionId]
      pinnedIds = pinnedIds.filter(id => id !== sessionId)
    },
    async unarchiveSession(sessionId) {
      calls.sessionActions.push({ action: 'unarchive', sessionId })
      archivedIds = archivedIds.filter(id => id !== sessionId)
    },
    async archiveAllSessions(workspaceId) {
      calls.workspaceActions.push({ action: 'archive-all-sessions', workspaceId })
      const target = workspaces.find(item => item.id === workspaceId)
      if (!target) return undefined
      const candidates = target.sessionIds.filter(id => !archivedIds.includes(id))
      if (candidates.some(id => sessionItems.some(session => session.sessionId === id && session.running))) {
        const error = new Error('workspace sessions are active')
        error.name = 'WorkspaceActiveSessionsError'
        throw error
      }
      archivedIds = [...archivedIds, ...candidates]
      pinnedIds = pinnedIds.filter(id => !candidates.includes(id))
      return candidates
    },
    async archiveWorkspace(input) {
      calls.workspaceActions.push({ action: 'archive', workspaceId: input?.workspaceId })
      if (!workspaces.some(item => item.id === input?.workspaceId)) throw new Error('workspace not found')
      if (!archivedWorkspaceIds.includes(input.workspaceId)) archivedWorkspaceIds.push(input.workspaceId)
      return { archivedWorkspaces: archivedWorkspaceIds.map(workspaceId => ({ workspaceId, archivedAt: 1 })) }
    },
    async archivedWorkspacesReadOnly() {
      return { archivedWorkspaces: archivedWorkspaceIds.map(workspaceId => ({ workspaceId, archivedAt: 1 })) }
    },
    async deleteSession(sessionId) {
      calls.sessionDeletes.push(sessionId)
      const index = sessionItems.findIndex(session => session.sessionId === sessionId)
      if (index >= 0) sessionItems.splice(index, 1)
      for (const item of workspaces) item.sessionIds = item.sessionIds.filter(id => id !== sessionId)
      archivedIds = archivedIds.filter(id => id !== sessionId)
      pinnedIds = pinnedIds.filter(id => id !== sessionId)
      return { deleted: true }
    },
  }
  if (options.disableArchiveManager) {
    delete registry.archiveWorkspace
    delete registry.archivedWorkspacesReadOnly
    delete registry.deleteSession
  }
  const fakeSettings = options.noSettings ? null : createFakeSettings(options)
  const listeners = new Map()
  const ctx = {
    sessionController: controller,
    workspaceRegistry: registry,
    on(name, listener) {
      listeners.set(name, listener)
      return () => listeners.delete(name)
    },
    speechController: {
      async catalog() {
        return {
          providers: [{ id: 'sensevoice', name: 'SenseVoice', location: 'host-local', languages: ['zh'],
            preparation: { phase: 'ready', downloadSources: ['https://secret/source'] } }],
          selection: { mode: 'auto', providerId: 'sensevoice', language: 'zh' },
          maxAudioBytes: 4096, maxDurationSeconds: 30,
        }
      },
      async transcribe(request, signal) {
        calls.speechActions.push({ audioLength: request.audioBase64.length, providerId: request.providerId,
          language: request.language, aborted: signal.aborted })
        return { text: '你好 world', audioSeconds: 1.5, inferenceSeconds: 0.2 }
      },
    },
    pluginManager: {
      async listBundles() {
        return [
          {
            name: 'dsh-demo', version: '1.2.3', enabled: true, official: false, installed: true,
            removable: true, availability: 'profile', source: 'C:/secret/plugin/path',
            meta: { title: { zh: '演示插件', en: 'Demo plugin' }, description: '演示说明' },
            rows: [{ rowId: 'a' }, { rowId: 'b' }],
          },
          { name: 'dsh-off', version: '0.1.0', enabled: false, installed: true, rows: [] },
          {
            name: '@deepseek-ai/dsh-read-aloud-bundle', version: '0.4.0-rc.2', enabled: false,
            official: true, installed: false, rows: [],
          },
          {
            name: '@deepseek-ai/dsh-optional-off', version: '0.4.0-rc.2', enabled: false,
            official: true, installed: false, listedByDefault: false, rows: [],
          },
          { name: '@deepseek-ai/dsh-base', version: '0.4.0-rc.2', enabled: true, official: false, rows: [] },
        ]
      },
      async setBundleEnabled(name, enabled) {
        calls.pluginActions.push({ name, enabled })
        return {
          changed: true, application: 'restart-required', stage: 'enable', target: name,
          enabled, restartReason: 'unmanaged-plugin', warnings: ['w1'], error: null,
          packageResult: { output: 'must-not-leak' },
        }
      },
    },
  }
  ctx.agentPresets = {
    async remoteExportList() {
      return {
        presets: [
          { id: 'chat', name: 'Chat', description: 'General conversation', isDefault: true },
          { id: 'standard', name: 'Standard', description: 'Full coding tools' },
          { id: 'broken', name: 'Broken', broken: 'failed to activate' },
        ],
      }
    },
  }
  ctx.permissionPresets = {
    catalog() {
      return {
        options: permissionOptions.map(option => ({ ...option })),
        defaultOptions: permissionOptions.map(option => ({ ...option })),
        defaultPreset: 'workspace-write',
      }
    },
    setPreset(request) {
      calls.permissionSet.push(request)
      if (!permissionOptions.some(option => option.value === request.preset)) {
        const error = new Error('unknown preset')
        error.code = 'gateway/bad-request'
        throw error
      }
      const item = sessionItems.find(session => session.sessionId === request.sessionId)
      if (item) {
        item.projections = item.projections || { kind: 'sequenced', asOfSeq: 4, values: {} }
        item.projections.values = item.projections.values || {}
        item.projections.values.permissions = { currentValue: request.preset }
      }
      return { currentValue: request.preset }
    },
  }
  ctx.modelController = {
    async catalog() {
      return {
        default: { provider: 'deepseek', model: 'deepseek-chat', reasoningEffort: 'high' },
        groups: modelGroups,
        failures: [],
      }
    },
  }
  if (fakeSettings) ctx.settings = fakeSettings.service
  if (options.closedArchiveDomainBeforeStart) {
    registry.archivedWorkspacesDomainPromise = { stale: true }
    registry.archivedWorkspacesReadOnly = async function () {
      if (Object.prototype.hasOwnProperty.call(this, 'archivedWorkspacesDomainPromise')) {
        throw new Error("domain 'archive_manager_workspaces' is closed")
      }
      return { archivedWorkspaces: archivedWorkspaceIds.map(workspaceId => ({ workspaceId, archivedAt: 1 })) }
    }
  }
  const gateway = new HarmonyGateway(ctx, { host: '127.0.0.1', port: 0, stateDir, mobileWorkspacePath: mobilePath, pairingCode: PAIR_CODE })
  await gateway.start()
  return { gateway, temp, calls, followRequests, settings: fakeSettings, workspaces, sessionItems, listeners }
}

function url(gateway, pathname) {
  return `http://127.0.0.1:${gateway.port}${pathname}`
}

test('gateway pairs, lists, creates, prompts, cancels and streams', async () => {
  const { gateway, temp, calls, followRequests } = await setup()
  try {
    assert.equal((await fetch(url(gateway, '/v1/health'))).status, 200)
    assert.equal((await fetch(url(gateway, '/v1/bootstrap'))).status, 401)
    assert.equal((await fetch(url(gateway, '/v1/pair'), { method: 'POST', body: JSON.stringify({ code: 'wrong' }) })).status, 403)

    const pairResponse = await fetch(url(gateway, '/v1/pair'), {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ code: PAIR_CODE, deviceName: 'MatePad 测试', platform: 'HarmonyOS' }),
    })
    assert.equal(pairResponse.status, 200)
    const paired = await pairResponse.json()
    assert.ok(paired.token.length > 20)
    assert.equal(paired.defaultWorkspaceId, 'ws-mobile')
    const auth = { authorization: `Bearer ${paired.token}`, 'content-type': 'application/json' }

    const bootstrap = await (await fetch(url(gateway, '/v1/bootstrap'), { headers: auth })).json()
    assert.equal(bootstrap.workspaces[0].isDefault, true)
    assert.deepEqual(bootstrap.sessions.map(session => session.id), ['session-existing'])
    assert.equal(bootstrap.sessions[0].title, '旧会话')

    const createdResponse = await fetch(url(gateway, '/v1/sessions'), {
      method: 'POST', headers: auth, body: JSON.stringify({ workspaceId: 'ws-mobile' }),
    })
    assert.equal(createdResponse.status, 200)
    const created = await createdResponse.json()
    assert.equal(created.session.id, 'session-created')
    assert.deepEqual(calls.create, [{ workspaceId: 'ws-mobile' }])

    const image = Buffer.from('fake-image').toString('base64')
    const promptResponse = await fetch(url(gateway, '/v1/sessions/session-created/prompts'), {
      method: 'POST', headers: auth,
      body: JSON.stringify({ requestId: 'req-9', text: '请讲解', images: [{ mediaType: 'image/png', data: image, name: '题.png' }] }),
    })
    assert.equal(promptResponse.status, 200)
    assert.equal(calls.prompt.length, 1)
    assert.equal(calls.prompt[0].sessionId, 'session-created')
    assert.equal(calls.prompt[0].requestId, 'req-9')
    assert.equal(calls.prompt[0].content[0].type, 'image')
    assert.equal(calls.prompt[0].content[1].text, '请讲解')
    assert.equal(calls.prompt[0].mode, 'queue')
    assert.equal((await promptResponse.json()).mode, 'queue')

    const steerResponse = await fetch(url(gateway, '/v1/sessions/session-created/prompts'), {
      method: 'POST', headers: auth,
      body: JSON.stringify({ requestId: 'req-10', text: '先停一下，换个方向', mode: 'steer' }),
    })
    assert.equal(steerResponse.status, 200)
    assert.equal(calls.prompt.length, 2)
    assert.equal(calls.prompt[1].mode, 'steer')
    assert.equal((await steerResponse.json()).mode, 'steer')

    const cancel = await (await fetch(url(gateway, '/v1/sessions/session-created/cancel'), { method: 'POST', headers: auth })).json()
    assert.equal(cancel.accepted, true)
    assert.deepEqual(calls.cancel, [{ sessionId: 'session-created' }])

    const abort = new AbortController()
    const stream = await fetch(url(gateway, '/v1/sessions/session-existing/stream'), { headers: auth, signal: abort.signal })
    assert.equal(stream.status, 200)
    assert.match(stream.headers.get('content-type') || '', /ndjson/)
    const reader = stream.body.getReader()
    const decoder = new TextDecoder()
    let buffer = ''
    while (!buffer.includes('\n')) {
      const { value, done } = await reader.read()
      assert.equal(done, false)
      buffer += decoder.decode(value, { stream: true })
    }
    const snapshot = JSON.parse(buffer.slice(0, buffer.indexOf('\n')))
    assert.equal(snapshot.type, 'snapshot')
    assert.equal(snapshot.cursor, 2)
    assert.equal(snapshot.running, true)
    assert.equal(snapshot.items[0].text, '你好')
    assert.equal(followRequests[0].assistantStream, true)
    assert.equal(followRequests[0].address.sessionId, 'session-existing')
    abort.abort()

    const admin = await (await fetch(url(gateway, '/'))).text()
    assert.match(admin, new RegExp(PAIR_CODE))
    assert.match(admin, /MatePad 测试/)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('gateway rejects malformed prompts and oversized images', async () => {
  const { gateway, temp } = await setup()
  try {
    const paired = await (await fetch(url(gateway, '/v1/pair'), {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code: PAIR_CODE }),
    })).json()
    const headers = { authorization: `Bearer ${paired.token}`, 'content-type': 'application/json' }
    const empty = await fetch(url(gateway, '/v1/sessions/s/prompts'), { method: 'POST', headers, body: JSON.stringify({ text: '   ' }) })
    assert.equal(empty.status, 400)
    const badImage = await fetch(url(gateway, '/v1/sessions/s/prompts'), {
      method: 'POST', headers, body: JSON.stringify({ images: [{ mediaType: 'text/plain', data: 'abc' }] }),
    })
    assert.equal(badImage.status, 400)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('a paired device can revoke its own token', async () => {
  const { gateway, temp } = await setup()
  try {
    const paired = await (await fetch(url(gateway, '/v1/pair'), {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code: PAIR_CODE, deviceName: 'revoke-test' }),
    })).json()
    const headers = { authorization: `Bearer ${paired.token}`, 'content-type': 'application/json' }
    const revokeResponse = await fetch(url(gateway, '/v1/device/revoke'), { method: 'POST', headers, body: '{}' })
    assert.equal(revokeResponse.status, 200)
    assert.equal((await revokeResponse.json()).revoked, true)
    const after = await fetch(url(gateway, '/v1/bootstrap'), { headers })
    assert.equal(after.status, 401)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('paired devices can list and remove other devices but not themselves through device management', async () => {
  const { gateway, temp } = await setup()
  try {
    const pair = async (name) => (await (await fetch(url(gateway, '/v1/pair'), {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code: PAIR_CODE, deviceName: name }),
    })).json())
    const first = await pair('tablet-one')
    const second = await pair('phone-two')
    const firstHeaders = { authorization: `Bearer ${first.token}`, 'content-type': 'application/json' }
    const listResponse = await fetch(url(gateway, '/v1/devices'), { headers: firstHeaders })
    assert.equal(listResponse.status, 200)
    const listed = await listResponse.json()
    assert.equal(listed.currentDeviceId, first.device.id)
    assert.deepEqual(listed.devices.map(device => device.name), ['tablet-one', 'phone-two'])
    assert.ok(listed.devices.every(device => !('tokenHash' in device)))

    const selfAttempt = await fetch(url(gateway, '/v1/devices/revoke'), {
      method: 'POST', headers: firstHeaders, body: JSON.stringify({ id: first.device.id }),
    })
    assert.equal(selfAttempt.status, 400)
    const removesOther = await fetch(url(gateway, '/v1/devices/revoke'), {
      method: 'POST', headers: firstHeaders, body: JSON.stringify({ id: second.device.id }),
    })
    assert.equal(removesOther.status, 200)
    const after = await (await fetch(url(gateway, '/v1/devices'), { headers: firstHeaders })).json()
    assert.deepEqual(after.devices.map(device => device.name), ['tablet-one'])
    const secondAfter = await fetch(url(gateway, '/v1/bootstrap'), {
      headers: { authorization: `Bearer ${second.token}` },
    })
    assert.equal(secondAfter.status, 401)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

async function pairHeaders(gateway, name = 'preferences-test') {
  const paired = await (await fetch(url(gateway, '/v1/pair'), {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ code: PAIR_CODE, deviceName: name }),
  })).json()
  return { authorization: `Bearer ${paired.token}`, 'content-type': 'application/json' }
}

test('preferences read allowlisted DSH names and never return unrelated settings', async () => {
  const { gateway, temp } = await setup()
  try {
    assert.equal((await fetch(url(gateway, '/v1/preferences'))).status, 401)
    const headers = await pairHeaders(gateway)
    const response = await fetch(url(gateway, '/v1/preferences'), { headers })
    assert.equal(response.status, 200)
    const body = await response.json()
    assert.deepEqual(body.settings.language, {
      available: true, value: null, revision: 5, hasUserValue: false,
    })
    assert.deepEqual(body.settings.appearance, {
      available: true, value: 'system', revision: 9, hasUserValue: false,
    })
    const raw = JSON.stringify(body)
    assert.ok(!raw.includes('must-not-leak'))
    assert.ok(!raw.includes('unrelated'))
    assert.ok(!('fontSize' in body.settings.appearance))
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('preferences map DSH-backed language and appearance writes with revision checks', async () => {
  const { gateway, temp, settings } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    const patch = async body => fetch(url(gateway, '/v1/preferences'), {
      method: 'PATCH', headers, body: JSON.stringify(body),
    })
    const setLanguage = await patch({ language: 'zh', expectedRevision: { language: 5 } })
    assert.equal(setLanguage.status, 200)
    let body = await setLanguage.json()
    assert.equal(body.settings.language.value, 'zh')
    assert.equal(body.settings.language.revision, 6)
    assert.equal(body.settings.language.hasUserValue, true)
    assert.deepEqual(settings.calls.update.at(-1), {
      ns: 'include:locale', patch: { preference: 'zh' }, expected: 5,
    })

    const clearLanguage = await patch({ language: null, expectedRevision: { language: 6 } })
    assert.equal(clearLanguage.status, 200)
    body = await clearLanguage.json()
    assert.equal(body.settings.language.value, null)
    assert.equal(body.settings.language.revision, 7)
    assert.equal(body.settings.language.hasUserValue, false)
    assert.deepEqual(settings.calls.mutate.at(-1), {
      ns: 'include:locale', ops: [{ op: 'unset', path: ['preference'] }], expected: 6,
    })

    const setAppearance = await patch({ appearance: 'dark', expectedRevision: { appearance: 9 } })
    assert.equal(setAppearance.status, 200)
    body = await setAppearance.json()
    assert.equal(body.settings.appearance.value, 'dark')
    assert.equal(body.settings.appearance.revision, 10)
    assert.equal(body.settings.language.value, null)
    assert.deepEqual(settings.calls.update.at(-1), {
      ns: 'include:ui-theme', patch: { preference: 'dark' }, expected: 9,
    })

    const conflict = await patch({ appearance: 'light', expectedRevision: { appearance: 9 } })
    assert.equal(conflict.status, 409)
    body = await conflict.json()
    assert.equal(body.error.code, 'preferences/conflict')
    assert.equal(body.settings.appearance.value, 'dark')
    assert.equal(body.settings.appearance.revision, 10)
    assert.equal(settings.calls.update.length, 2)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('preferences reject malformed, multi-field and unsupported updates', async () => {
  const { gateway, temp, settings } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    const patch = async body => fetch(url(gateway, '/v1/preferences'), {
      method: 'PATCH', headers, body: JSON.stringify(body),
    })
    for (const body of [
      {},
      { language: 'zh', appearance: 'dark' },
      { language: 'zh', token: 'x' },
      { language: 'it' },
      { appearance: 'auto' },
      { language: 'en', expectedRevision: 5 },
      { language: 'en', expectedRevision: { appearance: 9 } },
      { language: 'en', expectedRevision: { language: -1 } },
    ]) {
      assert.equal((await patch(body)).status, 400, JSON.stringify(body))
    }
    assert.equal(settings.calls.update.length, 0)
    assert.equal(settings.calls.mutate.length, 0)
    const language = await (await fetch(url(gateway, '/v1/preferences'), { headers })).json()
    assert.equal(language.settings.language.value, null)
    assert.equal(language.settings.appearance.value, 'system')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('preferences degrade per namespace and handle an absent settings service', async () => {
  const missing = await setup({ omitNamespaces: ['locale'] })
  try {
    const headers = await pairHeaders(missing.gateway)
    const snapshot = await (await fetch(url(missing.gateway, '/v1/preferences'), { headers })).json()
    assert.equal(snapshot.settings.language.available, false)
    assert.equal(snapshot.settings.appearance.available, true)
    const unavailable = await fetch(url(missing.gateway, '/v1/preferences'), {
      method: 'PATCH', headers, body: JSON.stringify({ language: 'en' }),
    })
    assert.equal(unavailable.status, 503)
    assert.equal(unavailable.ok, false)
    const other = await fetch(url(missing.gateway, '/v1/preferences'), {
      method: 'PATCH', headers, body: JSON.stringify({ appearance: 'light' }),
    })
    assert.equal(other.status, 200)
    assert.equal((await other.json()).settings.appearance.value, 'light')
  } finally {
    await missing.gateway.stop()
    await rm(missing.temp, { recursive: true, force: true })
  }

  const none = await setup({ noSettings: true })
  try {
    const headers = await pairHeaders(none.gateway)
    const snapshot = await (await fetch(url(none.gateway, '/v1/preferences'), { headers })).json()
    assert.equal(snapshot.settings.language.available, false)
    assert.equal(snapshot.settings.appearance.available, false)
    const write = await fetch(url(none.gateway, '/v1/preferences'), {
      method: 'PATCH', headers, body: JSON.stringify({ appearance: 'dark' }),
    })
    assert.equal(write.status, 503)
  } finally {
    await none.gateway.stop()
    await rm(none.temp, { recursive: true, force: true })
  }
})

test('preferences resolve profile-local entry names without wildcard access', async () => {
  const { gateway, temp, settings } = await setup({ namespacePrefix: '' })
  try {
    const headers = await pairHeaders(gateway)
    const response = await fetch(url(gateway, '/v1/preferences'), {
      method: 'PATCH', headers, body: JSON.stringify({ appearance: 'light' }),
    })
    assert.equal(response.status, 200)
    assert.equal((await response.json()).settings.appearance.value, 'light')
    assert.equal(settings.calls.update.at(-1).ns, 'ui-theme')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('preferences leave an inherited HMR transaction before writing DSH settings', async () => {
  const { gateway, temp } = await setup()
  try {
    let exits = 0
    gateway.ctx.get = name => name === 'hmr'
      ? { executing: { exit: operation => { exits += 1; return operation() } } }
      : undefined
    const headers = await pairHeaders(gateway)
    const response = await fetch(url(gateway, '/v1/preferences'), {
      method: 'PATCH', headers, body: JSON.stringify({ language: 'en' }),
    })
    assert.equal(response.status, 200)
    assert.equal(exits, 1)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('bootstrap exposes workspace parent ids and the authoritative archived/pinned session ids', async () => {
  const { gateway, temp } = await setup({
    archivedSessionIds: ['session-existing'],
    pinnedSessionIds: ['session-existing'],
  })
  try {
    const headers = await pairHeaders(gateway)
    const directories = new Map([
      ['env-parent', 'C:\\work'],
      ['env-child', 'C:\\work\\child'],
      ['env-other', 'C:\\other'],
    ])
    gateway.ctx.workspaceRegistry.environments = {
      mainDirectory(id) {
        if (!directories.has(id)) throw new Error(`unknown environment ${id}`)
        return directories.get(id)
      },
    }
    const parent = {
      id: 'ws-parent', title: 'Parent', defaultEnvironmentId: 'env-parent', sessionIds: [],
    }
    const child = {
      id: 'ws-child', title: 'Child', defaultEnvironmentId: 'env-child',
      sessionIds: ['session-existing'],
    }
    const other = {
      id: 'ws-other', title: 'Other', defaultEnvironmentId: 'env-other', sessionIds: [],
    }
    gateway.ctx.workspaceRegistry.list = () => [parent, other, child]

    const response = await fetch(url(gateway, '/v1/bootstrap'), { headers })
    assert.equal(response.status, 200)
    const bootstrap = await response.json()
    assert.deepEqual(bootstrap.workspaces.map(workspace => workspace.id), ['ws-parent', 'ws-other', 'ws-child'])
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === 'ws-parent').parentId, undefined)
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === 'ws-child').parentId, 'ws-parent')
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === 'ws-other').parentId, undefined)
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === 'ws-child').path, 'C:\\work\\child')
    assert.deepEqual(bootstrap.archivedSessionIds, ['session-existing'])
    assert.deepEqual(bootstrap.pinnedSessionIds, ['session-existing'])

    const sessions = await (await fetch(url(gateway, '/v1/sessions'), { headers })).json()
    assert.deepEqual(sessions.archivedSessionIds, ['session-existing'])
    assert.deepEqual(sessions.pinnedSessionIds, ['session-existing'])
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('sessions belong to workspaces only by durable workspace accounting, not by cwd', async () => {
  const { gateway, temp, workspaces, sessionItems } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    sessionItems.push({
      sessionId: 'session-by-cwd-only', updatedAt: 700, running: false, blank: false, agentAvailable: true,
      cwd: workspaces[0].path,
      projections: { kind: 'sequenced', asOfSeq: 1, values: { title: '未归属目录会话' } },
    })
    const bootstrap = await (await fetch(url(gateway, '/v1/bootstrap'), { headers })).json()
    assert.equal(bootstrap.sessions.find(session => session.id === 'session-existing').workspaceId, 'ws-mobile')
    assert.equal(bootstrap.sessions.find(session => session.id === 'session-by-cwd-only').workspaceId, '')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('session actions pin, archive, unarchive and unpin with updated workspace lists', async () => {
  const { gateway, temp, calls } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    const action = async (name, sessionIds) => {
      const response = await fetch(url(gateway, '/v1/sessions/actions'), {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ action: name, sessionIds }),
      })
      return { status: response.status, body: await response.json() }
    }

    let result = await action('pin', ['session-existing'])
    assert.equal(result.status, 200)
    assert.deepEqual(result.body.pinnedSessionIds, ['session-existing'])
    assert.deepEqual(result.body.archivedSessionIds, [])
    assert.deepEqual(result.body.processedSessionIds, ['session-existing'])

    result = await action('pin', ['session-existing'])
    assert.equal(result.status, 200)
    assert.equal(calls.sessionActions.length, 1)

    result = await action('archive', ['session-existing'])
    assert.equal(result.status, 200)
    assert.deepEqual(result.body.archivedSessionIds, ['session-existing'])
    assert.deepEqual(result.body.pinnedSessionIds, [])

    result = await action('unarchive', ['session-existing', 'session-not-visible'])
    assert.equal(result.status, 200)
    assert.deepEqual(result.body.archivedSessionIds, [])
    assert.deepEqual(result.body.processedSessionIds, ['session-existing', 'session-not-visible'])

    result = await action('unpin', ['session-existing'])
    assert.equal(result.status, 200)
    assert.deepEqual(result.body.pinnedSessionIds, [])
    assert.deepEqual(calls.sessionActions.map(call => call.action), ['pin', 'archive', 'unarchive'])
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('archiving a running session is rejected before any workspace mutation', async () => {
  const { gateway, temp, calls } = await setup({ runningSessionIds: ['session-existing'] })
  try {
    const headers = await pairHeaders(gateway)
    const response = await fetch(url(gateway, '/v1/sessions/actions'), {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ action: 'archive', sessionIds: ['session-existing'] }),
    })
    assert.equal(response.status, 409)
    const body = await response.json()
    assert.equal(body.error.code, 'workspace/session-active')
    assert.equal(calls.sessionActions.length, 0)
    assert.deepEqual(gateway.workspaceLists().archivedSessionIds, [])
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('session actions validate action, ids, archived pinning and unknown sessions', async () => {
  const { gateway, temp, calls } = await setup({ archivedSessionIds: ['session-existing'] })
  try {
    const headers = await pairHeaders(gateway)
    const post = async body => {
      const response = await fetch(url(gateway, '/v1/sessions/actions'), {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })
      return { status: response.status, body: await response.json() }
    }
    assert.equal((await post({ action: 'delete', sessionIds: ['session-existing'] })).status, 400)
    assert.equal((await post({ action: 'pin', sessionIds: [] })).status, 400)
    const archivedPin = await post({ action: 'pin', sessionIds: ['session-existing'] })
    assert.equal(archivedPin.status, 409)
    assert.equal(archivedPin.body.error.code, 'sessions/archived')
    assert.equal((await post({ action: 'archive', sessionIds: ['session-missing'] })).status, 404)
    assert.equal(calls.sessionActions.length, 0)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('session rename trims titles, persists in the session projection and validates input', async () => {
  const { gateway, temp, calls } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    const post = async (sessionId, body) => {
      const response = await fetch(url(gateway, `/v1/sessions/${sessionId}/rename`), {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })
      return { status: response.status, body: await response.json() }
    }
    const renamed = await post('session-existing', { title: '  新标题  ' })
    assert.equal(renamed.status, 200)
    assert.equal(renamed.body.title, '新标题')
    assert.deepEqual(calls.sessionRenames, [{ sessionId: 'session-existing', title: '新标题' }])
    const bootstrap = await (await fetch(url(gateway, '/v1/bootstrap'), { headers })).json()
    assert.equal(bootstrap.sessions[0].title, '新标题')
    assert.equal((await post('session-existing', { title: '   ' })).status, 400)
    assert.equal((await post('session-missing', { title: '新标题' })).status, 404)
    assert.equal((await post('session-blank', { title: '新标题' })).status, 404)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('session delete calls the archive-manager registry method and rejects running sessions', async () => {
  const first = await setup({ archivedSessionIds: ['session-existing'], pinnedSessionIds: ['session-existing'] })
  try {
    const headers = await pairHeaders(first.gateway)
    const response = await fetch(url(first.gateway, '/v1/sessions/session-existing/delete'), {
      method: 'POST', headers,
    })
    assert.equal(response.status, 200)
    assert.deepEqual(await response.json(), { ok: true, deleted: true, sessionId: 'session-existing' })
    assert.deepEqual(first.calls.sessionDeletes, ['session-existing'])
    const bootstrap = await (await fetch(url(first.gateway, '/v1/bootstrap'), { headers })).json()
    assert.deepEqual(bootstrap.sessions.map(session => session.id), [])
    assert.deepEqual(bootstrap.archivedSessionIds, [])
    assert.deepEqual(bootstrap.pinnedSessionIds, [])
    const missing = await fetch(url(first.gateway, '/v1/sessions/session-existing/delete'), { method: 'POST', headers })
    assert.equal(missing.status, 404)
  } finally {
    await first.gateway.stop()
    await rm(first.temp, { recursive: true, force: true })
  }

  const second = await setup({ runningSessionIds: ['session-existing'] })
  try {
    const headers = await pairHeaders(second.gateway)
    const response = await fetch(url(second.gateway, '/v1/sessions/session-existing/delete'), {
      method: 'POST', headers,
    })
    assert.equal(response.status, 409)
    assert.equal((await response.json()).error.code, 'workspace/session-active')
    assert.deepEqual(second.calls.sessionDeletes, [])
  } finally {
    await second.gateway.stop()
    await rm(second.temp, { recursive: true, force: true })
  }
})

test('workspace rename persists through the registry and allows blank-free duplicate titles', async () => {
  const { gateway, temp, workspaces } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    const rename = async (workspaceId, title) => {
      const response = await fetch(url(gateway, `/v1/workspaces/${workspaceId}/rename`), {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ title }),
      })
      return { status: response.status, body: await response.json() }
    }
    const renamed = await rename('ws-mobile', '  我的工作区  ')
    assert.equal(renamed.status, 200)
    assert.equal(renamed.body.title, '我的工作区')
    assert.equal(workspaces[0].title, '我的工作区')
    const bootstrap = await (await fetch(url(gateway, '/v1/bootstrap'), { headers })).json()
    assert.equal(bootstrap.workspaces[0].title, '我的工作区')
    workspaces.push({
      id: 'ws-other', title: '其他', path: path.join(temp, 'other'), sessionIds: [],
      async setTitle(title) { this.title = title },
    })
    const duplicate = await rename('ws-other', '我的工作区')
    assert.equal(duplicate.status, 200)
    assert.equal(duplicate.body.title, '我的工作区')
    assert.equal(workspaces[1].title, '我的工作区')
    assert.equal((await rename('ws-mobile', '  ')).status, 400)
    assert.equal((await rename('ws-missing', '新的')).status, 404)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('workspace delete removes only the registration and exposes its sessions as ungrouped', async () => {
  const first = await setup()
  try {
    const headers = await pairHeaders(first.gateway)
    const otherPath = path.join(first.temp, 'other')
    first.workspaces.push({
      id: 'ws-other', title: '其他', path: otherPath, sessionIds: ['session-other'],
      async setTitle(title) { this.title = title },
    })
    first.sessionItems.push({
      sessionId: 'session-other', updatedAt: 800, running: false, blank: false, agentAvailable: true,
      cwd: otherPath, projections: { kind: 'sequenced', asOfSeq: 1, values: { title: '其他会话' } },
    })
    let bootstrap = await (await fetch(url(first.gateway, '/v1/bootstrap'), { headers })).json()
    assert.equal(bootstrap.sessions.find(session => session.id === 'session-other').workspaceId, 'ws-other')
    const response = await fetch(url(first.gateway, '/v1/workspaces/ws-other/delete'), {
      method: 'POST', headers,
    })
    assert.equal(response.status, 200)
    const deleted = await response.json()
    assert.equal(deleted.deleted, true)
    assert.deepEqual(deleted.ungroupedSessionIds, ['session-other'])
    bootstrap = await (await fetch(url(first.gateway, '/v1/bootstrap'), { headers })).json()
    assert.deepEqual(bootstrap.workspaces.map(workspace => workspace.id), ['ws-mobile'])
    assert.equal(bootstrap.sessions.find(session => session.id === 'session-other').workspaceId, '')
    const protectedDefault = await fetch(url(first.gateway, '/v1/workspaces/ws-mobile/delete'), {
      method: 'POST', headers,
    })
    assert.equal(protectedDefault.status, 409)
    assert.equal((await protectedDefault.json()).error.code, 'workspace/default-protected')
  } finally {
    await first.gateway.stop()
    await rm(first.temp, { recursive: true, force: true })
  }

  const second = await setup()
  try {
    const headers = await pairHeaders(second.gateway)
    const otherPath = path.join(second.temp, 'other')
    second.workspaces.push({
      id: 'ws-other', title: '其他', path: otherPath, sessionIds: ['session-other'],
      async setTitle(title) { this.title = title },
    })
    second.sessionItems.push({
      sessionId: 'session-other', updatedAt: 800, running: true, blank: false, agentAvailable: true,
      cwd: otherPath, projections: { kind: 'sequenced', asOfSeq: 1, values: { title: '其他会话' } },
    })
    const response = await fetch(url(second.gateway, '/v1/workspaces/ws-other/delete'), {
      method: 'POST', headers,
    })
    assert.equal(response.status, 409)
    assert.equal((await response.json()).error.code, 'workspace/sessions-active')
    assert.ok(second.workspaces.some(workspace => workspace.id === 'ws-other'))
  } finally {
    await second.gateway.stop()
    await rm(second.temp, { recursive: true, force: true })
  }
})

test('workspace archive hides only the archived workspace and its sessions', async () => {
  const { gateway, temp, workspaces, sessionItems, calls } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    const otherPath = path.join(temp, 'other')
    workspaces.push({
      id: 'ws-other', title: '其他', path: otherPath, sessionIds: ['session-other'],
      async setTitle(title) { this.title = title },
    })
    sessionItems.push({
      sessionId: 'session-other', updatedAt: 800, running: false, blank: false, agentAvailable: true,
      cwd: otherPath, projections: { kind: 'sequenced', asOfSeq: 1, values: { title: '其他会话' } },
    })
    const response = await fetch(url(gateway, '/v1/workspaces/ws-other/archive'), {
      method: 'POST', headers,
    })
    assert.equal(response.status, 200)
    assert.deepEqual(calls.workspaceActions, [{ action: 'archive', workspaceId: 'ws-other' }])
    const bootstrap = await (await fetch(url(gateway, '/v1/bootstrap'), { headers })).json()
    assert.deepEqual(bootstrap.workspaces.map(workspace => workspace.id), ['ws-mobile'])
    assert.deepEqual(bootstrap.sessions.map(session => session.id), ['session-existing'])
    const protectedDefault = await fetch(url(gateway, '/v1/workspaces/ws-mobile/archive'), {
      method: 'POST', headers,
    })
    assert.equal(protectedDefault.status, 409)
    assert.equal((await protectedDefault.json()).error.code, 'workspace/default-protected')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('workspace archive-all-sessions updates the archive set atomically and refuses active work', async () => {
  const first = await setup()
  try {
    const headers = await pairHeaders(first.gateway)
    const otherPath = path.join(first.temp, 'other')
    first.workspaces.push({
      id: 'ws-other', title: '其他', path: otherPath, sessionIds: ['session-other'],
      async setTitle(title) { this.title = title },
    })
    first.sessionItems.push({
      sessionId: 'session-other', updatedAt: 800, running: false, blank: false, agentAvailable: true,
      cwd: otherPath, projections: { kind: 'sequenced', asOfSeq: 1, values: { title: '其他会话' } },
    })
    const response = await fetch(url(first.gateway, '/v1/workspaces/ws-other/archive-all-sessions'), {
      method: 'POST', headers,
    })
    assert.equal(response.status, 200)
    const body = await response.json()
    assert.deepEqual(body.newlyArchivedSessionIds, ['session-other'])
    assert.deepEqual(body.archivedSessionIds, ['session-other'])
    const bootstrap = await (await fetch(url(first.gateway, '/v1/bootstrap'), { headers })).json()
    assert.ok(bootstrap.workspaces.some(workspace => workspace.id === 'ws-other'))
    assert.ok(bootstrap.archivedSessionIds.includes('session-other'))
  } finally {
    await first.gateway.stop()
    await rm(first.temp, { recursive: true, force: true })
  }

  const second = await setup()
  try {
    const headers = await pairHeaders(second.gateway)
    const otherPath = path.join(second.temp, 'other')
    second.workspaces.push({
      id: 'ws-other', title: '其他', path: otherPath, sessionIds: ['session-other'],
      async setTitle(title) { this.title = title },
    })
    second.sessionItems.push({
      sessionId: 'session-other', updatedAt: 800, running: true, blank: false, agentAvailable: true,
      cwd: otherPath, projections: { kind: 'sequenced', asOfSeq: 1, values: { title: '其他会话' } },
    })
    const response = await fetch(url(second.gateway, '/v1/workspaces/ws-other/archive-all-sessions'), {
      method: 'POST', headers,
    })
    assert.equal(response.status, 409)
    assert.equal((await response.json()).error.code, 'workspace/sessions-active')
    assert.deepEqual(second.gateway.workspaceLists().archivedSessionIds, [])
  } finally {
    await second.gateway.stop()
    await rm(second.temp, { recursive: true, force: true })
  }
})

test('archive-manager backed routes report a clear 503 when its methods are unavailable', async () => {
  const { gateway, temp, workspaces } = await setup({ disableArchiveManager: true })
  try {
    const headers = await pairHeaders(gateway)
    const otherPath = path.join(temp, 'other')
    workspaces.push({
      id: 'ws-other', title: '其他', path: otherPath, sessionIds: [],
      async setTitle(title) { this.title = title },
    })
    const archive = await fetch(url(gateway, '/v1/workspaces/ws-other/archive'), { method: 'POST', headers })
    assert.equal(archive.status, 503)
    assert.equal((await archive.json()).error.code, 'workspaces/archive-unavailable')
    const remove = await fetch(url(gateway, '/v1/sessions/session-existing/delete'), { method: 'POST', headers })
    assert.equal(remove.status, 503)
    assert.equal((await remove.json()).error.code, 'sessions/delete-unavailable')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})
test('gateway rejects prompts on archived sessions and degrades reads when archive metadata fails', async () => {
  const first = await setup({ archivedSessionIds: ['session-existing'] })
  try {
    const headers = await pairHeaders(first.gateway)
    const response = await fetch(url(first.gateway, '/v1/sessions/session-existing/prompts'), {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ requestId: 'request-archived', text: 'hello', images: [] }),
    })
    assert.equal(response.status, 409)
    assert.equal((await response.json()).error.code, 'sessions/archived-readonly')
    assert.equal(first.calls.prompt.length, 0)
  } finally {
    await first.gateway.stop()
    await rm(first.temp, { recursive: true, force: true })
  }

  const second = await setup()
  try {
    const headers = await pairHeaders(second.gateway)
    second.gateway.ctx.workspaceRegistry.archivedWorkspacesReadOnly = async () => {
      throw new Error('archive metadata unavailable')
    }
    const response = await fetch(url(second.gateway, '/v1/bootstrap'), { headers })
    // Reads stay available and say so explicitly; archived filtering is skipped
    // rather than failing the whole bootstrap and making the App look offline.
    assert.equal(response.status, 200)
    const body = await response.json()
    assert.equal(body.archiveStateAvailable, false)
    assert.equal(body.sessions.some(session => session.id === 'session-existing'), true)
    const workspaces = await fetch(url(second.gateway, '/v1/workspaces'), { headers })
    assert.equal(workspaces.status, 200)
  } finally {
    await second.gateway.stop()
    await rm(second.temp, { recursive: true, force: true })
  }
})

test('gateway adds an existing directory as a DSH workspace and reports duplicates', async () => {
  const { gateway, temp, workspaces } = await setup()
  try {
    const headers = await pairHeaders(gateway)
    const directory = path.join(temp, 'notes')
    await mkdir(directory)
    const add = async body => {
      const response = await fetch(url(gateway, '/v1/workspaces'), {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })
      return { status: response.status, body: await response.json() }
    }
    const created = await add({ path: '  ' + directory + '  ' })
    assert.equal(created.status, 200)
    assert.equal(created.body.created, true)
    assert.equal(created.body.title, 'notes')
    assert.equal(created.body.path, directory)
    assert.ok(workspaces.some(workspace => workspace.id === created.body.workspaceId))

    const duplicate = await add({ path: directory, title: 'Another title' })
    assert.equal(duplicate.status, 200)
    assert.equal(duplicate.body.created, false)
    assert.equal(duplicate.body.workspaceId, created.body.workspaceId)
    assert.equal(duplicate.body.title, 'notes')

    const titledDir = path.join(temp, 'titled')
    await mkdir(titledDir)
    const titled = await add({ path: titledDir, title: '  项目笔记  ' })
    assert.equal(titled.status, 200)
    assert.equal(titled.body.created, true)
    assert.equal(titled.body.title, '项目笔记')

    const bootstrap = await (await fetch(url(gateway, '/v1/bootstrap'), { headers })).json()
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === created.body.workspaceId).path, directory)

    assert.equal((await add({ path: '   ' })).status, 400)
    const missing = await add({ path: path.join(temp, 'missing') })
    assert.equal(missing.status, 400)
    assert.equal(missing.body.error.code, 'workspaces/create-failed')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('filesystem directory browser lists only child folders and rejects invalid paths', async () => {
  const { gateway, temp } = await setup()
  try {
    const root = path.join(temp, 'browse')
    await mkdir(root)
    await mkdir(path.join(root, 'alpha'))
    await mkdir(path.join(root, 'beta'))
    await writeFile(path.join(root, 'note.txt'), 'not a folder')
    const headers = await pairHeaders(gateway, 'browser-test')
    assert.equal((await fetch(url(gateway, '/v1/fs/directories'))).status, 401)

    const response = await fetch(url(gateway, `/v1/fs/directories?path=${encodeURIComponent(root)}`), { headers })
    assert.equal(response.status, 200)
    const body = await response.json()
    assert.equal(body.path, await realpath(root))
    assert.equal(body.parent, path.dirname(await realpath(root)))
    assert.deepEqual(body.entries.map(entry => entry.name), ['alpha', 'beta'])
    assert.equal(body.entries[0].path, path.join(body.path, 'alpha'))
    assert.ok(body.roots.some(root => root.kind === 'home'))
    assert.ok(body.total >= 2)
    assert.equal(body.truncated, false)

    const relative = await fetch(url(gateway, '/v1/fs/directories?path=relative%2Fdir'), { headers })
    assert.equal(relative.status, 400)
    assert.equal((await relative.json()).error.code, 'filesystem/path-invalid')

    const missing = await fetch(url(gateway, `/v1/fs/directories?path=${encodeURIComponent(path.join(temp, 'missing'))}`), { headers })
    assert.equal(missing.status, 400)
    assert.equal((await missing.json()).error.code, 'filesystem/directory-unavailable')

    const file = await fetch(url(gateway, `/v1/fs/directories?path=${encodeURIComponent(path.join(temp, 'note.txt'))}`), { headers })
    assert.equal(file.status, 400)
    assert.equal((await file.json()).error.code, 'filesystem/directory-unavailable')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('workspace edit updates title and ordered folders while protecting the default primary folder', async () => {
  const { gateway, temp, calls, workspaces } = await setup()
  try {
    const headers = await pairHeaders(gateway, 'workspace-edit-test')
    const extra = path.join(temp, 'extra-folder')
    await mkdir(extra)
    const edit = async body => {
      const response = await fetch(url(gateway, '/v1/workspaces/ws-mobile/edit'), {
        method: 'POST',
        headers,
        body: JSON.stringify(body),
      })
      return { status: response.status, body: await response.json() }
    }
    const updated = await edit({ title: '  手机工作区  ', paths: [` ${path.join(temp, 'mobile-chat')} `, extra] })
    assert.equal(updated.status, 200)
    assert.equal(updated.body.title, '手机工作区')
    assert.equal(updated.body.path, path.join(temp, 'mobile-chat'))
    assert.deepEqual(updated.body.paths, [path.join(temp, 'mobile-chat'), extra])
    assert.equal(workspaces[0].title, '手机工作区')
    assert.deepEqual(workspaces[0].directories, [path.join(temp, 'mobile-chat'), extra])
    assert.deepEqual(calls.workspaceActions, [{
      action: 'set-resources',
      workspaceId: 'ws-mobile',
      paths: [path.join(temp, 'mobile-chat'), extra],
    }])

    const listed = await (await fetch(url(gateway, '/v1/workspaces'), { headers })).json()
    assert.deepEqual(listed.workspaces[0].paths, [path.join(temp, 'mobile-chat'), extra])
    assert.equal(listed.workspaces[0].path, path.join(temp, 'mobile-chat'))

    const titleOnly = await edit({ title: '只改标题' })
    assert.equal(titleOnly.status, 200)
    assert.deepEqual(titleOnly.body.paths, [path.join(temp, 'mobile-chat'), extra])
    assert.equal(workspaces[0].title, '只改标题')

    const primaryChange = await edit({ title: '不应写入', paths: [extra] })
    assert.equal(primaryChange.status, 409)
    assert.equal(primaryChange.body.error.code, 'workspace/default-primary-protected')
    assert.equal(workspaces[0].title, '只改标题')
    assert.deepEqual(workspaces[0].directories, [path.join(temp, 'mobile-chat'), extra])

    const empty = await edit({ title: '标题', paths: [] })
    assert.equal(empty.status, 400)
    assert.equal(empty.body.error.code, 'workspaces/paths-required')
    const missing = await edit({ title: '标题', paths: [path.join(temp, 'mobile-chat'), path.join(temp, 'missing')] })
    assert.equal(missing.status, 400)
    assert.equal(missing.body.error.code, 'workspaces/paths-invalid')
    const duplicate = await edit({ title: '标题', paths: [path.join(temp, 'mobile-chat'), path.join(temp, 'mobile-chat')] })
    assert.equal(duplicate.status, 400)
    assert.equal(duplicate.body.error.code, 'workspaces/paths-duplicate')
    const relative = await edit({ title: '标题', paths: ['relative\\folder'] })
    assert.equal(relative.status, 400)
    assert.equal(relative.body.error.code, 'workspaces/paths-invalid')
    const noTitle = await edit({ title: '  ', paths: [path.join(temp, 'mobile-chat')] })
    assert.equal(noTitle.status, 400)
    assert.equal(noTitle.body.error.code, 'workspaces/title-required')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('conversation options expose DSH presets, permissions and model catalog', async () => {
  const { gateway, temp } = await setup()
  try {
    assert.equal((await fetch(url(gateway, '/v1/options'))).status, 401)
    const headers = await pairHeaders(gateway, 'options-test')
    const body = await (await fetch(url(gateway, '/v1/options'), { headers })).json()
    assert.equal(body.ok, true)
    assert.equal(body.defaultWorkspaceId, 'ws-mobile')
    assert.equal(body.presets.available, true)
    assert.deepEqual(body.presets.items.map(item => item.id), ['chat', 'standard', 'broken'])
    assert.equal(body.presets.items[0].isDefault, true)
    assert.equal(body.presets.items[2].available, false)
    assert.equal(body.permissions.available, true)
    assert.deepEqual(body.permissions.options.map(option => option.value), ['workspace-write', 'danger-full-access'])
    assert.equal(body.permissions.defaultPreset, 'workspace-write')
    assert.equal(body.models.available, true)
    assert.equal(body.models.default.provider, 'deepseek')
    assert.deepEqual(body.models.groups[0].models.map(model => model.id), ['deepseek-chat', 'deepseek-reasoner'])
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('new sessions apply chosen agent preset, model and permission with validation and cleanup', async () => {
  const { gateway, temp, calls } = await setup()
  try {
    const headers = await pairHeaders(gateway, 'new-session-options-test')
    const create = async body => {
      const response = await fetch(url(gateway, '/v1/sessions'), {
        method: 'POST',
        headers,
        body: JSON.stringify(body),
      })
      return { status: response.status, body: await response.json() }
    }
    const model = { provider: 'deepseek', model: 'deepseek-chat', reasoningEffort: 'low' }
    const created = await create({
      workspaceId: 'ws-mobile',
      agentPreset: 'standard',
      permission: 'danger-full-access',
      model,
    })
    assert.equal(created.status, 200)
    assert.equal(created.body.session.preset, 'standard')
    assert.equal(created.body.session.permission, 'danger-full-access')
    assert.deepEqual(created.body.session.model, model)
    assert.deepEqual(calls.create, [{ workspaceId: 'ws-mobile', agentPreset: 'standard' }])
    assert.deepEqual(calls.permissionSet, [{ sessionId: 'session-created', preset: 'danger-full-access' }])
    assert.deepEqual(calls.selectModel, [{ sessionId: 'session-created', ...model }])

    const invalidPreset = await create({ workspaceId: 'ws-mobile', agentPreset: 'missing' })
    assert.equal(invalidPreset.status, 400)
    assert.equal(invalidPreset.body.error.code, 'sessions/preset-invalid')
    const brokenPreset = await create({ workspaceId: 'ws-mobile', agentPreset: 'broken' })
    assert.equal(brokenPreset.status, 400)
    assert.equal(brokenPreset.body.error.code, 'sessions/preset-invalid')
    const invalidPermission = await create({ workspaceId: 'ws-mobile', permission: 'root-everything' })
    assert.equal(invalidPermission.status, 400)
    assert.equal(invalidPermission.body.error.code, 'sessions/permission-invalid')
    const invalidModel = await create({
      workspaceId: 'ws-mobile', model: { provider: 'deepseek', model: 'missing' },
    })
    assert.equal(invalidModel.status, 400)
    assert.equal(invalidModel.body.error.code, 'sessions/model-invalid')
    const invalidEffort = await create({
      workspaceId: 'ws-mobile', model: { provider: 'deepseek', model: 'deepseek-chat', reasoningEffort: 'extreme' },
    })
    assert.equal(invalidEffort.status, 400)
    assert.equal(invalidEffort.body.error.code, 'sessions/model-invalid')
    assert.equal(calls.create.length, 1)
    assert.equal(calls.selectModel.length, 1)
    assert.equal(calls.permissionSet.length, 1)

    const originalSetPreset = gateway.ctx.permissionPresets.setPreset
    gateway.ctx.permissionPresets.setPreset = () => { throw new Error('permission apply failed') }
    const applyFailed = await create({ workspaceId: 'ws-mobile', permission: 'workspace-write' })
    gateway.ctx.permissionPresets.setPreset = originalSetPreset
    assert.equal(applyFailed.status, 400)
    assert.equal(applyFailed.body.error.code, 'sessions/options-failed')
    assert.ok(calls.sessionDeletes.includes('session-created'))
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('existing sessions update model and permission and expose current selections in listings', async () => {
  const { gateway, temp, calls } = await setup()
  try {
    const headers = await pairHeaders(gateway, 'session-options-test')
    const update = async (pathname, body) => {
      const response = await fetch(url(gateway, pathname), {
        method: 'POST',
        headers,
        body: JSON.stringify(body),
      })
      return { status: response.status, body: await response.json() }
    }
    const model = { provider: 'deepseek', model: 'deepseek-chat', reasoningEffort: 'high' }
    const modelUpdate = await update('/v1/sessions/session-existing/model', model)
    assert.equal(modelUpdate.status, 200)
    assert.deepEqual(modelUpdate.body.model, model)
    assert.deepEqual(calls.selectModel, [{ sessionId: 'session-existing', ...model }])

    const permissionUpdate = await update('/v1/sessions/session-existing/permission', { preset: 'workspace-write' })
    assert.equal(permissionUpdate.status, 200)
    assert.equal(permissionUpdate.body.permission, 'workspace-write')
    assert.deepEqual(calls.permissionSet, [{ sessionId: 'session-existing', preset: 'workspace-write' }])

    const listed = await (await fetch(url(gateway, '/v1/sessions'), { headers })).json()
    const existing = listed.sessions.find(session => session.id === 'session-existing')
    assert.deepEqual(existing.model, model)
    assert.equal(existing.permission, 'workspace-write')

    const invalidModel = await update('/v1/sessions/session-existing/model', {
      provider: 'deepseek', model: 'missing',
    })
    assert.equal(invalidModel.status, 400)
    assert.equal(invalidModel.body.error.code, 'sessions/model-invalid')
    const badSelectionShape = await update('/v1/sessions/session-existing/model', { provider: 'deepseek' })
    assert.equal(badSelectionShape.status, 400)
    assert.equal(badSelectionShape.body.error.code, 'sessions/model-invalid')
    const invalidPermission = await update('/v1/sessions/session-existing/permission', { preset: 'missing' })
    assert.equal(invalidPermission.status, 400)
    assert.equal(invalidPermission.body.error.code, 'sessions/permission-invalid')
    const unknownSession = await update('/v1/sessions/session-unknown/permission', { preset: 'workspace-write' })
    assert.equal(unknownSession.status, 404)
    assert.equal(unknownSession.body.error.code, 'sessions/not-found')
    assert.equal(calls.selectModel.length, 2)
    assert.equal(calls.permissionSet.length, 1)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

// ---------------------------------------------------------------------------
// Model settings page: normalized snapshot plus the encrypted mutation channel.
// ---------------------------------------------------------------------------

function modelNamespace(ns, base, user, revision) {
  return { ns, autoGenerate: true, schema: {}, value: { ...base, ...user }, base: { ...base }, user: { ...user }, applies: 'live', secrets: [], revision }
}

async function setupModels(options = {}) {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'dsh-harmony-models-'))
  const mobilePath = path.join(temp, 'mobile-chat')
  mkdirSync(mobilePath, { recursive: true })
  const stateDir = path.join(temp, 'state')
  const namespaces = [
    modelNamespace('llm-deepseek', {
      apiKeyEnv: 'DEEPSEEK_API_KEY',
      models: [{ id: 'deepseek-flash', name: 'DeepSeek V4.1 Flash', contextWindow: 1048576, maxTokens: 64000, inputModalities: ['text', 'image'] }],
    }, {}, 2),
    modelNamespace('llm-deepseek-account', {}, {}, 1),
    modelNamespace('llm-pi-ai', { providers: {} }, {
      providers: {
        'opencode-go': {
          apiKeyEnv: 'OPENCODE_GO_API_KEY',
          models: [{ id: 'm-one', name: 'M One', contextWindow: 100000, maxTokens: 8192, input: ['text', 'image'] }],
        },
      },
    }, 3),
    modelNamespace('auxiliary-model', { model: 'automatic' }, {}, 0),
  ]
  const writes = { mutate: [], update: [], credentialSet: [], credentialUnset: [] }
  const store = new Map([['DEEPSEEK_API_KEY', 'fake-test-key-not-real']])
  const settings = {
    writable: options.writable !== false,
    describe() {
      return namespaces.map(entry => ({
        ns: entry.ns,
        autoGenerate: true,
        schema: {},
        value: JSON.parse(JSON.stringify(entry.value)),
        base: JSON.parse(JSON.stringify(entry.base)),
        user: JSON.parse(JSON.stringify(entry.user)),
        applies: 'live',
        secrets: [],
        revision: entry.revision,
      }))
    },
    async update(ns, patch, expected) {
      writes.update.push({ ns, patch, expected })
      const entry = namespaces.find(item => item.ns === ns)
      if (!entry) throw new Error('unknown namespace')
      if (expected !== undefined && expected !== entry.revision) {
        const error = new Error('revision conflict'); error.code = 'SETTINGS_CONFLICT'; throw error
      }
      entry.user = { ...entry.user, ...patch }
      entry.value = { ...entry.base, ...entry.user }
      entry.revision += 1
    },
    async mutate(ns, ops, expected) {
      writes.mutate.push({ ns, ops: JSON.parse(JSON.stringify(ops)), expected })
      const entry = namespaces.find(item => item.ns === ns)
      if (!entry) throw new Error('unknown namespace')
      if (expected !== undefined && expected !== entry.revision) {
        const error = new Error('revision conflict'); error.code = 'SETTINGS_CONFLICT'; throw error
      }
      for (const op of ops) {
        let target = entry.user
        for (let i = 0; i < op.path.length - 1; i += 1) {
          const key = op.path[i]
          if (typeof target[key] !== 'object' || target[key] === null) target[key] = {}
          target = target[key]
        }
        const last = op.path[op.path.length - 1]
        if (op.op === 'set') target[last] = JSON.parse(JSON.stringify(op.value))
        else delete target[last]
      }
      entry.value = { ...entry.base, ...entry.user }
      entry.revision += 1
    },
  }
  const settingsController = {
    async describe() {
      return { writable: options.writable !== false, hasDocument: true, namespaces: settings.describe() }
    },
  }
  const credentialsController = {
    async describe(refs) {
      const out = {}
      for (const ref of refs) {
        const value = store.get(ref)
        out[ref] = value === undefined
          ? { configured: false, writable: true }
          : { configured: true, writable: true, source: 'file', masked: value.slice(0, 4) + '…' + value.slice(-2) }
      }
      return out
    },
    async set(ref, value) { writes.credentialSet.push({ ref, length: value.length }); store.set(ref, value) },
    async unset(ref) { writes.credentialUnset.push({ ref }); store.delete(ref) },
  }
  const configurableProviders = [
    { provider: 'deepseek-official', displayName: 'DeepSeek API', settingsNs: 'llm-deepseek', settingsPath: [] },
    { provider: 'deepseek-account', displayName: 'DeepSeek Account', settingsNs: 'llm-deepseek-account', settingsPath: [] },
    { provider: 'opencode-go', displayName: 'opencode-go', settingsNs: 'llm-pi-ai', settingsPath: ['providers', 'opencode-go'], declared: false },
    { provider: 'openrouter', displayName: 'openrouter', settingsNs: 'llm-pi-ai', settingsPath: ['providers', 'openrouter'], declared: false, defaultBaseURL: 'https://openrouter.ai/api/v1', nativeAuth: { env: ['OPENROUTER_API_KEY'], oauth: true } },
  ]
  const llm = {
    async listProviders() { return [] },
    async listConfigurableProviders() {
      const listed = JSON.parse(JSON.stringify(configurableProviders))
      const pi = namespaces.find(entry => entry.ns === 'llm-pi-ai')
      const configured = pi && pi.value.providers ? Object.keys(pi.value.providers) : []
      for (const provider of configured) {
        if (!listed.some(entry => entry.provider === provider)) {
          listed.push({ provider, displayName: provider, settingsNs: 'llm-pi-ai', settingsPath: ['providers', provider], declared: true })
        }
      }
      return listed
    },
    async discoverModels(namespace, request) {
      if (request.baseURL === 'https://invalid.example') throw new Error('endpoint rejected')
      return [{ id: 'discovered-a', name: 'Discovered A', contextWindow: 32000, maxTokens: 4096, inputModalities: ['text'] }]
    },
  }
  const catalogGroups = [
    { id: 'deepseek-official', name: 'DeepSeek API', models: [{ id: 'deepseek-flash', name: 'DeepSeek V4.1 Flash' }] },
    { id: 'deepseek-account', name: 'DeepSeek Account', models: [{ id: 'deepseek-flash', name: 'DeepSeek V4.1 Flash' }] },
  ]
  const modelController = {
    async catalog() {
      return {
        default: { provider: 'deepseek-official', model: 'deepseek-flash' },
        groups: catalogGroups,
        failures: [],
        auxiliarySlots: [{ id: 'session-title', label: 'Session titles', settingsNs: 'auxiliary-model-session-title', defaultModel: 'primary', defaultEffort: 'inherit' }],
      }
    },
  }
  const workspace = {
    id: 'ws-mobile', title: '移动对话', path: mobilePath, sessionIds: [],
    defaultEnvironmentId: 'env-mobile', directories: [mobilePath],
    async setTitle(title) { workspace.title = title },
  }
  const ctx = {
    sessionController: { async list() { return { items: [] } } },
    workspaceRegistry: {
      list: () => [workspace],
      get: () => workspace,
      async create() { return workspace },
      environments: { mainDirectory: () => mobilePath, require: () => ({ id: 'env-mobile', resources: [] }) },
      async pinSession() {}, async unpinSession() {}, async archiveSession() {}, async unarchiveSession() {},
    },
    settings,
    settingsController,
    credentialsController,
    llm,
    modelController,
  }
  const gateway = new HarmonyGateway(ctx, { host: '127.0.0.1', port: 0, stateDir, mobileWorkspacePath: mobilePath, pairingCode: PAIR_CODE })
  await gateway.start()
  return { gateway, temp, writes, store }
}

async function modelAuth(gateway, name = 'models-test') {
  const response = await fetch(url(gateway, '/v1/pair'), {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ code: PAIR_CODE, deviceName: name, platform: 'HarmonyOS' }),
  })
  const body = await response.json()
  return { authorization: 'Bearer ' + body.token, 'content-type': 'application/json' }
}

async function sealedApply(gateway, headers, payload, endpoint = 'apply') {
  const channelResponse = await fetch(url(gateway, '/v1/model-settings/channel'), { headers })
  const channel = await channelResponse.json()
  const envelope = sealModelPayload(channel.publicKeySpki, { v: 1, challenge: channel.challenge, ...payload })
  const response = await fetch(url(gateway, '/v1/model-settings/' + endpoint), {
    method: 'POST', headers, body: JSON.stringify({ envelope }),
  })
  return { response, body: await response.json(), channel }
}

test('model settings snapshot normalizes providers without exposing secrets', async () => {
  const { gateway, temp } = await setupModels()
  try {
    const headers = await modelAuth(gateway)
    const response = await fetch(url(gateway, '/v1/model-settings'), { headers })
    assert.equal(response.status, 200)
    const text = await response.text()
    assert.equal(text.includes('fake-test-key-not-real'), false)
    const body = JSON.parse(text)
    assert.equal(body.ok, true)
    assert.equal(body.writable, true)
    assert.equal(typeof body.channel.publicKeySpki, 'string')
    assert.equal(body.channel.publicKeySpki.length > 100, true)
    assert.deepEqual(body.providers.map(item => item.provider), ['deepseek-account', 'deepseek-official', 'opencode-go'])
    const official = body.providers.find(item => item.provider === 'deepseek-official')
    assert.equal(official.credential.configured, true)
    assert.equal(text.includes('"masked":"fake…'), true)
    const account = body.providers.find(item => item.provider === 'deepseek-account')
    assert.equal(account.adapter, 'account')
    assert.equal(account.editable, false)
    const opencode = body.providers.find(item => item.provider === 'opencode-go')
    assert.equal(opencode.models.length, 1)
    assert.equal(opencode.models[0].input.includes('image'), true)
    assert.equal(opencode.removable, true)
    assert.deepEqual(body.availableProviders.map(item => item.provider), ['openrouter'])
    assert.deepEqual(body.protocols.includes('openai-completions'), true)
    assert.deepEqual(body.reasoningLevels, ['off', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max'])
    assert.equal(body.auxiliary.available, true)
    assert.equal(body.auxiliary.value, 'automatic')
    assert.equal(body.revisions['llm-pi-ai'], 3)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('model settings writes require a single-use sealed envelope', async () => {
  const { gateway, temp, writes, store } = await setupModels()
  try {
    const headers = await modelAuth(gateway)
    const { response, body, channel } = await sealedApply(gateway, headers, {
      action: 'credential.set', provider: 'opencode-go', value: 'fake-test-key-two', expectedRevision: 3,
    })
    assert.equal(response.status, 200)
    assert.equal(body.ok, true)
    assert.equal(store.get('OPENCODE_GO_API_KEY'), 'fake-test-key-two')
    assert.equal(writes.credentialSet.length, 1)
    assert.equal(writes.credentialSet[0].length, 'fake-test-key-two'.length)
    const opencode = body.providers.find(item => item.provider === 'opencode-go')
    assert.equal(opencode.credential.configured, true)
    assert.equal(JSON.stringify(body).includes('fake-test-key-two'), false)

    const replay = sealModelPayload(channel.publicKeySpki, { v: 1, challenge: channel.challenge, action: 'credential.set', provider: 'opencode-go', value: 'x' })
    const replayResponse = await fetch(url(gateway, '/v1/model-settings/apply'), {
      method: 'POST', headers, body: JSON.stringify({ envelope: replay }),
    })
    assert.equal(replayResponse.status, 409)
    assert.equal((await replayResponse.json()).error.code, 'model-settings/challenge-stale')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('model settings reject tampered, foreign and malformed envelopes', async () => {
  const { gateway, temp } = await setupModels()
  try {
    const headers = await modelAuth(gateway)
    const channel = await (await fetch(url(gateway, '/v1/model-settings/channel'), { headers })).json()
    const good = sealModelPayload(channel.publicKeySpki, { v: 1, challenge: channel.challenge, action: 'auxiliary.save', model: 'automatic', expectedRevision: 0 })
    const bytes = Buffer.from(good.ciphertext, 'base64')
    bytes[bytes.length - 20] ^= 0xff
    const tampered = { ...good, ciphertext: bytes.toString('base64') }
    const tamperedResponse = await fetch(url(gateway, '/v1/model-settings/apply'), { method: 'POST', headers, body: JSON.stringify({ envelope: tampered }) })
    assert.equal(tamperedResponse.status, 400)

    const otherDevice = await modelAuth(gateway, 'another-device')
    const foreign = sealModelPayload(channel.publicKeySpki, { v: 1, challenge: channel.challenge, action: 'auxiliary.save', model: 'automatic', expectedRevision: 0 })
    const foreignResponse = await fetch(url(gateway, '/v1/model-settings/apply'), { method: 'POST', headers: otherDevice, body: JSON.stringify({ envelope: foreign }) })
    assert.equal(foreignResponse.status, 403)
    assert.equal((await foreignResponse.json()).error.code, 'model-settings/challenge-device')

    const malformedResponse = await fetch(url(gateway, '/v1/model-settings/apply'), {
      method: 'POST', headers, body: JSON.stringify({ envelope: { algorithm: 'none', wrappedKey: 'x', iv: 'y', ciphertext: 'z' } }),
    })
    assert.equal(malformedResponse.status, 400)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('model settings add, edit and remove a provider through writes', async () => {
  const { gateway, temp, writes } = await setupModels()
  try {
    const headers = await modelAuth(gateway)
    const added = await sealedApply(gateway, headers, {
      action: 'provider.save', provider: 'my-gateway', mode: 'add', custom: true, expectedRevision: 3,
      profile: {
        displayName: 'My Gateway', api: 'openai-completions', baseURL: 'https://gateway.example/v1',
        models: [{ id: 'gw-model', name: 'GW Model', contextWindow: 64000, maxTokens: 8192, input: ['text'] }],
        retryPolicy: { mode: 'normal', maxRetries: 2, retryableCodes: ['RATE_LIMIT'], backoff: { initialDelayMs: 250, maxDelayMs: 1000, jitterRatio: 0 } },
      },
    })
    assert.equal(added.response.status, 200)
    const created = added.body.providers.find(item => item.provider === 'my-gateway')
    assert.equal(created.isCustom, true)
    assert.equal(created.baseURL, 'https://gateway.example/v1')
    assert.equal(created.models[0].id, 'gw-model')
    assert.equal(created.retryPolicyExplicit, true)
    assert.equal(writes.mutate.length, 1)

    const rejected = await sealedApply(gateway, headers, {
      action: 'provider.save', provider: 'my-gateway', mode: 'add', custom: true, expectedRevision: 4,
      profile: { displayName: 'Dup', api: 'openai-completions', baseURL: 'https://dup.example/v1', models: [{ id: 'd', name: 'D' }] },
    })
    assert.equal(rejected.response.status, 409)
    assert.equal(rejected.body.error.code, 'model-settings/provider-exists')

    const badUrl = await sealedApply(gateway, headers, {
      action: 'provider.save', provider: 'opencode-go', mode: 'update', expectedRevision: 4,
      profile: { baseURL: 'file:///etc/passwd' },
    })
    assert.equal(badUrl.response.status, 400)
    assert.equal(badUrl.body.error.code, 'model-settings/bad-url')

    const badRetry = await sealedApply(gateway, headers, {
      action: 'provider.save', provider: 'opencode-go', mode: 'update', expectedRevision: 4,
      profile: { retryPolicy: { mode: 'normal', maxRetries: 1, retryableCodes: [], backoff: { initialDelayMs: 1, maxDelayMs: 2, jitterRatio: 0 } } },
    })
    assert.equal(badRetry.response.status, 400)
    assert.equal(badRetry.body.error.code, 'model-settings/bad-retry')

    const removed = await sealedApply(gateway, headers, { action: 'provider.remove', provider: 'my-gateway', expectedRevision: 4 })
    assert.equal(removed.response.status, 200)
    assert.equal(removed.body.providers.some(item => item.provider === 'my-gateway'), false)
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('model settings validate auxiliary choices and refuse read-only deployments', async () => {
  const { gateway, temp } = await setupModels()
  try {
    const headers = await modelAuth(gateway)
    const invalid = await sealedApply(gateway, headers, {
      action: 'auxiliary.save', model: { provider: 'missing', model: 'nope' }, expectedRevision: 0,
    })
    assert.equal(invalid.response.status, 400)
    assert.equal(invalid.body.error.code, 'model-settings/bad-auxiliary')

    const valid = await sealedApply(gateway, headers, {
      action: 'auxiliary.save', model: { provider: 'deepseek-official', model: 'deepseek-flash' }, expectedRevision: 0,
    })
    assert.equal(valid.response.status, 200)
    assert.deepEqual(valid.body.auxiliary.value, { provider: 'deepseek-official', model: 'deepseek-flash' })
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }

  const readOnly = await setupModels({ writable: false })
  try {
    const headers = await modelAuth(readOnly.gateway)
    const { response, body } = await sealedApply(readOnly.gateway, headers, {
      action: 'auxiliary.save', model: 'automatic', expectedRevision: 0,
    })
    assert.equal(response.status, 503)
    assert.equal(body.error.code, 'model-settings/read-only')
  } finally {
    await readOnly.gateway.stop()
    await rm(readOnly.temp, { recursive: true, force: true })
  }
})

test('gateway lists plugin bundles and toggles one with sanitized fields', async () => {
  const { gateway, temp, calls } = await setup()
  try {
    assert.equal((await fetch(url(gateway, '/v1/plugins'))).status, 401)
    const pairResponse = await fetch(url(gateway, '/v1/pair'), {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ code: PAIR_CODE, deviceName: 'MatePad 测试', platform: 'HarmonyOS' }),
    })
    const paired = await pairResponse.json()
    const auth = { authorization: `Bearer ${paired.token}`, 'content-type': 'application/json' }

    const listed = await (await fetch(url(gateway, '/v1/plugins'), { headers: auth })).json()
    assert.equal(listed.ok, true)
    assert.equal(listed.bundles.length, 3)
    assert.deepEqual(listed.bundles[0], {
      name: 'dsh-demo', experimental: false, title: '演示插件', description: '演示说明', version: '1.2.3',
      enabled: true, official: false, installed: true, removable: true, availability: 'profile',
      readOnlyReason: '', rowCount: 2,
    })
    assert.equal(listed.bundles[0].source, undefined)
    assert.equal(listed.bundles[1].enabled, false)
    assert.equal(listed.bundles[2].experimental, true)
    assert.equal(listed.bundles[2].official, true)
    assert.equal(listed.bundles.some(bundle => bundle.name === '@deepseek-ai/dsh-base'), false)
    assert.equal(listed.bundles.some(bundle => bundle.name === '@deepseek-ai/dsh-optional-off'), false)
    assert.equal(listed.builtin.length, 6)
    assert.equal(listed.builtin[0].titleZh, '子智能体')

    const toggledResponse = await fetch(url(gateway, '/v1/plugins/bundle'), {
      method: 'POST', headers: auth, body: JSON.stringify({ name: 'dsh-demo', enabled: false }),
    })
    assert.equal(toggledResponse.status, 200)
    const toggled = await toggledResponse.json()
    assert.equal(toggled.result.application, 'restart-required')
    assert.equal(toggled.result.restartReason, 'unmanaged-plugin')
    assert.equal(toggled.result.packageResult, undefined)
    assert.deepEqual(calls.pluginActions, [{ name: 'dsh-demo', enabled: false }])

    const invalid = await fetch(url(gateway, '/v1/plugins/bundle'), {
      method: 'POST', headers: auth, body: JSON.stringify({ name: 'dsh-demo' }),
    })
    assert.equal(invalid.status, 400)
    assert.equal((await invalid.json()).error.code, 'plugins/invalid')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('gateway exposes speech catalog and transcribes one recording', async () => {
  const { gateway, temp, calls } = await setup()
  try {
    assert.equal((await fetch(url(gateway, '/v1/speech/catalog'))).status, 401)
    const pairResponse = await fetch(url(gateway, '/v1/pair'), {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ code: PAIR_CODE, deviceName: 'MatePad 测试', platform: 'HarmonyOS' }),
    })
    const paired = await pairResponse.json()
    const auth = { authorization: `Bearer ${paired.token}`, 'content-type': 'application/json' }

    const catalog = await (await fetch(url(gateway, '/v1/speech/catalog'), { headers: auth })).json()
    assert.equal(catalog.ok, true)
    assert.equal(catalog.providers[0].id, 'sensevoice')
    assert.equal(catalog.providers[0].preparation.phase, 'ready')
    assert.equal(catalog.providers[0].preparation.downloadSources, undefined)
    assert.equal(catalog.maxAudioBytes, 4096)
    assert.equal(catalog.selection.language, 'zh')

    const transcribed = await (await fetch(url(gateway, '/v1/speech/transcribe'), {
      method: 'POST', headers: auth,
      body: JSON.stringify({ audioBase64: 'UklGRg==', providerId: 'sensevoice', language: 'zh' }),
    })).json()
    assert.equal(transcribed.ok, true)
    assert.equal(transcribed.transcript.text, '你好 world')
    assert.equal(transcribed.transcript.audioSeconds, 1.5)
    assert.deepEqual(calls.speechActions, [{ audioLength: 8, providerId: 'sensevoice', language: 'zh', aborted: false }])

    const invalid = await fetch(url(gateway, '/v1/speech/transcribe'), {
      method: 'POST', headers: auth, body: JSON.stringify({}),
    })
    assert.equal(invalid.status, 400)
    assert.equal((await invalid.json()).error.code, 'speech/invalid')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('gateway relays one approval request to mobile and accepts allow or reject', async () => {
  const { gateway, temp, listeners } = await setup()
  try {
    const handler = listeners.get('approval/request')
    assert.equal(typeof handler, 'function')
    const pairResponse = await fetch(url(gateway, '/v1/pair'), {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ code: PAIR_CODE, deviceName: 'MatePad 测试', platform: 'HarmonyOS' }),
    })
    const paired = await pairResponse.json()
    const auth = { authorization: `Bearer ${paired.token}`, 'content-type': 'application/json' }

    const outcomePromise = handler(
      { agent: { id: 'session-existing' }, toolName: 'pwsh', callId: 'call-1', reason: 'auto review denied' },
      () => Promise.resolve('unavailable'),
    )
    let listed = await (await fetch(url(gateway, '/v1/approvals'), { headers: auth })).json()
    assert.equal(listed.approvals.length, 1)
    assert.equal(listed.approvals[0].toolName, 'pwsh')
    assert.equal(listed.approvals[0].reason, 'auto review denied')
    assert.equal(listed.approvals[0].sessionId, 'session-existing')

    const invalid = await fetch(url(gateway, '/v1/approvals/' + listed.approvals[0].id), {
      method: 'POST', headers: auth, body: JSON.stringify({ outcome: 'maybe' }),
    })
    assert.equal(invalid.status, 400)

    const decided = await fetch(url(gateway, '/v1/approvals/' + listed.approvals[0].id), {
      method: 'POST', headers: auth, body: JSON.stringify({ outcome: 'allowed-once' }),
    })
    assert.equal(decided.status, 200)
    assert.equal(await outcomePromise, 'allowed-once')
    listed = await (await fetch(url(gateway, '/v1/approvals'), { headers: auth })).json()
    assert.equal(listed.approvals.length, 0)

    const rejectedPromise = handler(
      { agent: { id: 'session-existing' }, toolName: 'pwsh', reason: 'needs review' },
      () => Promise.resolve('unavailable'),
    )
    const second = await (await fetch(url(gateway, '/v1/approvals'), { headers: auth })).json()
    assert.equal(second.approvals.length, 1)
    const rejected = await fetch(url(gateway, '/v1/approvals/' + second.approvals[0].id), {
      method: 'POST', headers: auth, body: JSON.stringify({ outcome: 'rejected' }),
    })
    assert.equal(rejected.status, 200)
    assert.equal(await rejectedPromise, 'rejected')
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})

test('gateway clears a stale closed archive workspace domain cache on start', async () => {
  const { gateway, temp } = await setup({ closedArchiveDomainBeforeStart: true })
  try {
    const registry = gateway.ctx.workspaceRegistry
    assert.equal(Object.prototype.hasOwnProperty.call(registry, 'archivedWorkspacesDomainPromise'), false)
    const state = await registry.archivedWorkspacesReadOnly()
    assert.deepEqual(state.archivedWorkspaces, [])
  } finally {
    await gateway.stop()
    await rm(temp, { recursive: true, force: true })
  }
})
