import { ModelChannel, ModelChannelError } from './secure-channel.js'

const PI_AI_NS = 'llm-pi-ai'
const DEEPSEEK_NS = 'llm-deepseek'
const AUXILIARY_NS = 'auxiliary-model'
const ACCOUNT_PROVIDER = 'deepseek-account'
const OFFICIAL_PROVIDER = 'deepseek-official'
const DEEPSEEK_DEFAULT_BASE_URL = 'https://api.deepseek.com/anthropic'
const PROVIDER_ID = /^[A-Za-z][A-Za-z0-9._-]{0,63}$/
const CREDENTIAL_REF = /^[A-Za-z_][A-Za-z0-9_]*$/
const PRINTABLE_KEY = /^[\x21-\x7E]+$/
// Schema is the single source; these lists only apply when a DSH build does not
// expose the serialized schema, so the page can still render without guessing
// per-request values.
const FALLBACK_PROTOCOLS = ['openai-completions', 'openai-responses', 'anthropic-messages', 'google-generative-ai']
const FALLBACK_REASONING_LEVELS = ['off', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max']
const FALLBACK_RETRY_CODES = [
  'EMPTY_RESPONSE', 'INVALID_TOOL_ARGUMENTS', 'MALFORMED_RESPONSE', 'QUOTA', 'RATE_LIMIT',
  'SERVER', 'STREAM_CLOSED', 'TIMEOUT', 'TRANSPORT',
]
const FALLBACK_RETRY_DEFAULTS = {
  maxRetries: 5,
  backoff: { initialDelayMs: 500, maxDelayMs: 10000, jitterRatio: 0.1 },
}

export class ModelSettingsError extends Error {
  constructor(status, code, message) {
    super(message)
    this.status = status
    this.code = code
  }
}

function isObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
}

function hasOwn(value, key) {
  return isObject(value) && Object.prototype.hasOwnProperty.call(value, key)
}

function cloneJson(value) {
  return value === undefined ? undefined : JSON.parse(JSON.stringify(value))
}

function getPath(value, path) {
  let current = value
  for (const key of path) {
    if (current === null || current === undefined || typeof current !== 'object') return undefined
    if (!Object.prototype.hasOwnProperty.call(current, key)) return undefined
    current = current[key]
  }
  return current
}

function hasPath(value, path) {
  let current = value
  for (const key of path) {
    if (current === null || current === undefined || typeof current !== 'object') return false
    if (!Object.prototype.hasOwnProperty.call(current, key)) return false
    current = current[key]
  }
  return true
}

export function deriveKeyRef(provider) {
  return `${String(provider).toUpperCase().replace(/[^A-Z0-9]+/g, '_')}_API_KEY`
}

function hydrateSchema(serialized) {
  if (!isObject(serialized)) return null
  if (typeof serialized.type === 'string') return serialized
  if (serialized.uid === undefined || !isObject(serialized.refs)) return null
  const refs = serialized.refs
  const memo = new Map()
  const hydrate = value => {
    if (typeof value === 'number') return hydrateRef(value)
    if (Array.isArray(value)) return value.map(hydrate)
    if (!isObject(value)) return value
    if (typeof value.type !== 'string') return value
    const out = { ...value }
    if (isObject(value.dict)) {
      out.dict = Object.fromEntries(Object.entries(value.dict).map(([key, child]) => [key, hydrate(child)]))
    }
    if (hasOwn(value, 'inner')) out.inner = hydrate(value.inner)
    if (hasOwn(value, 'sKey')) out.sKey = hydrate(value.sKey)
    if (Array.isArray(value.list)) out.list = value.list.map(hydrate)
    return out
  }
  const hydrateRef = id => {
    if (memo.has(id)) return memo.get(id)
    const raw = refs[String(id)]
    if (raw === undefined) return undefined
    const placeholder = {}
    memo.set(id, placeholder)
    const hydrated = hydrate(raw)
    if (isObject(hydrated)) Object.assign(placeholder, hydrated)
    return placeholder
  }
  return hydrateRef(serialized.uid)
}

function schemaNode(root, path) {
  let node = root
  for (const part of path) {
    if (!node) return undefined
    while ((node.type === 'dict' || node.type === 'array') && node.inner) node = node.inner
    if (node.type === 'union') {
      const branch = (node.list || []).find(item => item?.type === 'object' && item.dict && hasOwn(item.dict, part))
      if (!branch) return undefined
      node = branch.dict[part]
      continue
    }
    if (node.type !== 'object' || !node.dict || !hasOwn(node.dict, part)) return undefined
    node = node.dict[part]
  }
  return node
}

function enumValues(node) {
  if (!node) return []
  if (node.type === 'const') return [node.value]
  if (node.type !== 'union' || !Array.isArray(node.list)) return []
  return node.list.filter(item => item?.type === 'const').map(item => item.value)
}

function schemaInfo(views) {
  const pi = hydrateSchema(views.get(PI_AI_NS)?.schema)
  const deep = hydrateSchema(views.get(DEEPSEEK_NS)?.schema)
  const protocols = enumValues(schemaNode(pi, ['providers', 'api']))
  const reasoningNode = schemaNode(pi, ['providers', 'models', 'reasoningEfforts'])
  const dictBranch = reasoningNode?.type === 'union'
    ? (reasoningNode.list || []).find(item => item?.type === 'dict')
    : undefined
  const reasoningLevels = enumValues(dictBranch?.sKey)
  const retryNode = schemaNode(pi, ['providers', 'retryPolicy']) || schemaNode(deep, ['retryPolicy'])
  const retryBranches = retryNode?.type === 'union' ? retryNode.list || [] : []
  const normalBranch = retryBranches.find(branch =>
    branch?.type === 'object' && branch.dict?.mode?.list?.some(item => item?.value === 'normal'))
  const codeNode = normalBranch ? schemaNode(normalBranch, ['retryableCodes']) : undefined
  const retryCodes = enumValues(codeNode).filter(value => typeof value === 'string')
  const numberDefault = (node, fallback) => {
    const value = node?.meta?.default
    return typeof value === 'number' && Number.isFinite(value) ? value : fallback
  }
  const normalBackoff = normalBranch ? schemaNode(normalBranch, ['backoff']) : undefined
  const retryDefaults = {
    maxRetries: numberDefault(normalBranch ? schemaNode(normalBranch, ['maxRetries']) : undefined,
      FALLBACK_RETRY_DEFAULTS.maxRetries),
    backoff: {
      initialDelayMs: numberDefault(normalBackoff ? schemaNode(normalBackoff, ['initialDelayMs']) : undefined,
        FALLBACK_RETRY_DEFAULTS.backoff.initialDelayMs),
      maxDelayMs: numberDefault(normalBackoff ? schemaNode(normalBackoff, ['maxDelayMs']) : undefined,
        FALLBACK_RETRY_DEFAULTS.backoff.maxDelayMs),
      jitterRatio: numberDefault(normalBackoff ? schemaNode(normalBackoff, ['jitterRatio']) : undefined,
        FALLBACK_RETRY_DEFAULTS.backoff.jitterRatio),
    },
  }
  return {
    protocols: protocols.length > 0 ? protocols : FALLBACK_PROTOCOLS,
    reasoningLevels: reasoningLevels.length > 0 ? reasoningLevels : FALLBACK_REASONING_LEVELS,
    retryableCodes: retryCodes.length > 0 ? retryCodes : FALLBACK_RETRY_CODES,
    retryDefaults,
  }
}

function findNamespace(view, ns) {
  if (!ns || !Array.isArray(view?.namespaces)) return undefined
  const exact = view.namespaces.find(item => item && item.ns === ns)
  if (exact) return exact
  const matches = view.namespaces.filter(item => item && typeof item.ns === 'string' && item.ns.endsWith(':' + ns))
  return matches.length === 1 ? matches[0] : undefined
}

function normalizeCredential(info) {
  if (!isObject(info)) return null
  const out = {
    configured: info.configured === true,
    writable: info.writable === true,
  }
  if (typeof info.source === 'string' && info.source.length > 0) out.source = info.source
  if (typeof info.masked === 'string' && info.masked.length > 0) out.masked = info.masked
  return out
}

function normalizeModal(value) {
  const seen = new Set()
  const out = []
  if (Array.isArray(value)) {
    for (const item of value) {
      if ((item === 'text' || item === 'image') && !seen.has(item)) {
        seen.add(item)
        out.push(item)
      }
    }
  }
  return ['text', 'image'].filter(item => seen.has(item))
}

function normalizeModelForView(model, input) {
  const modalitySource = Array.isArray(input.input) ? input.input : input.inputModalities
  const out = {
    id: typeof input.id === 'string' ? input.id : '',
    name: typeof input.name === 'string' ? input.name : '',
    input: normalizeModal(modalitySource),
  }
  if (typeof input.contextWindow === 'number') out.contextWindow = input.contextWindow
  if (typeof input.maxTokens === 'number') out.maxTokens = input.maxTokens
  if (hasOwn(input, 'reasoningEfforts')) out.reasoningEfforts = cloneJson(input.reasoningEfforts)
  else out.reasoningEfforts = null
  out.hasReasoningEfforts = hasOwn(input, 'reasoningEfforts')
  if (typeof model?.badge === 'object' && model.badge !== null) {
    const badge = model.badge
    const text = typeof badge.text === 'string'
      ? badge.text
      : (isObject(badge.text) ? (badge.text.en || Object.values(badge.text)[0]) : '')
    if (typeof text === 'string' && text.length > 0) {
      out.badge = { text, tone: typeof badge.tone === 'string' ? badge.tone : 'neutral' }
    }
  }
  return out
}

function labelText(label) {
  if (typeof label === 'string') return label
  if (isObject(label)) {
    if (typeof label.en === 'string') return label.en
    const first = Object.values(label).find(value => typeof value === 'string')
    if (typeof first === 'string') return first
  }
  return ''
}

function sameJson(left, right) {
  return JSON.stringify(left) === JSON.stringify(right)
}

/**
 * Normalized, security-filtered view and mutation service for the Models
 * settings page. Secrets only travel inside the pinned encrypted channel and
 * are written to DSH's credential service; no read path returns them.
 */
export class ModelSettingsService {
  constructor(gateway) {
    this.gateway = gateway
    this.channel = new ModelChannel(gateway.config.stateDir)
  }

  error(error) {
    if (error instanceof ModelChannelError || error instanceof ModelSettingsError) return error
    return new ModelSettingsError(500, 'model-settings/internal', '模型设置处理失败')
  }

  async readView() {
    const controller = this.gateway.service('settingsController')
    if (controller && typeof controller.describe === 'function') {
      const described = await controller.describe()
      if (!isObject(described) || !Array.isArray(described.namespaces)) {
        throw new ModelSettingsError(503, 'model-settings/unavailable', '当前 DSH 不提供模型设置')
      }
      return {
        writable: described.writable === true,
        namespaces: described.namespaces,
      }
    }
    const settings = this.gateway.settingsService()
    if (!settings) {
      throw new ModelSettingsError(503, 'model-settings/unavailable', '当前 DSH 不提供共享设置')
    }
    return {
      writable: settings.writable !== false,
      namespaces: settings.describe({ redactSecrets: true }).map(descriptor => ({
        ns: descriptor.ns,
        schema: descriptor.schema ?? null,
        value: descriptor.value,
        base: descriptor.base,
        user: descriptor.user,
        revision: descriptor.revision,
      })),
    }
  }

  async directory() {
    const llm = this.gateway.service('llm')
    if (!llm || typeof llm.listConfigurableProviders !== 'function') {
      throw new ModelSettingsError(503, 'model-settings/unavailable', '当前 DSH 不支持模型提供商配置')
    }
    const entries = await llm.listConfigurableProviders()
    if (!Array.isArray(entries)) {
      throw new ModelSettingsError(503, 'model-settings/unavailable', '无法读取 DSH 模型提供商目录')
    }
    return entries
  }

  async rawCatalog() {
    const modelController = this.gateway.service('modelController')
    if (!modelController || typeof modelController.catalog !== 'function') return null
    try {
      return await modelController.catalog()
    } catch {
      return null
    }
  }

  async describeCredentials(refs) {
    const unique = [...new Set(refs.filter(ref => typeof ref === 'string' && CREDENTIAL_REF.test(ref)))]
    if (unique.length === 0) return { credentials: {}, error: '' }
    const controller = this.gateway.service('credentialsController')
    if (!controller || typeof controller.describe !== 'function') {
      return { credentials: {}, error: '当前 DSH 不提供凭据状态' }
    }
    const credentials = {}
    try {
      for (let index = 0; index < unique.length; index += 64) {
        const result = await controller.describe(unique.slice(index, index + 64))
        if (isObject(result)) {
          for (const [ref, info] of Object.entries(result)) {
            const normalized = normalizeCredential(info)
            if (normalized) credentials[ref] = normalized
          }
        }
      }
      return { credentials, error: '' }
    } catch {
      return { credentials: {}, error: '读取凭据状态失败' }
    }
  }

  rowAdapter(entry) {
    if (entry.provider === ACCOUNT_PROVIDER) return 'account'
    if (entry.settingsNs === DEEPSEEK_NS) return 'deepseek'
    if (entry.settingsNs === PI_AI_NS && Array.isArray(entry.settingsPath) && entry.settingsPath[0] === 'providers') return 'pi-ai'
    return 'generic'
  }

  normalizedModels(view, entry, namespace, profileValue, catalog) {
    const explicit = Array.isArray(profileValue?.models)
    if (explicit) {
      const models = profileValue.models.filter(isObject).map(item => normalizeModelForView(null, item))
      return {
        models,
        modelsExplicit: hasPath(namespace?.user, [...(entry.settingsPath || []), 'models']),
        modelsSource: hasPath(namespace?.user, [...(entry.settingsPath || []), 'models']) ? 'user' : 'config',
      }
    }
    const group = catalog && Array.isArray(catalog.groups)
      ? catalog.groups.find(item => item && item.id === entry.provider)
      : undefined
    const models = group && Array.isArray(group.models)
      ? group.models.filter(isObject).map(item => normalizeModelForView(item, {
        id: item.id,
        name: item.name,
        input: [],
        contextWindow: item.contextWindow,
        maxTokens: item.maxTokens,
      }))
      : []
    return { models, modelsExplicit: false, modelsSource: 'catalog' }
  }

  async snapshot() {
    const view = await this.readView()
    const entries = await this.directory()
    const catalog = await this.rawCatalog()
    const namespaces = new Map(view.namespaces.map(item => [item.ns, item]))
    const resolveNamespace = ns => findNamespace(view, ns)
    const accountGroup = catalog && Array.isArray(catalog.groups)
      ? catalog.groups.find(group => group && group.id === ACCOUNT_PROVIDER)
      : undefined
    const accountAvailable = Boolean(accountGroup && Array.isArray(accountGroup.models) && accountGroup.models.length > 0)
    const prepared = []
    for (const entry of entries) {
      if (!isObject(entry) || typeof entry.provider !== 'string' || entry.provider.length === 0) continue
      const namespace = resolveNamespace(entry.settingsNs)
      const settingsPath = Array.isArray(entry.settingsPath) ? entry.settingsPath.map(String) : []
      const profileValue = namespace ? getPath(namespace.value, settingsPath) : undefined
      const configured = Boolean(namespace) && (settingsPath.length === 0 || profileValue !== undefined)
      if (entry.provider === ACCOUNT_PROVIDER) {
        if (!accountAvailable) continue
      } else if (!configured) {
        continue
      }
      prepared.push({ entry, namespace, settingsPath, profileValue, configured })
    }
    prepared.sort((left, right) => {
      const rank = item => item.entry.provider === ACCOUNT_PROVIDER ? 0
        : item.entry.provider === OFFICIAL_PROVIDER ? 1 : 2
      return rank(left) - rank(right)
    })
    const credentialRefs = []
    const rowMeta = []
    for (const item of prepared) {
      const { entry, namespace, settingsPath, profileValue } = item
      const adapter = this.rowAdapter(entry)
      const derived = adapter === 'account' ? '' : deriveKeyRef(entry.provider)
      const named = adapter === 'account' ? undefined
        : (typeof profileValue?.apiKeyEnv === 'string' && profileValue.apiKeyEnv.length > 0
          ? profileValue.apiKeyEnv : undefined)
      const ref = adapter === 'account' ? undefined : (named || derived)
      const nativeEnv = Array.isArray(entry.nativeAuth?.env) ? entry.nativeAuth.env.map(String) : []
      if (ref) credentialRefs.push(ref)
      for (const native of nativeEnv) credentialRefs.push(native)
      rowMeta.push({ ...item, adapter, derived, named, ref, nativeEnv })
    }
    const credentialRead = await this.describeCredentials(credentialRefs)
    const credentials = credentialRead.credentials
    const schema = schemaInfo(namespaces)
    const providers = rowMeta.map(item => {
      const { entry, namespace, settingsPath, profileValue, adapter, derived, named, ref, nativeEnv } = item
      const modelInfo = this.rawModelsInfo(item, catalog, schema)
      const row = {
        provider: entry.provider,
        displayName: typeof profileValue?.displayName === 'string' && profileValue.displayName.length > 0
          ? profileValue.displayName
          : (typeof entry.displayName === 'string' && entry.displayName.length > 0 ? entry.displayName : entry.provider),
        providerId: entry.provider,
        settingsNs: entry.settingsNs,
        settingsPath,
        adapter,
        active: entry.active === true,
        configured: item.configured,
        removable: adapter === 'pi-ai' && settingsPath.length > 0 &&
          hasPath(namespace?.user, settingsPath) && !hasPath(namespace?.base, settingsPath),
        editable: view.writable === true && namespace !== undefined && adapter !== 'account',
        keySupported: adapter === 'account' ? false
          : (named !== undefined || !entry.nativeAuth || nativeEnv.length > 0),
        nativeAuthOAuth: entry.nativeAuth?.oauth === true,
        nativeAuthEnv: nativeEnv,
        derivedApiKeyEnv: derived || '',
        apiKeyEnv: named || '',
        credentialRef: ref || '',
        credential: ref ? credentials[ref] || { configured: false, writable: false } : null,
        nativeCredentials: nativeEnv.map(name => ({
          ref: name,
          configured: credentials[name]?.configured === true,
        })),
        isCustom: adapter === 'pi-ai' && entry.declared === true,
        accountAvailable: adapter === 'account' ? accountAvailable : undefined,
        defaultBaseURL: entry.provider === OFFICIAL_PROVIDER
          ? DEEPSEEK_DEFAULT_BASE_URL
          : (typeof entry.defaultBaseURL === 'string' ? entry.defaultBaseURL : ''),
        baseURL: typeof profileValue?.baseURL === 'string' ? profileValue.baseURL : '',
        api: typeof profileValue?.api === 'string' ? profileValue.api : '',
        retryPolicy: isObject(profileValue?.retryPolicy) ? cloneJson(profileValue.retryPolicy) : null,
        retryPolicyExplicit: hasPath(namespace?.user, [...settingsPath, 'retryPolicy']),
        error: typeof entry.error === 'string' ? entry.error : '',
        revision: Number.isInteger(namespace?.revision) ? namespace.revision : 0,
        ...modelInfo,
      }
      if (row.accountAvailable === undefined) delete row.accountAvailable
      return row
    })
    const configuredIds = new Set(rowMeta.map(item => item.entry.provider))
    const availableProviders = entries
      .filter(entry => isObject(entry) && typeof entry.provider === 'string' && entry.provider.length > 0 &&
        entry.provider !== ACCOUNT_PROVIDER && !configuredIds.has(entry.provider))
      .map(entry => ({
        provider: entry.provider,
        displayName: typeof entry.displayName === 'string' && entry.displayName.length > 0 ? entry.displayName : entry.provider,
        defaultBaseURL: typeof entry.defaultBaseURL === 'string' ? entry.defaultBaseURL : '',
        nativeAuth: entry.nativeAuth ? { oauth: entry.nativeAuth.oauth === true, env: Array.isArray(entry.nativeAuth.env) ? entry.nativeAuth.env.map(String) : [] } : null,
        error: typeof entry.error === 'string' ? entry.error : '',
      }))
    const auxiliary = this.auxiliarySnapshot(view, catalog, namespaces)
    const piAi = findNamespace(view, PI_AI_NS)
    const catalogView = catalog ? {
      available: true,
      default: catalog.default || null,
      groups: Array.isArray(catalog.groups) ? catalog.groups : [],
      failures: Array.isArray(catalog.failures) ? catalog.failures : [],
    } : { available: false, default: null, groups: [], failures: [] }
    return {
      ok: true,
      writable: view.writable === true,
      channel: this.channel.publicInfo(),
      providers,
      availableProviders,
      auxiliary,
      catalog: catalogView,
      credentialError: credentialRead.error,
      revisions: {
        [PI_AI_NS]: Number.isInteger(piAi?.revision) ? piAi.revision : 0,
        [AUXILIARY_NS]: Number.isInteger(findNamespace(view, AUXILIARY_NS)?.revision)
          ? findNamespace(view, AUXILIARY_NS).revision : 0,
      },
      protocols: schema.protocols,
      reasoningLevels: schema.reasoningLevels,
      retryableCodes: schema.retryableCodes,
      retryDefaults: schema.retryDefaults,
    }
  }

  rawModelsInfo(item, catalog, schema) {
    const { entry, namespace, profileValue, adapter } = item
    const normalized = adapter === 'account'
      ? this.normalizedModels(null, entry, undefined, undefined, catalog)
      : this.normalizedModels(undefined, entry, namespace, profileValue, catalog)
    return {
      models: normalized.models,
      modelsExplicit: normalized.modelsExplicit,
      modelsSource: normalized.modelsSource,
      protocols: schema.protocols,
      reasoningLevels: schema.reasoningLevels,
      retryableCodes: schema.retryableCodes,
      retryDefaults: schema.retryDefaults,
    }
  }

  auxiliarySnapshot(view, catalog, namespaces) {
    const viewNs = findNamespace(view, AUXILIARY_NS)
    if (!viewNs) return { available: false, writable: false, value: null, revision: 0, slots: [] }
    const raw = viewNs.value?.model
    let value = 'automatic'
    if (isObject(raw)) {
      value = {
        provider: typeof raw.provider === 'string' ? raw.provider : '',
        model: typeof raw.model === 'string' ? raw.model : '',
        ...(typeof raw.reasoningEffort === 'string' && raw.reasoningEffort.length > 0
          ? { reasoningEffort: raw.reasoningEffort } : {}),
      }
    }
    const slots = Array.isArray(catalog?.auxiliarySlots)
      ? catalog.auxiliarySlots.filter(isObject).map(slot => {
        const ns = typeof slot.settingsNs === 'string' ? namespaces.get(slot.settingsNs) : undefined
        return {
          id: typeof slot.id === 'string' ? slot.id : '',
          label: labelText(slot.label),
          settingsNs: typeof slot.settingsNs === 'string' ? slot.settingsNs : '',
          defaultModel: typeof slot.defaultModel === 'string' ? slot.defaultModel : '',
          defaultEffort: typeof slot.defaultEffort === 'string' ? slot.defaultEffort : '',
          notice: typeof slot.notice === 'string' ? slot.notice : '',
          value: ns?.value ?? null,
          revision: Number.isInteger(ns?.revision) ? ns.revision : 0,
        }
      })
      : []
    return {
      available: true,
      writable: view.writable === true,
      value,
      revision: Number.isInteger(viewNs.revision) ? viewNs.revision : 0,
      slots,
    }
  }

  async channelFor(deviceId) {
    return { ok: true, ...this.channel.issueChallenge(deviceId) }
  }

  freshNamespace(view, ns) {
    const namespace = findNamespace(view, ns)
    if (!namespace) throw new ModelSettingsError(503, 'model-settings/unavailable', '当前 DSH 缺少该模型设置')
    return namespace
  }

  expectedRevision(payload) {
    if (!Number.isInteger(payload.expectedRevision) || payload.expectedRevision < 0) {
      throw new ModelSettingsError(400, 'model-settings/revision-required', '需要有效的设置修订号')
    }
    return payload.expectedRevision
  }

  async mutateSettings(ns, ops, expectedRevision) {
    const settings = this.gateway.settingsService()
    if (!settings) throw new ModelSettingsError(503, 'model-settings/unavailable', '当前 DSH 不提供共享设置')
    try {
      await this.gateway.runOutsideHmr(() => settings.mutate(ns, ops, expectedRevision))
    } catch (error) {
      if (error?.code === 'SETTINGS_CONFLICT') {
        throw new ModelSettingsError(409, 'model-settings/conflict', 'DSH 设置已变化，请刷新后重试')
      }
      throw new ModelSettingsError(400, 'model-settings/rejected', 'DSH 拒绝了模型设置修改')
    }
  }

  entryForProvider(entries, provider) {
    return entries.find(entry => entry && entry.provider === provider)
  }

  async apply(deviceId, envelope) {
    const payload = this.channel.open(envelope, deviceId)
    if (!['credential.set', 'credential.unset', 'provider.save', 'provider.remove', 'auxiliary.save'].includes(payload.action)) {
      throw new ModelSettingsError(400, 'model-settings/action', '不支持的模型设置操作')
    }
    const view = await this.readView()
    if (view.writable !== true) {
      throw new ModelSettingsError(503, 'model-settings/read-only', '当前 DSH 模型设置为只读')
    }
    if (payload.action === 'credential.set') {
      await this.credentialSet(payload, view)
    } else if (payload.action === 'credential.unset') {
      await this.credentialUnset(payload, view)
    } else if (payload.action === 'provider.save') {
      await this.providerSave(payload, view)
    } else if (payload.action === 'provider.remove') {
      await this.providerRemove(payload, view)
    } else if (payload.action === 'auxiliary.save') {
      await this.auxiliarySave(payload, view)
    }
    return this.snapshot()
  }

  async discover(deviceId, envelope) {
    const payload = this.channel.open(envelope, deviceId)
    if (payload.action !== 'models.discover') {
      throw new ModelSettingsError(400, 'model-settings/action', '不支持的模型发现操作')
    }
    const request = {}
    if (typeof payload.provider === 'string' && PROVIDER_ID.test(payload.provider)) request.provider = payload.provider
    if (typeof payload.baseURL === 'string' && payload.baseURL.length > 0) {
      const baseUrl = this.validBaseUrl(payload.baseURL, '基础地址')
      // Discovery may carry a one-shot apiKey, so refuse local/private targets
      // to avoid sending it to host services or the cloud metadata endpoint.
      const parsed = new URL(baseUrl)
      const host = parsed.hostname.toLowerCase().replace(/^\[|\]$/g, '')
      if (host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') ||
        /^127\./.test(host) || /^10\./.test(host) || /^192\.168\./.test(host) ||
        /^169\.254\./.test(host) || /^::1$/.test(host) || /^fc|^fd/.test(host) ||
        /^172\.(1[6-9]|2\d|3[01])\./.test(host)) {
        throw new ModelSettingsError(400, 'model-settings/bad-url', '模型发现不能使用本机或内网地址')
      }
      request.baseURL = baseUrl
    }
    if (typeof payload.api === 'string' && payload.api.length > 0) {
      if (!FALLBACK_PROTOCOLS.includes(payload.api) && !(await this.snapshotSchema()).protocols.includes(payload.api)) {
        throw new ModelSettingsError(400, 'model-settings/bad-protocol', '不支持的 API 协议')
      }
      request.api = payload.api
    }
    if (typeof payload.apiKey === 'string') {
      const key = this.validApiKey(payload.apiKey)
      if (key.length > 0) request.apiKey = key
    }
    const llm = this.gateway.service('llm')
    if (!llm || typeof llm.discoverModels !== 'function') {
      throw new ModelSettingsError(503, 'model-settings/discovery-unavailable', '当前 DSH 不支持模型发现')
    }
    let models
    try {
      models = await llm.discoverModels(PI_AI_NS, request)
    } catch (error) {
      // Upstream errors can contain internal URLs or header fragments; log for
      // local diagnosis and return a generic message to the paired client.
      this.gateway.log('error', 'model discovery failed', error?.message || String(error))
      throw new ModelSettingsError(400, 'model-settings/discovery-failed', '模型端点没有返回可用列表')
    }
    return {
      ok: true,
      models: (Array.isArray(models) ? models : []).filter(isObject).map(model => ({
        id: typeof model.id === 'string' ? model.id : '',
        name: typeof model.name === 'string' ? model.name : '',
        ...(typeof model.contextWindow === 'number' ? { contextWindow: model.contextWindow } : {}),
        ...(typeof model.maxTokens === 'number' ? { maxTokens: model.maxTokens } : {}),
        input: normalizeModal(model.inputModalities),
      })).filter(model => model.id.length > 0),
    }
  }

  async snapshotSchema() {
    return schemaInfo(new Map((await this.readView()).namespaces.map(item => [item.ns, item])))
  }

  async providerCredentialsContext(provider, view) {
    const entries = await this.directory()
    const entry = this.entryForProvider(entries, provider)
    if (!entry || entry.provider === ACCOUNT_PROVIDER) {
      throw new ModelSettingsError(404, 'model-settings/provider-not-found', '模型提供商不存在')
    }
    const adapter = this.rowAdapter(entry)
    if (adapter !== 'pi-ai' && adapter !== 'deepseek') {
      throw new ModelSettingsError(400, 'model-settings/provider-unsupported', '该提供商不支持此编辑方式')
    }
    const namespace = this.freshNamespace(view, entry.settingsNs)
    const settingsPath = Array.isArray(entry.settingsPath) ? entry.settingsPath.map(String) : []
    const profileValue = settingsPath.length === 0 ? namespace.value : getPath(namespace.value, settingsPath)
    if (!isObject(profileValue)) {
      throw new ModelSettingsError(409, 'model-settings/provider-not-configured', '请先保存提供商配置')
    }
    const named = typeof profileValue.apiKeyEnv === 'string' && profileValue.apiKeyEnv.length > 0
      ? profileValue.apiKeyEnv : undefined
    const derived = deriveKeyRef(provider)
    return { entry, adapter, namespace, settingsPath, profileValue, named, derived, ref: named || derived }
  }

  validApiKey(value) {
    if (typeof value !== 'string') throw new ModelSettingsError(400, 'model-settings/bad-key', 'API 密钥格式无效')
    const normalized = value.trim()
    if (normalized.length === 0 || normalized.length > 4096 || !PRINTABLE_KEY.test(normalized)) {
      throw new ModelSettingsError(400, 'model-settings/bad-key', 'API 密钥包含不可用字符或为空')
    }
    return normalized
  }

  async credentialSet(payload, view) {
    const provider = typeof payload.provider === 'string' ? payload.provider : ''
    if (!PROVIDER_ID.test(provider)) throw new ModelSettingsError(400, 'model-settings/bad-provider', '提供商 ID 无效')
    const value = this.validApiKey(payload.value)
    const context = await this.providerCredentialsContext(provider, view)
    const ref = context.ref
    if (context.named === undefined) {
      const setRef = context.settingsPath.concat('apiKeyEnv')
      const expected = this.expectedRevision(payload)
      await this.mutateSettings(context.entry.settingsNs,
        [{ op: 'set', path: setRef, value: ref }], expected)
    }
    const controller = this.gateway.service('credentialsController')
    if (!controller || typeof controller.set !== 'function') {
      throw new ModelSettingsError(503, 'model-settings/credentials-unavailable', '当前 DSH 不提供凭据写入')
    }
    try {
      await this.gateway.runOutsideHmr(() => controller.set(ref, value))
    } catch {
      throw new ModelSettingsError(400, 'model-settings/credential-rejected', 'DSH 拒绝了 API 密钥写入；请重试')
    }
  }

  async credentialUnset(payload, view) {
    const provider = typeof payload.provider === 'string' ? payload.provider : ''
    if (!PROVIDER_ID.test(provider)) throw new ModelSettingsError(400, 'model-settings/bad-provider', '提供商 ID 无效')
    const context = await this.providerCredentialsContext(provider, view)
    const controller = this.gateway.service('credentialsController')
    if (!controller || typeof controller.unset !== 'function') {
      throw new ModelSettingsError(503, 'model-settings/credentials-unavailable', '当前 DSH 不提供凭据写入')
    }
    try {
      await this.gateway.runOutsideHmr(() => controller.unset(context.ref))
    } catch {
      throw new ModelSettingsError(400, 'model-settings/credential-rejected', 'DSH 拒绝了 API 密钥清除')
    }
    if (context.adapter === 'pi-ai' && context.entry.declared === false &&
      context.named !== undefined && context.named === context.derived) {
      const expected = this.expectedRevision(payload)
      await this.mutateSettings(context.entry.settingsNs,
        [{ op: 'unset', path: context.settingsPath.concat('apiKeyEnv') }], expected)
    }
  }

  validProviderId(provider) {
    if (typeof provider !== 'string' || !PROVIDER_ID.test(provider)) {
      throw new ModelSettingsError(400, 'model-settings/bad-provider', '提供商 ID 只能包含字母、数字、点、下划线和连字符')
    }
    return provider
  }

  validBaseUrl(value, label) {
    if (typeof value !== 'string' || value.trim().length === 0 || value.length > 2048) {
      throw new ModelSettingsError(400, 'model-settings/bad-url', `${label}不能为空或过长`)
    }
    let url
    try {
      url = new URL(value.trim())
    } catch {
      throw new ModelSettingsError(400, 'model-settings/bad-url', `${label}不是有效地址`)
    }
    if (url.protocol !== 'http:' && url.protocol !== 'https:') {
      throw new ModelSettingsError(400, 'model-settings/bad-url', `${label}必须使用 HTTP 或 HTTPS`)
    }
    if (url.username.length > 0 || url.password.length > 0) {
      throw new ModelSettingsError(400, 'model-settings/bad-url', `${label}不能包含账号密码`)
    }
    const host = url.hostname.toLowerCase().replace(/^\[|\]$/g, '')
    if (host === '169.254.169.254' || host.startsWith('169.254.') || host === 'metadata.google.internal') {
      throw new ModelSettingsError(400, 'model-settings/bad-url', `${label}不能使用云元数据地址`)
    }
    return value.trim()
  }

  normalizeRetryPolicy(input) {
    if (!isObject(input)) throw new ModelSettingsError(400, 'model-settings/bad-retry', '重试策略格式无效')
    if (input.mode !== 'normal' && input.mode !== 'always') {
      throw new ModelSettingsError(400, 'model-settings/bad-retry', '重试策略模式无效')
    }
    const backoff = input.backoff
    if (!isObject(backoff)) throw new ModelSettingsError(400, 'model-settings/bad-retry', '重试退避配置无效')
    const initial = Number(backoff.initialDelayMs)
    const max = Number(backoff.maxDelayMs)
    const jitter = Number(backoff.jitterRatio)
    if (!Number.isFinite(initial) || initial <= 0 || initial > 2147483647 ||
      !Number.isFinite(max) || max <= 0 || max > 2147483647 ||
      !Number.isFinite(jitter) || jitter < 0 || jitter > 1 || initial > max) {
      throw new ModelSettingsError(400, 'model-settings/bad-retry', '重试退避数值无效')
    }
    const normalizedBackoff = { initialDelayMs: initial, maxDelayMs: max, jitterRatio: jitter }
    if (input.mode === 'always') return { mode: 'always', backoff: normalizedBackoff }
    if (!Number.isInteger(input.maxRetries) || input.maxRetries < 0) {
      throw new ModelSettingsError(400, 'model-settings/bad-retry', '最大重试次数无效')
    }
    if (!Array.isArray(input.retryableCodes) || input.retryableCodes.length === 0) {
      throw new ModelSettingsError(400, 'model-settings/bad-retry', '至少选择一个可重试错误码')
    }
    const codes = []
    for (const code of input.retryableCodes) {
      if (typeof code !== 'string' || code.trim().length === 0 || code.length > 128 || !PRINTABLE_KEY.test(code.trim())) {
        throw new ModelSettingsError(400, 'model-settings/bad-retry', '可重试错误码无效')
      }
      const normalized = code.trim()
      if (codes.includes(normalized)) throw new ModelSettingsError(400, 'model-settings/bad-retry', '可重试错误码不能重复')
      codes.push(normalized)
    }
    return { mode: 'normal', maxRetries: input.maxRetries, retryableCodes: codes, backoff: normalizedBackoff }
  }

  normalizeReasoningEfforts(input, levels) {
    if (input === false) return false
    if (!isObject(input)) throw new ModelSettingsError(400, 'model-settings/bad-reasoning', '推理等级配置无效')
    const entries = Object.entries(input)
    if (entries.length === 0) throw new ModelSettingsError(400, 'model-settings/bad-reasoning', '至少配置一个推理等级')
    const result = {}
    let enabled = 0
    for (const [level, rawValue] of entries) {
      if (!levels.includes(level)) throw new ModelSettingsError(400, 'model-settings/bad-reasoning', '不支持的推理等级')
      if (rawValue !== null && typeof rawValue !== 'string') {
        throw new ModelSettingsError(400, 'model-settings/bad-reasoning', '推理参数值无效')
      }
      const value = typeof rawValue === 'string' ? rawValue.trim() : ''
      if (level !== 'off' && value.length === 0) {
        throw new ModelSettingsError(400, 'model-settings/bad-reasoning', '非 Off 推理等级需要 API 参数值')
      }
      result[level] = value.length > 0 ? value : null
      if (level !== 'off') enabled += 1
    }
    if (enabled === 0) throw new ModelSettingsError(400, 'model-settings/bad-reasoning', '至少配置一个非 Off 推理等级')
    return result
  }

  normalizeModels(input, adapter, existingModels, reasoningLevels) {
    if (!Array.isArray(input) || input.length === 0) {
      throw new ModelSettingsError(400, 'model-settings/bad-models', '至少保留一个模型')
    }
    const existingById = new Map()
    if (Array.isArray(existingModels)) {
      for (const model of existingModels) {
        if (isObject(model) && typeof model.id === 'string') existingById.set(model.id, model)
      }
    }
    const seen = new Set()
    const out = []
    for (const draft of input) {
      if (!isObject(draft)) throw new ModelSettingsError(400, 'model-settings/bad-models', '模型配置格式无效')
      const id = typeof draft.id === 'string' ? draft.id.trim() : ''
      if (id.length === 0 || id.length > 300 || /[\u0000-\u001f\u007f]/.test(id)) {
        throw new ModelSettingsError(400, 'model-settings/bad-models', '模型 ID 无效')
      }
      if (seen.has(id)) throw new ModelSettingsError(400, 'model-settings/bad-models', '模型 ID 不能重复：' + id)
      seen.add(id)
      const sourceId = typeof draft.originalId === 'string' && draft.originalId.length > 0 ? draft.originalId : id
      const previous = existingById.get(sourceId)
      const model = previous && isObject(previous) ? cloneJson(previous) : {}
      model.id = id
      const name = typeof draft.name === 'string' ? draft.name.trim() : ''
      if (name.length > 300) throw new ModelSettingsError(400, 'model-settings/bad-models', '模型显示名称过长')
      if (name.length > 0) model.name = name
      else delete model.name
      for (const field of ['contextWindow', 'maxTokens']) {
        if (hasOwn(draft, field) && draft[field] !== null && draft[field] !== undefined) {
          if (!Number.isInteger(draft[field]) || draft[field] <= 0) {
            throw new ModelSettingsError(400, 'model-settings/bad-models', '模型容量必须是正整数')
          }
          model[field] = draft[field]
        } else if (hasOwn(draft, field)) {
          delete model[field]
        }
      }
      if (hasOwn(draft, 'input')) {
        const inputModalities = normalizeModal(draft.input)
        if (inputModalities.length > 0) {
          if (adapter === 'deepseek') model.inputModalities = inputModalities
          else model.input = inputModalities
        } else {
          delete model.inputModalities
          delete model.input
        }
      }
      if (adapter === 'pi-ai' && hasOwn(draft, 'reasoningEfforts')) {
        if (draft.reasoningEfforts === null) delete model.reasoningEfforts
        else model.reasoningEfforts = this.normalizeReasoningEfforts(draft.reasoningEfforts, reasoningLevels)
      }
      out.push(model)
    }
    return out
  }

  async providerSave(payload, view) {
    const provider = this.validProviderId(payload.provider)
    const mode = payload.mode
    if (mode !== 'update' && mode !== 'add') throw new ModelSettingsError(400, 'model-settings/bad-mode', '不支持的保存方式')
    const custom = payload.custom === true
    const isAdd = mode === 'add'
    const profile = isObject(payload.profile) ? payload.profile : {}
    const allowed = new Set(['baseURL', 'displayName', 'api', 'models', 'retryPolicy'])
    for (const key of Object.keys(profile)) {
      if (!allowed.has(key)) throw new ModelSettingsError(400, 'model-settings/bad-field', '不支持的提供商配置字段')
    }
    const entries = await this.directory()
    const entry = this.entryForProvider(entries, provider)
    if (isAdd && !custom) {
      if (!entry) throw new ModelSettingsError(404, 'model-settings/provider-not-found', '模型提供商不存在')
      if (entry.settingsNs !== PI_AI_NS || entry.provider === ACCOUNT_PROVIDER || entry.provider === OFFICIAL_PROVIDER) {
        throw new ModelSettingsError(400, 'model-settings/provider-unsupported', '该提供商不能这样新增')
      }
    } else if (isAdd && custom) {
      if (entry) throw new ModelSettingsError(409, 'model-settings/provider-exists', '提供商 ID 已存在，请换一个 ID')
      if (provider === ACCOUNT_PROVIDER || provider === OFFICIAL_PROVIDER) {
        throw new ModelSettingsError(400, 'model-settings/provider-unsupported', '该提供商 ID 为保留名称')
      }
    } else if (!entry) {
      throw new ModelSettingsError(404, 'model-settings/provider-not-found', '模型提供商不存在')
    }
    const adapter = entry ? this.rowAdapter(entry) : 'pi-ai'
    if (adapter !== 'pi-ai' && adapter !== 'deepseek') {
      throw new ModelSettingsError(400, 'model-settings/provider-unsupported', '该提供商不支持编辑')
    }
    if (!isAdd && !hasPath(findNamespace(view, entry.settingsNs)?.value, entry.settingsPath || [])) {
      throw new ModelSettingsError(409, 'model-settings/provider-not-configured', '提供商尚未配置，请刷新后重试')
    }
    const schema = await this.snapshotSchema()
    const settingsNs = entry ? entry.settingsNs : PI_AI_NS
    const entryPath = entry && Array.isArray(entry.settingsPath) ? entry.settingsPath.map(String) : ['providers', provider]
    const namespace = this.freshNamespace(view, settingsNs)
    const profilePath = isAdd ? ['providers', provider] : entryPath
    const customRoute = isAdd ? custom : adapter === 'pi-ai' && entry.declared === true
    if (!customRoute && (hasOwn(profile, 'displayName') || hasOwn(profile, 'api'))) {
      throw new ModelSettingsError(400, 'model-settings/bad-field', '内置提供商不能修改显示名称或协议')
    }
    const existingProfile = isAdd ? undefined : (profilePath.length === 0 ? namespace.value : getPath(namespace.value, profilePath))
    const existingModels = Array.isArray(existingProfile?.models) ? existingProfile.models : undefined
    const expected = this.expectedRevision(payload)
    const now = profilePath.length === 0 ? namespace.value : getPath(namespace.value, profilePath)
    const currentProfile = isObject(now) ? now : {}
    if (isAdd) {
      if (adapter === 'pi-ai' && entry && (entry.declared === true || hasPath(namespace.value, ['providers', provider]))) {
        throw new ModelSettingsError(409, 'model-settings/provider-exists', '提供商已经配置')
      }
      const next = {}
      if (hasOwn(profile, 'baseURL') && profile.baseURL !== null && profile.baseURL !== undefined) {
        next.baseURL = this.validBaseUrl(profile.baseURL, '基础地址')
      }
      if (hasOwn(profile, 'models') && profile.models !== null && profile.models !== undefined) {
        next.models = this.normalizeModels(profile.models, adapter, undefined, schema.reasoningLevels)
      }
      if (hasOwn(profile, 'retryPolicy') && profile.retryPolicy !== null && profile.retryPolicy !== undefined) {
        next.retryPolicy = this.normalizeRetryPolicy(profile.retryPolicy)
      }
      if (custom) {
        if (typeof next.baseURL !== 'string') throw new ModelSettingsError(400, 'model-settings/bad-url', '自定义 API 需要基础地址')
        if (typeof profile.api !== 'string' || !schema.protocols.includes(profile.api)) {
          throw new ModelSettingsError(400, 'model-settings/bad-protocol', '自定义 API 需要有效协议')
        }
        if (!Array.isArray(next.models) || next.models.length === 0) {
          throw new ModelSettingsError(400, 'model-settings/bad-models', '自定义 API 至少需要一个模型')
        }
        next.api = profile.api
        if (typeof profile.displayName === 'string' && profile.displayName.trim().length > 0) {
          next.displayName = profile.displayName.trim()
        }
        next.apiKeyEnv = deriveKeyRef(provider)
      }
      await this.mutateSettings(settingsNs,
        [{ op: 'set', path: ['providers', provider], value: next }], expected)
      return
    }
    const ops = []
    const basePath = profilePath
    if (hasOwn(profile, 'baseURL')) {
      if (profile.baseURL === null || profile.baseURL === '') {
        if (customRoute) throw new ModelSettingsError(400, 'model-settings/bad-url', '自定义 API 的基础地址不能清空')
        ops.push({ op: 'unset', path: basePath.concat('baseURL') })
      } else {
        ops.push({ op: 'set', path: basePath.concat('baseURL'), value: this.validBaseUrl(profile.baseURL, '基础地址') })
      }
    }
    if (hasOwn(profile, 'api')) {
      if (!customRoute || typeof profile.api !== 'string' || !schema.protocols.includes(profile.api)) {
        throw new ModelSettingsError(400, 'model-settings/bad-protocol', 'API 协议无效')
      }
      ops.push({ op: 'set', path: basePath.concat('api'), value: profile.api })
    }
    if (hasOwn(profile, 'displayName')) {
      if (!customRoute) throw new ModelSettingsError(400, 'model-settings/bad-field', '内置提供商不能修改显示名称')
      if (profile.displayName === null || profile.displayName === '') {
        ops.push({ op: 'unset', path: basePath.concat('displayName') })
      } else {
        if (typeof profile.displayName !== 'string' || profile.displayName.trim().length > 160) {
          throw new ModelSettingsError(400, 'model-settings/bad-name', '显示名称无效')
        }
        ops.push({ op: 'set', path: basePath.concat('displayName'), value: profile.displayName.trim() })
      }
    }
    if (hasOwn(profile, 'models')) {
      if (profile.models === null) {
        if (customRoute) throw new ModelSettingsError(400, 'model-settings/bad-models', '自定义 API 不能清空模型列表')
        ops.push({ op: 'unset', path: basePath.concat('models') })
      } else {
        const models = this.normalizeModels(profile.models, adapter, existingModels, schema.reasoningLevels)
        ops.push({ op: 'set', path: basePath.concat('models'), value: models })
      }
    }
    if (hasOwn(profile, 'retryPolicy')) {
      if (profile.retryPolicy === null) {
        ops.push({ op: 'unset', path: basePath.concat('retryPolicy') })
      } else {
        ops.push({ op: 'set', path: basePath.concat('retryPolicy'), value: this.normalizeRetryPolicy(profile.retryPolicy) })
      }
    }
    if (ops.length > 0) await this.mutateSettings(settingsNs, ops, expected)
  }

  async providerRemove(payload, view) {
    const provider = this.validProviderId(payload.provider)
    const expected = this.expectedRevision(payload)
    const entries = await this.directory()
    const entry = this.entryForProvider(entries, provider)
    if (!entry) throw new ModelSettingsError(404, 'model-settings/provider-not-found', '模型提供商不存在')
    if (this.rowAdapter(entry) !== 'pi-ai' || !Array.isArray(entry.settingsPath) ||
      entry.settingsPath.length === 0 || !hasPath(view.namespaces.find(item => item.ns === entry.settingsNs)?.user, entry.settingsPath) ||
      hasPath(view.namespaces.find(item => item.ns === entry.settingsNs)?.base, entry.settingsPath)) {
      throw new ModelSettingsError(400, 'model-settings/provider-not-removable', '该提供商不能在此删除')
    }
    const namespace = this.freshNamespace(view, entry.settingsNs)
    const profileValue = getPath(namespace.value, entry.settingsPath)
    const ref = typeof profileValue?.apiKeyEnv === 'string' && profileValue.apiKeyEnv.length > 0
      ? profileValue.apiKeyEnv : deriveKeyRef(provider)
    await this.mutateSettings(entry.settingsNs,
      [{ op: 'unset', path: entry.settingsPath.map(String) }], expected)
    if (ref === deriveKeyRef(provider)) {
      const info = (await this.describeCredentials([ref])).credentials[ref]
      if (info?.configured === true && info.writable === true) {
        const controller = this.gateway.service('credentialsController')
        if (controller && typeof controller.unset === 'function') {
          try {
            await this.gateway.runOutsideHmr(() => controller.unset(ref))
          } catch {}
        }
      }
    }
  }

  async auxiliarySave(payload, view) {
    const namespace = this.freshNamespace(view, AUXILIARY_NS)
    const expected = this.expectedRevision(payload)
    const catalog = await this.rawCatalog()
    let value
    if (payload.model === 'automatic') {
      value = 'automatic'
    } else if (isObject(payload.model)) {
      const provider = typeof payload.model.provider === 'string' ? payload.model.provider : ''
      const modelId = typeof payload.model.model === 'string' ? payload.model.model : ''
      const group = catalog?.groups?.find(item => item && item.id === provider)
      const model = group?.models?.find(item => item && item.id === modelId)
      if (!group || !model) throw new ModelSettingsError(400, 'model-settings/bad-auxiliary', '辅助模型不在当前可用目录中')
      value = { provider, model: modelId }
      if (typeof payload.model.reasoningEffort === 'string' && payload.model.reasoningEffort.length > 0) {
        const levels = (model.reasoning?.efforts || []).map(item => item.id)
        if (!levels.includes(payload.model.reasoningEffort)) {
          throw new ModelSettingsError(400, 'model-settings/bad-auxiliary', '该模型不支持所选推理强度')
        }
        value.reasoningEffort = payload.model.reasoningEffort
      }
    } else {
      throw new ModelSettingsError(400, 'model-settings/bad-auxiliary', '辅助模型设置无效')
    }
    await this.mutateSettings(AUXILIARY_NS, [{ op: 'set', path: ['model'], value }], expected)
  }
}
