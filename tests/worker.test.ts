import { assert, mountWorker, test } from 'orca/testing'
import * as worker from '../src/main.ts'

test('keeps the global status bar hidden without launching a real UI', async () => {
  const host = await mountWorker({ default: orca => { worker.register(orca) } })
  assert.deepEqual(host.host.calls[0], {
    method: 'statusBar.update', params: { id: 'clear', visible: false }
  })
  assert.deepEqual(host.refusals, [])
  await host.deactivate()
})

test('rapid clicks share one execution and the lock is released after an error', async () => {
  let runs = 0
  const host = await mountWorker({
    default: orca => { worker.register(orca, async () => {
      if (++runs === 1) throw new Error('script error')
      return 'submitted'
    }) }
  })
  const responses = await Promise.all([host.command('clearContext'), host.command('clearContext')])
  assert.equal(runs, 1)
  assert.deepEqual(responses, ['脚本执行失败', undefined])
  const result = await host.command('clearContext')
  assert.equal(runs, 2)
  assert.equal(result, '上下文已清除')
  await host.deactivate()
})

for (const code of ['input', 'busy', 'attachment', 'changed', 'ambiguous', 'timeout', 'uncertain'] as const) {
  test(code + ' shows a warning without retry', async () => {
    let runs = 0
    const host = await mountWorker({
      default: orca => { worker.register(orca, async () => { runs++; return code }) }
    })
    const result = await host.command('clearContext')
    assert.equal(runs, 1)
    assert.ok(result && result !== '上下文已清除')
    await host.deactivate()
  })
}
