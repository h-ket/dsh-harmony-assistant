import { http } from '@kit.NetworkKit'
import {
  ApiError,
  ApprovalDecisionRequest,
  ApprovalDecisionResponse,
  ApprovalsResponse,
  BootstrapResponse,
  CancelResponse,
  ConversationOptionsResponse,
  DeviceListResponse,
  DeviceRevokeResponse,
  DirectoryListingResponse,
  HealthResponse,
  ModelApplyRequest,
  ModelChannelResponse,
  ModelDiscoveryResponse,
  ModelSelection,
  ModelSettingsResponse,
  PairResponse,
  PluginBundleUpdateRequest,
  PluginBundleUpdateResponse,
  PluginsResponse,
  PreferenceUpdateRequest,
  PreferencesResponse,
  PromptImage,
  PromptResponse,
  SessionActionResponse,
  SessionCreateResponse,
  SessionDeleteResponse,
  SessionModelResponse,
  SessionPermissionResponse,
  SessionRenameResponse,
  SpeechCatalogResponse,
  SpeechTranscribeRequest,
  SpeechTranscribeResponse,
  WorkspaceCreateResponse,
  WorkspaceEditResponse,
  WorkspaceArchiveAllResponse,
  WorkspaceMutationResponse,
  WorkspaceRenameResponse
} from '../model/Models'

export class GatewayError extends Error {
  code: string

  constructor(code: string, message: string) {
    super(message)
    this.name = 'GatewayError'
    this.code = code
  }
}

interface ErrorEnvelopeLike {
  ok?: boolean
  error?: ApiError
}

interface PairRequest {
  code: string
  deviceName: string
  platform: string
}

interface CreateSessionRequest {
  workspaceId: string
  agentPreset?: string
  model?: ModelSelection
  permission?: string
}

interface SendPromptRequest {
  requestId: string
  text: string
  images: PromptImage[]
  mode?: string
  clientTimeZone?: string
}

interface RevokeDeviceRequest {
  id: string
}

interface SessionActionRequest {
  action: string
  sessionIds: string[]
}

interface TitleRequest {
  title: string
}

interface AddWorkspaceRequest {
  path: string
  title: string
}

interface EditWorkspaceRequest {
  title: string
  paths: string[]
}

interface SessionPermissionRequest {
  preset: string
}

export function normalizeBaseUrl(input: string): string {
  let value: string = input.trim()
  if (value.length === 0) {
    return ''
  }
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    value = 'http://' + value
  }
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1)
  }
  return value
}

export class GatewayClient {
  private readonly baseUrl: string
  private readonly token: string

  constructor(baseUrl: string, token: string) {
    this.baseUrl = normalizeBaseUrl(baseUrl)
    this.token = token
  }

  authHeader(): Record<string, string> {
    let header: Record<string, string> = {
      'Content-Type': 'application/json'
    }
    if (this.token.length > 0) {
      header['Authorization'] = 'Bearer ' + this.token
    }
    return header
  }

  streamUrl(sessionId: string): string {
    return this.baseUrl + '/v1/sessions/' + encodeURIComponent(sessionId) + '/stream'
  }

  private async request(path: string, method: http.RequestMethod, body: string): Promise<string> {
    const req: http.HttpRequest = http.createHttp()
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: this.authHeader(),
        extraData: body,
        connectTimeout: 8000,
        readTimeout: 60000,
        expectDataType: http.HttpDataType.STRING
      }
      const resp: http.HttpResponse = await req.request(this.baseUrl + path, options)
      const code: number = resp.responseCode as number
      let text: string = typeof resp.result === 'string' ? resp.result as string : JSON.stringify(resp.result)
      if (code < 200 || code >= 300) {
        let message: string = '请求失败（HTTP ' + code + '）'
        let errorCode: string = 'gateway/request-failed'
        try {
          const parsed: ErrorEnvelopeLike = JSON.parse(text) as ErrorEnvelopeLike
          if (parsed.error && parsed.error.message) {
            message = parsed.error.message
          }
          if (parsed.error && parsed.error.code) {
            errorCode = parsed.error.code
          }
        } catch (e) {
          // Keep the HTTP status fallback.
        }
        throw new GatewayError(errorCode, message)
      }
      return text
    } finally {
      req.destroy()
    }
  }

  async health(): Promise<HealthResponse> {
    const text: string = await this.request('/v1/health', http.RequestMethod.GET, '')
    return JSON.parse(text) as HealthResponse
  }

  async pair(code: string, deviceName: string): Promise<PairResponse> {
    const body: PairRequest = {
      code: code,
      deviceName: deviceName,
      platform: 'HarmonyOS'
    }
    const text: string = await this.request('/v1/pair', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as PairResponse
  }

  async bootstrap(): Promise<BootstrapResponse> {
    const text: string = await this.request('/v1/bootstrap', http.RequestMethod.GET, '')
    return JSON.parse(text) as BootstrapResponse
  }

  async createSession(workspaceId: string, agentPreset?: string, model?: ModelSelection,
    permission?: string): Promise<SessionCreateResponse> {
    const body: CreateSessionRequest = { workspaceId: workspaceId }
    if (agentPreset !== undefined && agentPreset.length > 0) {
      body.agentPreset = agentPreset
    }
    if (model !== undefined && model.provider.length > 0 && model.model.length > 0) {
      body.model = model
    }
    if (permission !== undefined && permission.length > 0) {
      body.permission = permission
    }
    const text: string = await this.request('/v1/sessions', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as SessionCreateResponse
  }

  async conversationOptions(): Promise<ConversationOptionsResponse> {
    const text: string = await this.request('/v1/options', http.RequestMethod.GET, '')
    return JSON.parse(text) as ConversationOptionsResponse
  }

  async listDirectories(directoryPath: string): Promise<DirectoryListingResponse> {
    const query: string = directoryPath.length > 0 ? '?path=' + encodeURIComponent(directoryPath) : ''
    const text: string = await this.request('/v1/fs/directories' + query, http.RequestMethod.GET, '')
    return JSON.parse(text) as DirectoryListingResponse
  }

  async updateSessionModel(sessionId: string, model: ModelSelection): Promise<SessionModelResponse> {
    const text: string = await this.request(
      '/v1/sessions/' + encodeURIComponent(sessionId) + '/model',
      http.RequestMethod.POST,
      JSON.stringify(model)
    )
    return JSON.parse(text) as SessionModelResponse
  }

  async updateSessionPermission(sessionId: string, preset: string): Promise<SessionPermissionResponse> {
    const body: SessionPermissionRequest = { preset: preset }
    const text: string = await this.request(
      '/v1/sessions/' + encodeURIComponent(sessionId) + '/permission',
      http.RequestMethod.POST,
      JSON.stringify(body)
    )
    return JSON.parse(text) as SessionPermissionResponse
  }

  async sendPrompt(sessionId: string, requestId: string, textValue: string, images: PromptImage[],
    clientTimeZone?: string, mode?: string): Promise<PromptResponse> {
    const body: SendPromptRequest = {
      requestId: requestId,
      text: textValue,
      images: images
    }
    if (mode === 'queue' || mode === 'steer') {
      body.mode = mode
    }
    // Only send a zone when the device resolved one; the gateway uses its own
    // configured default otherwise, which is safer than a hardcoded zone.
    if (clientTimeZone !== undefined && clientTimeZone.length > 0) {
      body.clientTimeZone = clientTimeZone
    }
    const text: string = await this.request(
      '/v1/sessions/' + encodeURIComponent(sessionId) + '/prompts',
      http.RequestMethod.POST,
      JSON.stringify(body)
    )
    return JSON.parse(text) as PromptResponse
  }

  async cancel(sessionId: string): Promise<CancelResponse> {
    const text: string = await this.request(
      '/v1/sessions/' + encodeURIComponent(sessionId) + '/cancel',
      http.RequestMethod.POST,
      '{}'
    )
    return JSON.parse(text) as CancelResponse
  }

  async updateSessionFlags(action: string, sessionIds: string[]): Promise<SessionActionResponse> {
    const body: SessionActionRequest = {
      action: action,
      sessionIds: sessionIds
    }
    const text: string = await this.request(
      '/v1/sessions/actions',
      http.RequestMethod.POST,
      JSON.stringify(body)
    )
    return JSON.parse(text) as SessionActionResponse
  }

  async renameSession(sessionId: string, title: string): Promise<SessionRenameResponse> {
    const body: TitleRequest = { title: title }
    const text: string = await this.request(
      '/v1/sessions/' + encodeURIComponent(sessionId) + '/rename',
      http.RequestMethod.POST,
      JSON.stringify(body)
    )
    return JSON.parse(text) as SessionRenameResponse
  }

  async deleteSession(sessionId: string): Promise<SessionDeleteResponse> {
    const text: string = await this.request(
      '/v1/sessions/' + encodeURIComponent(sessionId) + '/delete',
      http.RequestMethod.POST,
      '{}'
    )
    return JSON.parse(text) as SessionDeleteResponse
  }

  async renameWorkspace(workspaceId: string, title: string): Promise<WorkspaceRenameResponse> {
    const body: TitleRequest = { title: title }
    const text: string = await this.request(
      '/v1/workspaces/' + encodeURIComponent(workspaceId) + '/rename',
      http.RequestMethod.POST,
      JSON.stringify(body)
    )
    return JSON.parse(text) as WorkspaceRenameResponse
  }

  async createWorkspace(path: string, title: string): Promise<WorkspaceCreateResponse> {
    const body: AddWorkspaceRequest = { path: path, title: title }
    const text: string = await this.request('/v1/workspaces', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as WorkspaceCreateResponse
  }

  async editWorkspace(workspaceId: string, title: string, paths: string[]): Promise<WorkspaceEditResponse> {
    const body: EditWorkspaceRequest = { title: title, paths: paths }
    const text: string = await this.request(
      '/v1/workspaces/' + encodeURIComponent(workspaceId) + '/edit',
      http.RequestMethod.POST,
      JSON.stringify(body)
    )
    return JSON.parse(text) as WorkspaceEditResponse
  }

  async archiveAllWorkspaceSessions(workspaceId: string): Promise<WorkspaceArchiveAllResponse> {
    const text: string = await this.request(
      '/v1/workspaces/' + encodeURIComponent(workspaceId) + '/archive-all-sessions',
      http.RequestMethod.POST,
      '{}'
    )
    return JSON.parse(text) as WorkspaceArchiveAllResponse
  }

  async archiveWorkspace(workspaceId: string): Promise<WorkspaceMutationResponse> {
    const text: string = await this.request(
      '/v1/workspaces/' + encodeURIComponent(workspaceId) + '/archive',
      http.RequestMethod.POST,
      '{}'
    )
    return JSON.parse(text) as WorkspaceMutationResponse
  }

  async deleteWorkspace(workspaceId: string): Promise<WorkspaceMutationResponse> {
    const text: string = await this.request(
      '/v1/workspaces/' + encodeURIComponent(workspaceId) + '/delete',
      http.RequestMethod.POST,
      '{}'
    )
    return JSON.parse(text) as WorkspaceMutationResponse
  }

  async revokeDevice(): Promise<void> {
    await this.request('/v1/device/revoke', http.RequestMethod.POST, '{}')
  }

  async listDevices(): Promise<DeviceListResponse> {
    const text: string = await this.request('/v1/devices', http.RequestMethod.GET, '')
    return JSON.parse(text) as DeviceListResponse
  }

  async revokeDeviceById(id: string): Promise<DeviceRevokeResponse> {
    const body: RevokeDeviceRequest = { id: id }
    const text: string = await this.request('/v1/devices/revoke', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as DeviceRevokeResponse
  }

  async getPreferences(): Promise<PreferencesResponse> {
    const text: string = await this.request('/v1/preferences', http.RequestMethod.GET, '')
    return JSON.parse(text) as PreferencesResponse
  }

  async updatePreferences(body: PreferenceUpdateRequest): Promise<PreferencesResponse> {
    const text: string = await this.request('/v1/preferences', http.RequestMethod.PATCH, JSON.stringify(body))
    return JSON.parse(text) as PreferencesResponse
  }

  async modelSettings(): Promise<ModelSettingsResponse> {
    const text: string = await this.request('/v1/model-settings', http.RequestMethod.GET, '')
    return JSON.parse(text) as ModelSettingsResponse
  }

  async modelSettingsChannel(): Promise<ModelChannelResponse> {
    const text: string = await this.request('/v1/model-settings/channel', http.RequestMethod.GET, '')
    return JSON.parse(text) as ModelChannelResponse
  }

  async applyModelSettings(body: ModelApplyRequest): Promise<ModelSettingsResponse> {
    const text: string = await this.request('/v1/model-settings/apply', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as ModelSettingsResponse
  }

  async discoverModels(body: ModelApplyRequest): Promise<ModelDiscoveryResponse> {
    const text: string = await this.request('/v1/model-settings/discover', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as ModelDiscoveryResponse
  }

  async listPlugins(): Promise<PluginsResponse> {
    const text: string = await this.request('/v1/plugins', http.RequestMethod.GET, '')
    return JSON.parse(text) as PluginsResponse
  }

  async setPluginBundleEnabled(name: string, enabled: boolean): Promise<PluginBundleUpdateResponse> {
    const body: PluginBundleUpdateRequest = { name: name, enabled: enabled }
    const text: string = await this.request('/v1/plugins/bundle', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as PluginBundleUpdateResponse
  }

  async speechCatalog(): Promise<SpeechCatalogResponse> {
    const text: string = await this.request('/v1/speech/catalog', http.RequestMethod.GET, '')
    return JSON.parse(text) as SpeechCatalogResponse
  }

  async listApprovals(): Promise<ApprovalsResponse> {
    const text: string = await this.request('/v1/approvals', http.RequestMethod.GET, '')
    return JSON.parse(text) as ApprovalsResponse
  }

  async decideApproval(id: string, outcome: string): Promise<ApprovalDecisionResponse> {
    const body: ApprovalDecisionRequest = { outcome: outcome }
    const text: string = await this.request('/v1/approvals/' + encodeURIComponent(id),
      http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as ApprovalDecisionResponse
  }

  async transcribeSpeech(audioBase64: string, providerId?: string, language?: string): Promise<SpeechTranscribeResponse> {
    const body: SpeechTranscribeRequest = { audioBase64: audioBase64 }
    if (providerId !== undefined && providerId.length > 0) {
      body.providerId = providerId
    }
    if (language !== undefined && language.length > 0) {
      body.language = language
    }
    const text: string = await this.request('/v1/speech/transcribe', http.RequestMethod.POST, JSON.stringify(body))
    return JSON.parse(text) as SpeechTranscribeResponse
  }
}
