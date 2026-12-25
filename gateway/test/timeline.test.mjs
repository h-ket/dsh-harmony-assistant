import test from 'node:test'
import assert from 'node:assert/strict'
import { Timeline, expandLiveBaseline, titleFromSummary, translateAssistantFrame } from '../src/timeline.js'

const userEvent = {
  type: 'user/message',
  seq: 8,
  time: 100,
  data: {
    id: 'm-user',
    role: 'user',
    source: { kind: 'user', rpcId: 'req-1' },
    content: [
      { type: 'text', text: '讲一下这道题' },
      { type: 'image', attachment: { attachmentId: 'att-1', mediaType: 'image/png', width: 10, height: 20 } },
    ],
  },
}

test('timeline keeps visible user content and hides runtime context', () => {
  const timeline = new Timeline()
  timeline.apply(userEvent)
  timeline.apply({
    type: 'user/message',
    seq: 9,
    time: 101,
    data: { id: 'runtime', source: { kind: 'runtime-context' }, content: [{ type: 'text', text: 'hidden' }] },
  })
  const snapshot = timeline.snapshot({ id: 'session-1' })
  assert.equal(snapshot.items.length, 1)
  assert.equal(snapshot.items[0].kind, 'user')
  assert.equal(snapshot.items[0].text, '讲一下这道题')
  assert.equal(snapshot.items[0].requestId, 'req-1')
  assert.equal(snapshot.items[0].images[0].attachmentId, 'att-1')
  assert.equal(snapshot.cursor, 9)
})

test('timeline folds assistant text, tools, title and turn state', () => {
  const timeline = new Timeline()
  timeline.apply({ type: 'turn/start', seq: 1, time: 10, data: {} })
  assert.equal(timeline.running, true)
  timeline.apply({
    type: 'assistant/message',
    seq: 2,
    time: 11,
    data: { message: { id: 'a1', role: 'assistant', content: [{ type: 'reasoning', text: 'think' }, { type: 'text', text: '最终答案' }] } },
  })
  timeline.apply({ type: 'tool/call', seq: 3, time: 12, data: { callId: 'call-1', name: 'read', arguments: '{"path":"a.txt"}' } })
  timeline.apply({
    type: 'tool/result',
    seq: 4,
    time: 13,
    data: { message: { role: 'tool', toolCallId: 'call-1', content: [{ type: 'text', text: 'file body' }] } },
  })
  timeline.apply({ type: 'session/title', seq: 5, time: 14, data: { title: '新标题' } })
  timeline.apply({ type: 'turn/end', seq: 6, time: 15, data: { reason: { kind: 'completed' } } })
  const snapshot = timeline.snapshot({ id: 's1' })
  assert.equal(snapshot.running, false)
  assert.equal(snapshot.session.title, '新标题')
  assert.deepEqual(snapshot.items.map(item => item.kind), ['assistant', 'tool'])
  assert.equal(snapshot.items[0].text, '最终答案')
  assert.equal(snapshot.items[1].status, 'done')
  assert.equal(snapshot.items[1].output, 'file body')
})

test('timeline tolerates unknown and malformed events', () => {
  const timeline = new Timeline()
  timeline.apply(null)
  timeline.apply({ type: 'plugin/future-event', seq: 1, data: { anything: true } })
  timeline.apply({ type: 'assistant/message', seq: 2, data: {} })
  timeline.apply({ type: 'tool/result', seq: 3, data: { message: { toolCallId: 'missing', content: 'not-array' } } })
  assert.equal(timeline.snapshot().items.length, 1)
})

test('live assistant frames are normalized without tool-call noise', () => {
  assert.deepEqual(translateAssistantFrame({ type: 'chunk', attemptId: 'a', chunk: { type: 'text-delta', index: 0, text: '你' } }), [
    { type: 'delta', attemptId: 'a', channel: 'text', text: '你', index: 0 },
  ])
  assert.deepEqual(translateAssistantFrame({ type: 'chunk', attemptId: 'a', chunk: { type: 'reasoning-delta', index: 0, text: '想' } }), [
    { type: 'delta', attemptId: 'a', channel: 'reasoning', text: '想', index: 0 },
  ])
  assert.deepEqual(translateAssistantFrame({ type: 'chunk', attemptId: 'a', chunk: { type: 'tool-call-delta', index: 0, argumentsDelta: '{' } }), [])
  assert.equal(translateAssistantFrame({ type: 'end', attemptId: 'a', outcome: { kind: 'committed' } })[0].type, 'live-clear')
})

test('live baseline accepts both packed and raw stream records', () => {
  const expanded = expandLiveBaseline([
    { type: 'reasoning-chunks', texts: ['先', '想'] },
    { type: 'text-chunks', texts: ['答', '案'] },
    { type: 'chunk', chunk: { type: 'text-delta', text: '！' } },
  ])
  assert.deepEqual(expanded, { text: '答案！', reasoning: '先想' })
})

test('title comes from the title projection', () => {
  assert.equal(titleFromSummary({ projections: { values: { title: '标题' } } }), '标题')
  assert.equal(titleFromSummary({}), '')
})
