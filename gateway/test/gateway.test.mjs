import test from 'node:test'
import assert from 'node:assert/strict'
import { existsSync } from 'node:fs'
import { mkdir, mkdtemp, rm } from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { HarmonyGateway } from '../src/gateway.js'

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
    sessionRenames: [], sessionDeletes: [],
  }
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
      return { sessionId: 'session-created', agentPreset: 'chat' }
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
  const ctx = { sessionController: controller, workspaceRegistry: registry }
  if (fakeSettings) ctx.settings = fakeSettings.service
  const gateway = new HarmonyGateway(ctx, { host: '127.0.0.1', port: 0, stateDir, mobileWorkspacePath: mobilePath, pairingCode: PAIR_CODE })
  await gateway.start()
  return { gateway, temp, calls, followRequests, settings: fakeSettings, workspaces, sessionItems }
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
test('gateway rejects prompts on archived sessions and fails closed on archive metadata errors', async () => {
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
    assert.equal(response.status, 503)
    assert.equal((await response.json()).error.code, 'workspaces/archive-state-unavailable')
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
