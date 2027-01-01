import { createInterface } from 'node:readline'
import { execFile, spawn, type ChildProcess } from 'node:child_process'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import type { OrcaWorkerApi } from 'orca/worker'

const shell = join(process.env.SystemRoot ?? 'C:\\Windows', 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe')
const options = ['-NoLogo', '-NoProfile', '-NonInteractive', '-STA', '-File']
const button = fileURLToPath(new URL('../scripts/button.ps1', import.meta.url))
const script = fileURLToPath(new URL('../scripts/clear.ps1', import.meta.url))
const messages = {
  submitted: '上下文已清除',
  unsupported: '仅支持 Windows',
  inactive: '窗口未激活',
  missing: '未找到聊天框',
  ambiguous: '多个窗格',
  unsupportedChat: '不支持此聊天',
  attachment: '未清空附件',
  busy: '会话忙碌',
  unknown: '状态不明',
  changed: '焦点已切换',
  input: '请检查输入框',
  picker: '候选项不明',
  uncertain: '请确认结果',
  timeout: '操作超时',
  failed: '脚本执行失败',
} as const
type Result = keyof typeof messages

export function runScript(signal: AbortSignal, anchor?: string): Promise<Result> {
  if (process.platform !== 'win32') return Promise.resolve('unsupported')
  return new Promise(resolve => {
    const args = [...options, script, '-Execute']
    if (anchor) args.push('-Anchor', anchor)
    execFile(shell, args, {
      windowsHide: true, timeout: 9000, maxBuffer: 1024, signal,
    }, (err, stdout) => {
      if (err) return resolve(err.killed || signal.aborted ? 'timeout' : 'failed')
      const code = stdout.trim()
      resolve(Object.hasOwn(messages, code) ? code as Result : 'failed')
    })
  })
}

export function register(orca: OrcaWorkerApi, run = runScript, feedback: (text: string) => void = () => {}) {
  // A status contribution keeps the worker alive on Orca 1.4.329. No action
  // or label is rendered in the global status bar.
  void orca.host.call('statusBar.update', { id: 'clear', visible: false })
    .catch(() => orca.log('无法隐藏状态栏占位项'))
  let busy = false
  async function execute(signal: AbortSignal, anchor?: string) {
    if (busy || signal.aborted) return
    busy = true
    try {
      const code = await run(signal, anchor).catch(() => 'failed' as const)
      feedback(messages[code])
      return messages[code]
    } finally {
      busy = false
    }
  }
  orca.commands.register('clearContext', (_, { signal }) => execute(signal))
  return execute
}

let overlay: ChildProcess | undefined
let lifetime: AbortController | undefined

export default function activate(orca: OrcaWorkerApi) {
  const controller = lifetime = new AbortController()
  const execute = register(orca, runScript, text => {
    const input = overlay?.stdin
    if (input?.writable) input.write(Buffer.from(text).toString('base64') + '\n')
  })
  if (process.platform !== 'win32') return
  const child = overlay = spawn(shell, [...options, button, '-WorkerId', String(process.pid)], {
    windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'],
  })
  child.on('error', () => orca.log('无法启动输入框按钮'))
  child.stdin.on('error', () => orca.log('输入框按钮已断开'))
  child.on('exit', code => {
    if (!controller.signal.aborted && code !== 0) orca.log('输入框按钮意外退出')
  })
  createInterface({ input: child.stdout }).on('line', anchor => {
    if (/^\d+(?:,-?\d+){2,20}$/.test(anchor)) void execute(controller.signal, anchor)
  })
}

export function deactivate() {
  lifetime?.abort()
  overlay?.stdin?.end()
  overlay?.kill()
  overlay = undefined
}
