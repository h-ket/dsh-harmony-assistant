import {
  constants as cryptoConstants,
  createDecipheriv,
  createCipheriv,
  createHash,
  createPrivateKey,
  createPublicKey,
  generateKeyPairSync,
  privateDecrypt,
  publicEncrypt,
  randomBytes,
} from 'node:crypto'
import { chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import path from 'node:path'

export const MODEL_CHANNEL_ALGORITHM = 'RSA-OAEP-SHA256+AES-256-GCM'
export const MODEL_CHANNEL_KEY_FILE = 'model-channel-key.pem'
const AAD = Buffer.from('dsh-harmony-assistant:model-settings:v1', 'utf8')
const BASE64 = /^[A-Za-z0-9+/]+={0,2}$/
const CHALLENGE_TTL_MS = 15 * 60 * 1000
const MAX_CHALLENGES = 512

export class ModelChannelError extends Error {
  constructor(status, code, message) {
    super(message)
    this.status = status
    this.code = code
  }
}

function decodeBase64(value, expectedLength, field) {
  if (typeof value !== 'string' || value.length === 0 || value.length % 4 !== 0 || !BASE64.test(value)) {
    throw new ModelChannelError(400, 'model-settings/envelope-invalid', `加密信封的 ${field} 无效`)
  }
  const bytes = Buffer.from(value, 'base64')
  if (expectedLength !== undefined && bytes.length !== expectedLength) {
    throw new ModelChannelError(400, 'model-settings/envelope-invalid', `加密信封的 ${field} 长度无效`)
  }
  return bytes
}

function loadOrCreatePrivateKey(file) {
  if (existsSync(file)) {
    const pem = readFileSync(file, 'utf8')
    try {
      const key = createPrivateKey(pem)
      if (key.asymmetricKeyType !== 'rsa' || key.asymmetricKeyDetails?.modulusLength !== 2048) {
        throw new Error('unexpected channel key')
      }
      return key
    } catch {
      // Never silently replace a key that paired clients may already have pinned.
      throw new Error('model channel private key is unreadable; restore or explicitly remove the local key file')
    }
  }
  mkdirSync(path.dirname(file), { recursive: true })
  const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 })
  const pem = privateKey.export({ type: 'pkcs8', format: 'pem' })
  writeFileSync(file, pem, { encoding: 'utf8', mode: 0o600, flag: 'wx' })
  try {
    chmodSync(file, 0o600)
  } catch {}
  return privateKey
}

/**
 * Local gateway-to-App encryption channel for model configuration mutations.
 * The private key stays on the Host; paired clients pin the public-key
 * fingerprint after their first read. Every mutation carries a fresh,
 * single-use challenge inside AES-256-GCM authenticated ciphertext.
 */
export class ModelChannel {
  constructor(stateDir, options = {}) {
    this.stateDir = stateDir
    this.now = options.now || (() => Date.now())
    this.challengeTtlMs = Number.isFinite(options.challengeTtlMs) && options.challengeTtlMs > 0
      ? options.challengeTtlMs
      : CHALLENGE_TTL_MS
    this.privateKey = loadOrCreatePrivateKey(path.join(stateDir, MODEL_CHANNEL_KEY_FILE))
    const spki = createPublicKey(this.privateKey).export({ type: 'spki', format: 'der' })
    this.publicKeySpki = spki.toString('base64')
    this.fingerprint = createHash('sha256').update(spki).digest('hex')
    this.challenges = new Map()
  }

  publicInfo() {
    return {
      algorithm: MODEL_CHANNEL_ALGORITHM,
      publicKeySpki: this.publicKeySpki,
      fingerprint: this.fingerprint,
    }
  }

  pruneChallenges() {
    const now = this.now()
    for (const [token, entry] of this.challenges) {
      if (entry.expiresAt <= now) this.challenges.delete(token)
    }
    while (this.challenges.size >= MAX_CHALLENGES) {
      const oldest = this.challenges.keys().next().value
      if (oldest === undefined) break
      this.challenges.delete(oldest)
    }
  }

  /** Issue one short-lived challenge bound to the authenticated device. */
  issueChallenge(deviceId) {
    this.pruneChallenges()
    const challenge = randomBytes(24).toString('base64url')
    this.challenges.set(challenge, { deviceId, expiresAt: this.now() + this.challengeTtlMs })
    return {
      ...this.publicInfo(),
      challenge,
      expiresAt: this.now() + this.challengeTtlMs,
    }
  }

  /**
   * Decrypt and authenticate one mutation envelope, consume its challenge,
   * and return the JSON payload. A failed envelope never exposes plaintext.
   */
  open(envelope, deviceId) {
    if (!envelope || typeof envelope !== 'object' || Array.isArray(envelope)) {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '需要加密信封')
    }
    if (envelope.algorithm !== MODEL_CHANNEL_ALGORITHM) {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '不支持的加密信封算法')
    }
    const wrappedKey = decodeBase64(envelope.wrappedKey, 256, 'wrappedKey')
    const iv = decodeBase64(envelope.iv, 12, 'iv')
    const ciphertext = decodeBase64(envelope.ciphertext, undefined, 'ciphertext')
    if (ciphertext.length < 17) {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '加密信封密文无效')
    }
    let dataKey
    try {
      dataKey = privateDecrypt({
        key: this.privateKey,
        padding: cryptoConstants.RSA_PKCS1_OAEP_PADDING,
        oaepHash: 'sha256',
      }, wrappedKey)
    } catch {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '无法解开加密信封')
    }
    if (dataKey.length !== 32) {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '加密信封的数据密钥无效')
    }
    let plaintext
    try {
      const decipher = createDecipheriv('aes-256-gcm', dataKey, iv)
      decipher.setAAD(AAD)
      decipher.setAuthTag(ciphertext.subarray(ciphertext.length - 16))
      plaintext = Buffer.concat([
        decipher.update(ciphertext.subarray(0, ciphertext.length - 16)),
        decipher.final(),
      ]).toString('utf8')
    } catch {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '加密信封校验失败')
    }
    dataKey.fill(0)
    let payload
    try {
      payload = JSON.parse(plaintext)
    } catch {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '加密信封内容无效')
    }
    if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '加密信封内容无效')
    }
    if (payload.v !== 1 || typeof payload.action !== 'string' || typeof payload.challenge !== 'string') {
      throw new ModelChannelError(400, 'model-settings/envelope-invalid', '加密信封内容无效')
    }
    const issued = this.challenges.get(payload.challenge)
    if (!issued) {
      throw new ModelChannelError(409, 'model-settings/challenge-stale', '安全请求已过期或已使用，请刷新后重试')
    }
    if (issued.deviceId !== deviceId) {
      // Do not consume another device's challenge on a device mismatch.
      throw new ModelChannelError(403, 'model-settings/challenge-device', '安全请求不属于当前设备')
    }
    if (issued.expiresAt <= this.now()) {
      this.challenges.delete(payload.challenge)
      throw new ModelChannelError(409, 'model-settings/challenge-stale', '安全请求已过期，请刷新后重试')
    }
    this.challenges.delete(payload.challenge)
    return payload
  }
}

/**
 * Node-side counterpart used by tests and diagnostics; the App uses
 * HarmonyOS CryptoArchitectureKit for the same wire format.
 */
export function sealModelPayload(publicKeySpki, payload) {
  const dataKey = randomBytes(32)
  const iv = randomBytes(12)
  const cipher = createCipheriv('aes-256-gcm', dataKey, iv)
  cipher.setAAD(AAD)
  const ciphertext = Buffer.concat([cipher.update(JSON.stringify(payload), 'utf8'), cipher.final(), cipher.getAuthTag()])
  const wrappedKey = publicEncrypt({
    key: createPublicKey({ key: Buffer.from(publicKeySpki, 'base64'), format: 'der', type: 'spki' }),
    padding: cryptoConstants.RSA_PKCS1_OAEP_PADDING,
    oaepHash: 'sha256',
  }, dataKey)
  dataKey.fill(0)
  return {
    algorithm: MODEL_CHANNEL_ALGORITHM,
    wrappedKey: wrappedKey.toString('base64'),
    iv: iv.toString('base64'),
    ciphertext: ciphertext.toString('base64'),
  }
}
