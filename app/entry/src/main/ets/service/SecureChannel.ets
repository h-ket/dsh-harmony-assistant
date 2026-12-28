import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
import { SecureEnvelope } from '../model/Models'

export const MODEL_CHANNEL_ALGORITHM: string = 'RSA-OAEP-SHA256+AES-256-GCM'
const MODEL_CHANNEL_AAD: string = 'dsh-harmony-assistant:model-settings:v1'
const RSA_TRANSFORMATION: string = 'RSA2048|PKCS1_OAEP|SHA256|MGF1_SHA256'
const AES_TRANSFORMATION: string = 'AES256|GCM|NoPadding'

// Seals one JSON request payload for the gateway's pinned model-settings key.
// The random AES key exists only in memory and is wrapped with RSA-OAEP-SHA256.
export async function sealModelPayload(payloadJson: string, publicKeySpkiBase64: string): Promise<SecureEnvelope> {
  const encoder: util.TextEncoder = new util.TextEncoder('utf-8')
  const plaintext: Uint8Array = encoder.encodeInto(payloadJson)
  if (plaintext.length === 0) {
    throw new Error('empty secure payload')
  }
  const rawKey: cryptoFramework.DataBlob = await cryptoFramework.createRandom().generateRandom(32)
  const rawKeyBlob: cryptoFramework.DataBlob = { data: rawKey.data }
  const aesKey: cryptoFramework.SymKey =
    await cryptoFramework.createSymKeyGenerator('AES256').convertKey(rawKeyBlob)
  const ivBlob: cryptoFramework.DataBlob = await cryptoFramework.createRandom().generateRandom(12)
  const aadBlob: cryptoFramework.DataBlob = { data: encoder.encodeInto(MODEL_CHANNEL_AAD) }
  const gcmParams: cryptoFramework.GcmParamsSpec = {
    algName: 'GcmParamsSpec',
    iv: ivBlob,
    aad: aadBlob,
    authTag: { data: new Uint8Array(16) }
  }
  const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher(AES_TRANSFORMATION)
  await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, aesKey, gcmParams)
  const sealed: cryptoFramework.DataBlob = await cipher.doFinal({ data: plaintext })

  const helper: util.Base64Helper = new util.Base64Helper()
  const spki: Uint8Array = helper.decodeSync(publicKeySpkiBase64.replace(/\s+/g, ''), util.Type.BASIC)
  const generator: cryptoFramework.AsyKeyGenerator = cryptoFramework.createAsyKeyGenerator('RSA2048')
  const keyPair: cryptoFramework.KeyPair = await generator.convertKey({ data: spki }, null)
  const rsa: cryptoFramework.Cipher = cryptoFramework.createCipher(RSA_TRANSFORMATION)
  await rsa.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, keyPair.pubKey, null)
  const wrapped: cryptoFramework.DataBlob = await rsa.doFinal(rawKeyBlob)

  const envelope: SecureEnvelope = {
    algorithm: MODEL_CHANNEL_ALGORITHM,
    wrappedKey: helper.encodeToStringSync(wrapped.data, util.Type.BASIC),
    iv: helper.encodeToStringSync(ivBlob.data, util.Type.BASIC),
    ciphertext: helper.encodeToStringSync(sealed.data, util.Type.BASIC)
  }
  return envelope
}
