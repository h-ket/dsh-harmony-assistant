import { HarmonyGateway } from './gateway.js'

export const name = 'dsh-harmony-assistant-gateway'
export const inject = ['sessionController', 'workspaceRegistry']

function describe(error) {
  return error?.stack || error?.message || String(error)
}

export function apply(ctx, config = {}) {
  let gateway
  ctx.effect(() => {
    gateway = new HarmonyGateway(ctx, config)
    gateway.start().catch(error => {
      gateway.log('error', 'gateway failed to start', describe(error))
    })
    return async () => {
      try {
        await gateway?.stop()
      } catch (error) {
        gateway?.log?.('error', 'gateway failed to stop', describe(error))
      }
    }
  })
}
