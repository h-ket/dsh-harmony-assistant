import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtemp, rm } from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { HarmonyGateway } from '../src/gateway.js'

const PAIR_CODE = '12345678'

async function setup() {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'dsh-harmony-gateway-'))
  const mobilePath = path.join(temp, 'mobile-chat')
  const stateDir = path.join(temp, 'state')
  const workspace = { id: 'ws-mobile', title: '移动对话', path: mobilePath, sessionIds: ['session-existing'] }
  const calls = { prompt: [], cancel: [], create: [] }
  const followRequests = []
  const controller = {
    async list() {
      return {
        items: [
          {
            sessionId: 'session-existing', updatedAt: 500, running: false, blank: false,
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
  const registry = {
    list: () => [workspace],
    async create(dir, title) {
      assert.equal(dir, mobilePath)
      workspace.title = title
      return workspace
    },
  }
  const ctx = { sessionController: controller, workspaceRegistry: registry }
  const gateway = new HarmonyGateway(ctx, { host: '127.0.0.1', port: 0, stateDir, mobileWorkspacePath: mobilePath, pairingCode: PAIR_CODE })
  await gateway.start()
  return { gateway, temp, calls, followRequests }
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
