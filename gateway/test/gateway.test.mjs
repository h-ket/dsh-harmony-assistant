import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtemp, rm } from 'node:fs/promises'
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
  const workspace = { id: 'ws-mobile', title: '移动对话', path: mobilePath, sessionIds: ['session-existing'] }
  const calls = { prompt: [], cancel: [], create: [], sessionActions: [] }
  const followRequests = []
  const controller = {
    async list() {
      return {
        items: [
          {
            sessionId: 'session-existing', updatedAt: 500,
            running: Array.isArray(options.runningSessionIds) && options.runningSessionIds.includes('session-existing'),
            blank: false,
            agentAvailable: true, cwd: mobilePath, projections: { kind: 'sequenced', asOfSeq: 3, values: { title: '旧会话' } },
          },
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
  const registry = {
    list: () => [workspace],
    async create(dir, title) {
      assert.equal(dir, mobilePath)
      workspace.title = title
      return workspace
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
  }
  const fakeSettings = options.noSettings ? null : createFakeSettings(options)
  const ctx = { sessionController: controller, workspaceRegistry: registry }
  if (fakeSettings) ctx.settings = fakeSettings.service
  const gateway = new HarmonyGateway(ctx, { host: '127.0.0.1', port: 0, stateDir, mobileWorkspacePath: mobilePath, pairingCode: PAIR_CODE })
  await gateway.start()
  return { gateway, temp, calls, followRequests, settings: fakeSettings }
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
    const parent = { id: 'ws-parent', title: 'Parent', path: 'C:\\work', sessionIds: [] }
    const child = { id: 'ws-child', title: 'Child', path: 'C:\\work\\child', sessionIds: ['session-existing'] }
    const other = { id: 'ws-other', title: 'Other', path: 'C:\\other', sessionIds: [] }
    gateway.ctx.workspaceRegistry.list = () => [parent, other, child]

    const response = await fetch(url(gateway, '/v1/bootstrap'), { headers })
    assert.equal(response.status, 200)
    const bootstrap = await response.json()
    assert.deepEqual(bootstrap.workspaces.map(workspace => workspace.id), ['ws-parent', 'ws-other', 'ws-child'])
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === 'ws-parent').parentId, undefined)
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === 'ws-child').parentId, 'ws-parent')
    assert.equal(bootstrap.workspaces.find(workspace => workspace.id === 'ws-other').parentId, undefined)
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
