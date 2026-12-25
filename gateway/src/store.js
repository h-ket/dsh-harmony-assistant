import { createHash, randomBytes, randomInt, randomUUID, timingSafeEqual } from 'node:crypto'
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises'
import path from 'node:path'

function sha256(value) {
  return createHash('sha256').update(value, 'utf8').digest('hex')
}

function newPairingCode() {
  return String(randomInt(0, 100_000_000)).padStart(8, '0')
}

/**
 * Gateway-owned state: pairing code and device token hashes. Raw device tokens
 * are returned once to the App and never written to disk.
 */
export class StateStore {
  constructor(stateDir, options = {}) {
    this.stateDir = stateDir
    this.stateFile = path.join(stateDir, 'state.json')
    this.fixedPairingCode = typeof options.pairingCode === 'string' && options.pairingCode.length >= 4
      ? options.pairingCode
      : null
    this.data = { pairingCode: newPairingCode(), codeCreatedAt: Date.now(), devices: [] }
  }

  async load() {
    await mkdir(this.stateDir, { recursive: true })
    try {
      const parsed = JSON.parse(await readFile(this.stateFile, 'utf8'))
      if (parsed && typeof parsed === 'object') {
        if (typeof parsed.pairingCode === 'string' && parsed.pairingCode.length > 0) {
          this.data.pairingCode = parsed.pairingCode
        }
        if (Number.isFinite(parsed.codeCreatedAt)) this.data.codeCreatedAt = parsed.codeCreatedAt
        if (Array.isArray(parsed.devices)) {
          this.data.devices = parsed.devices.filter(device =>
            device && typeof device.id === 'string' && typeof device.tokenHash === 'string')
        }
      }
    } catch (error) {
      if (error?.code !== 'ENOENT') throw error
    }
    if (this.fixedPairingCode) {
      this.data.pairingCode = this.fixedPairingCode
      this.data.codeCreatedAt = Date.now()
    }
    await this.save()
  }

  async save() {
    const temp = `${this.stateFile}.tmp`
    await writeFile(temp, JSON.stringify(this.data, null, 2), { encoding: 'utf8', mode: 0o600 })
    await rename(temp, this.stateFile)
  }

  get pairingCode() {
    return this.data.pairingCode
  }

  get codeCreatedAt() {
    return this.data.codeCreatedAt
  }

  async rotatePairingCode() {
    if (this.fixedPairingCode) return this.data.pairingCode
    this.data.pairingCode = newPairingCode()
    this.data.codeCreatedAt = Date.now()
    await this.save()
    return this.data.pairingCode
  }

  async addDevice({ name, platform = '', platformVersion = '' }) {
    const token = randomBytes(32).toString('base64url')
    const now = Date.now()
    const device = {
      id: randomUUID(),
      name: name || 'HarmonyOS 设备',
      platform,
      platformVersion,
      tokenHash: sha256(token),
      createdAt: now,
      lastSeenAt: now,
    }
    this.data.devices.push(device)
    await this.save()
    return { device: this.publicDevice(device), token }
  }

  authenticate(token) {
    if (typeof token !== 'string' || token.length < 20) return null
    const candidate = Buffer.from(sha256(token), 'hex')
    for (const device of this.data.devices) {
      const known = Buffer.from(device.tokenHash, 'hex')
      if (known.length === candidate.length && timingSafeEqual(candidate, known)) {
        device.lastSeenAt = Date.now()
        return device
      }
    }
    return null
  }

  async revokeDevice(id) {
    const before = this.data.devices.length
    this.data.devices = this.data.devices.filter(device => device.id !== id)
    if (this.data.devices.length === before) return false
    await this.save()
    return true
  }

  publicDevice(device) {
    return {
      id: device.id,
      name: device.name,
      platform: device.platform || '',
      platformVersion: device.platformVersion || '',
      createdAt: device.createdAt,
      lastSeenAt: device.lastSeenAt,
    }
  }

  listDevices() {
    return this.data.devices.map(device => this.publicDevice(device))
  }
}
