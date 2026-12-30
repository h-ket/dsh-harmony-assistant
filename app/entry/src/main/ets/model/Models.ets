export interface ApiError {
  code?: string
  message?: string
}

export interface HealthResponse {
  ok?: boolean
  service?: string
  protocol?: number
  version?: string
  error?: ApiError
}

export interface WorkspaceInfo {
  id: string
  title: string
  path: string
  paths?: string[]
  isDefault?: boolean
  sessionIds?: string[]
  parentId?: string
}

export interface ModelSelection {
  provider: string
  model: string
  reasoningEffort?: string
}

export interface SessionInfo {
  id: string
  title: string
  workspaceId: string
  running: boolean
  updatedAt: number
  preset?: string
  model?: ModelSelection
  permission?: string
  presetSelectable?: boolean
}

export interface DirectoryEntry {
  name: string
  path: string
}

export interface DirectoryRoot {
  kind: string
  name: string
  path: string
}

export interface DirectoryListingResponse {
  ok?: boolean
  path?: string
  parent?: string | null
  roots?: DirectoryRoot[]
  entries?: DirectoryEntry[]
  total?: number
  truncated?: boolean
  error?: ApiError
}

export interface AgentPresetOption {
  id: string
  name: string
  description?: string
  isDefault?: boolean
  available?: boolean
}

export interface AgentPresetCatalog {
  available?: boolean
  items?: AgentPresetOption[]
}

export interface PermissionOption {
  value: string
  name: string
  description?: string
}

export interface PermissionCatalogInfo {
  available?: boolean
  options?: PermissionOption[]
  defaultPreset?: string
}

export interface ModelReasoningEffort {
  id: string
  name: string
  description?: string
}

export interface ModelReasoning {
  efforts?: ModelReasoningEffort[]
  defaultEffort?: string
}

export interface ModelCatalogModel {
  id: string
  name: string
  description?: string
  reasoning?: ModelReasoning
  badge?: string
}

export interface ModelProviderGroup {
  id: string
  name: string
  models?: ModelCatalogModel[]
}

export interface ModelCatalogFailure {
  id: string
  name: string
  message?: string
}

export interface ModelCatalogInfo {
  available?: boolean
  default?: ModelSelection | null
  groups?: ModelProviderGroup[]
  failures?: ModelCatalogFailure[]
}

export interface ConversationOptionsResponse {
  ok?: boolean
  defaultWorkspaceId?: string
  presets?: AgentPresetCatalog
  permissions?: PermissionCatalogInfo
  models?: ModelCatalogInfo
  error?: ApiError
}

export interface WorkspaceEditResponse {
  ok?: boolean
  workspaceId?: string
  title?: string
  path?: string
  paths?: string[]
  error?: ApiError
}

export interface SessionModelResponse {
  ok?: boolean
  sessionId?: string
  model?: ModelSelection
  error?: ApiError
}

export interface SessionPermissionResponse {
  ok?: boolean
  sessionId?: string
  permission?: string
  error?: ApiError
}

export interface DeviceInfo {
  id?: string
  name?: string
  platform?: string
  platformVersion?: string
  createdAt?: number
  lastSeenAt?: number
}

export interface PairResponse {
  ok?: boolean
  protocol?: number
  token?: string
  device?: DeviceInfo
  defaultWorkspaceId?: string
  error?: ApiError
}

export interface BootstrapResponse {
  ok?: boolean
  protocol?: number
  defaultWorkspaceId?: string
  device?: DeviceInfo
  workspaces?: WorkspaceInfo[]
  sessions?: SessionInfo[]
  archivedSessionIds?: string[]
  pinnedSessionIds?: string[]
  // False when DSH cannot confirm archived workspaces: lists are returned
  // unfiltered for that state instead of failing the whole refresh.
  archiveStateAvailable?: boolean
  error?: ApiError
}

export interface SessionListRow {
  key: string
  kind: string
  title: string
  depth: number
  sessionId: string
  workspaceId: string
  running: boolean
  updatedAt: number
  archived: boolean
  pinned: boolean
}

export interface SessionListGroup {
  key: string
  header: SessionListRow | null
  sessions: SessionListRow[]
}

export interface SessionActionResponse {
  ok?: boolean
  action?: string
  processedSessionIds?: string[]
  archivedSessionIds?: string[]
  pinnedSessionIds?: string[]
  error?: ApiError
}

export interface SessionRenameResponse {
  ok?: boolean
  sessionId?: string
  title?: string
  error?: ApiError
}

export interface SessionDeleteResponse {
  ok?: boolean
  deleted?: boolean
  sessionId?: string
  error?: ApiError
}

export interface WorkspaceRenameResponse {
  ok?: boolean
  workspaceId?: string
  title?: string
  error?: ApiError
}

export interface WorkspaceArchiveAllResponse {
  ok?: boolean
  workspaceId?: string
  newlyArchivedSessionIds?: string[]
  archivedSessionIds?: string[]
  error?: ApiError
}

export interface WorkspaceMutationResponse {
  ok?: boolean
  workspaceId?: string
  archived?: boolean
  deleted?: boolean
  ungroupedSessionIds?: string[]
  error?: ApiError
}

export interface WorkspaceCreateResponse {
  ok?: boolean
  created?: boolean
  workspaceId?: string
  title?: string
  path?: string
  error?: ApiError
}

export interface DeviceListResponse {
  ok?: boolean
  currentDeviceId?: string
  devices?: DeviceInfo[]
  error?: ApiError
}

export interface DeviceRevokeResponse {
  ok?: boolean
  revoked?: boolean
  error?: ApiError
}

export interface PreferenceEntry {
  available?: boolean
  value?: string | null
  revision?: number
  hasUserValue?: boolean
}

export interface PreferencesSettings {
  language?: PreferenceEntry
  appearance?: PreferenceEntry
}

export interface PreferencesResponse {
  ok?: boolean
  settings?: PreferencesSettings
  error?: ApiError
}

export interface PreferenceRevision {
  language?: number
  appearance?: number
}

export interface PreferenceUpdateRequest {
  language?: string | null
  appearance?: string
  expectedRevision?: PreferenceRevision
}

export interface SessionCreateResponse {
  ok?: boolean
  session?: SessionInfo
  error?: ApiError
}

export interface PromptResponse {
  ok?: boolean
  accepted?: boolean
  requestId?: string
  mode?: string
  error?: ApiError
}

export interface CancelResponse {
  ok?: boolean
  accepted?: boolean
  error?: ApiError
}

export interface PromptImage {
  mediaType: string
  data: string
  name?: string
}

export interface PendingImage {
  uri: string
  mediaType: string
  data: string
  name: string
}

export interface AttachmentInfo {
  attachmentId?: string
  mediaType?: string
  width?: number
  height?: number
  bytes?: number
  name?: string
}

// One normalized item from the gateway's durable timeline.
export interface StreamItem {
  id?: string
  kind?: string
  time?: number
  messageId?: string
  requestId?: string
  text?: string
  images?: AttachmentInfo[]
  callId?: string
  name?: string
  arguments?: string
  status?: string
  output?: string
  level?: string
  updatedAt?: number
}

export interface SnapshotSession {
  id?: string
  title?: string
  workspaceId?: string
  preset?: string
}

// One newline-delimited JSON frame from GET /v1/sessions/:id/stream.
export interface StreamFrame {
  type?: string
  protocol?: number
  session?: SnapshotSession
  cursor?: number
  running?: boolean
  items?: StreamItem[]
  item?: StreamItem
  channel?: string
  text?: string
  attemptId?: string
  title?: string
  message?: string
  code?: string
  reason?: string
}

// Presentation model used by the chat list. One object is one bubble or card.
export interface ChatViewItem {
  id: string
  kind: string
  text: string
  time: number
  local: boolean
  requestId: string
  // Set only for optimistic sends while DSH is running: 'queue' or 'steer'.
  localDelivery: string
  imageUris: string[]
  imageCount: number
  toolName: string
  toolStatus: string
  toolArguments: string
  toolOutput: string
  noticeLevel: string
}

// One locally held follow-up while DSH is running. Queue items never leave the
// device until they are sent; this keeps edit/delete/steer available.
export interface QueuedSend {
  id: string
  sessionId: string
  text: string
  images: PendingImage[]
}

// One row in the conversation list. Completed consecutive tool items collapse
// into a single process row; ordinary messages keep their original shape.
export interface ConversationDisplayItem {
  id: string
  renderKey: string
  kind: string
  message: ChatViewItem
  tools: ChatViewItem[]
  startTime: number
  endTime: number
}

export function toChatViewItem(item: StreamItem): ChatViewItem {
  const kind: string = item.kind ? item.kind : 'notice'
  const uris: string[] = []
  const count: number = item.images ? item.images.length : 0
  return {
    id: item.id ? item.id : 'item-' + Date.now(),
    kind: kind,
    text: item.text ? item.text : '',
    time: item.updatedAt ? item.updatedAt : (item.time ? item.time : 0),
    local: false,
    requestId: item.requestId ? item.requestId : '',
    localDelivery: '',
    imageUris: uris,
    imageCount: count,
    toolName: item.name ? item.name : '',
    toolStatus: item.status ? item.status : '',
    toolArguments: item.arguments ? item.arguments : '',
    toolOutput: item.output ? item.output : '',
    noticeLevel: item.level ? item.level : 'info'
  }
}

export function shortText(value: string, limit: number): string {
  if (value.length <= limit) {
    return value
  }
  return value.substring(0, limit) + '…'
}

export interface ModelChannelInfo {
  algorithm?: string
  publicKeySpki?: string
  fingerprint?: string
  challenge?: string
  expiresAt?: number
}

export interface ModelCredentialStatus {
  configured?: boolean
  writable?: boolean
  source?: string
  masked?: string
}

export interface ModelNativeCredential {
  ref?: string
  configured?: boolean
}

export interface ModelRetryBackoff {
  initialDelayMs?: number
  maxDelayMs?: number
  jitterRatio?: number
}

export interface ModelRetryPolicy {
  mode?: string
  maxRetries?: number
  retryableCodes?: string[]
  backoff?: ModelRetryBackoff
}

export interface ModelRetryDefaults {
  maxRetries?: number
  backoff?: ModelRetryBackoff
}

export interface ModelBadge {
  text?: string
  tone?: string
}

export interface ModelSettingModel {
  id?: string
  name?: string
  originalId?: string
  contextWindow?: number
  maxTokens?: number
  input?: string[]
  reasoningEfforts?: Record<string, string | null> | boolean | null
  hasReasoningEfforts?: boolean
  badge?: ModelBadge
}

export interface ModelSettingProvider {
  provider?: string
  displayName?: string
  settingsNs?: string
  settingsPath?: string[]
  adapter?: string
  active?: boolean
  configured?: boolean
  removable?: boolean
  editable?: boolean
  keySupported?: boolean
  nativeAuthOAuth?: boolean
  nativeAuthEnv?: string[]
  derivedApiKeyEnv?: string
  apiKeyEnv?: string
  credentialRef?: string
  credential?: ModelCredentialStatus | null
  nativeCredentials?: ModelNativeCredential[]
  isCustom?: boolean
  accountAvailable?: boolean
  defaultBaseURL?: string
  baseURL?: string
  api?: string
  retryPolicy?: ModelRetryPolicy | null
  retryPolicyExplicit?: boolean
  error?: string
  revision?: number
  models?: ModelSettingModel[]
  modelsExplicit?: boolean
  modelsSource?: string
  protocols?: string[]
  reasoningLevels?: string[]
  retryableCodes?: string[]
  retryDefaults?: ModelRetryDefaults
}

export interface ModelProviderOption {
  provider?: string
  displayName?: string
  defaultBaseURL?: string
  nativeAuth?: ModelNativeAuth | null
  error?: string
}

export interface ModelNativeAuth {
  oauth?: boolean
  env?: string[]
}

export interface ModelAuxiliarySlot {
  id?: string
  label?: string
  settingsNs?: string
  defaultModel?: string
  defaultEffort?: string
  notice?: string
}

export interface ModelAuxiliarySettings {
  available?: boolean
  writable?: boolean
  value?: string | ModelSelection
  revision?: number
  slots?: ModelAuxiliarySlot[]
}

export interface ModelSettingsResponse {
  ok?: boolean
  writable?: boolean
  error?: ApiError
  credentialError?: string
  channel?: ModelChannelInfo
  providers?: ModelSettingProvider[]
  availableProviders?: ModelProviderOption[]
  auxiliary?: ModelAuxiliarySettings
  catalog?: ModelCatalogInfo
  revisions?: Record<string, number>
  protocols?: string[]
  reasoningLevels?: string[]
  retryableCodes?: string[]
  retryDefaults?: ModelRetryDefaults
}

export interface ModelChannelResponse {
  ok?: boolean
  algorithm?: string
  publicKeySpki?: string
  fingerprint?: string
  challenge?: string
  expiresAt?: number
  error?: ApiError
}

export interface SecureEnvelope {
  algorithm: string
  wrappedKey: string
  iv: string
  ciphertext: string
}

export interface ModelApplyRequest {
  envelope?: SecureEnvelope
}

export interface ModelDiscoveredModel {
  id?: string
  name?: string
  contextWindow?: number
  maxTokens?: number
  input?: string[]
}

export interface ModelDiscoveryResponse {
  ok?: boolean
  models?: ModelDiscoveredModel[]
  error?: ApiError
}

export interface ModelEditDraft {
  originalId: string
  id: string
  name: string
  contextWindow: string
  maxTokens: string
  inputText: boolean
  inputImage: boolean
  reasoningEnabled: boolean
  reasoningWasExplicit: boolean
  reasoningOriginalFalse: boolean
  reasoningTouched: boolean
  reasoningLevels: string[]
  reasoningValues: string[]
  badgeText: string
  badgeTone: string
}

export interface ModelReasoningEditRow {
  level: string
  value: string
}

export interface ModelProviderProfileDraft {
  baseURL?: string
  displayName?: string
  api?: string
  models?: ModelSettingModel[] | null
  retryPolicy?: ModelRetryPolicy | null
}

export interface ModelCredentialSetPayload {
  action: string
  provider: string
  value: string
  expectedRevision: number
}

export interface ModelCredentialUnsetPayload {
  action: string
  provider: string
  expectedRevision: number
}

export interface ModelProviderSavePayload {
  action: string
  provider: string
  mode: string
  custom?: boolean
  profile: ModelProviderProfileDraft
  expectedRevision: number
}

export interface ModelProviderRemovePayload {
  action: string
  provider: string
  expectedRevision: number
}

export interface ModelAuxiliarySavePayload {
  action: string
  model: string | ModelSelection
  expectedRevision: number
}

export interface ModelDiscoverPayload {
  action: string
  provider?: string
  baseURL?: string
  api?: string
  apiKey?: string
}

export interface PluginBundleInfo {
  name: string
  experimental?: boolean
  title?: string
  description?: string
  version?: string
  enabled?: boolean
  official?: boolean
  installed?: boolean
  removable?: boolean
  availability?: string
  readOnlyReason?: string
  rowCount?: number
}

export interface PluginsResponse {
  ok?: boolean
  bundles?: PluginBundleInfo[]
  builtin?: PluginBuiltinInfo[]
  error?: ApiError
}

export interface PluginBuiltinInfo {
  id: string
  titleZh?: string
  titleEn?: string
}

export interface PluginBundleUpdateRequest {
  name: string
  enabled: boolean
}

export interface PluginBundleError {
  code?: string
  diagnostic?: string
}

export interface PluginBundleChange {
  changed?: boolean
  application?: string
  stage?: string
  target?: string
  enabled?: boolean | null
  restartReason?: string
  warnings?: string[]
  error?: PluginBundleError | null
}

export interface PluginBundleUpdateResponse {
  ok?: boolean
  result?: PluginBundleChange
  error?: ApiError
}

export interface SpeechPreparationInfo {
  phase?: string
  message?: string
  reason?: string
}

export interface SpeechProviderInfo {
  id?: string
  name?: string
  location?: string
  languages?: string[]
  preparation?: SpeechPreparationInfo
}

export interface SpeechSelectionInfo {
  mode?: string
  providerId?: string
  language?: string
}

export interface SpeechCatalogResponse {
  ok?: boolean
  providers?: SpeechProviderInfo[]
  selection?: SpeechSelectionInfo
  maxAudioBytes?: number
  maxDurationSeconds?: number
  error?: ApiError
}

export interface SpeechTranscribeRequest {
  audioBase64: string
  providerId?: string
  language?: string
}

export interface SpeechTranscriptInfo {
  text?: string
  audioSeconds?: number
  inferenceSeconds?: number
}

export interface SpeechTranscribeResponse {
  ok?: boolean
  transcript?: SpeechTranscriptInfo
  error?: ApiError
}

export interface ApprovalRequestInfo {
  id?: string
  sessionId?: string
  toolName?: string
  callId?: string
  reason?: string
  createdAt?: number
}

export interface ApprovalsResponse {
  ok?: boolean
  approvals?: ApprovalRequestInfo[]
  error?: ApiError
}

export interface ApprovalDecisionRequest {
  outcome: string
}

export interface ApprovalDecisionResponse {
  ok?: boolean
  id?: string
  outcome?: string
  error?: ApiError
}
