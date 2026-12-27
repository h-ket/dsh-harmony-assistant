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
  imageUris: string[]
  imageCount: number
  toolName: string
  toolStatus: string
  toolArguments: string
  toolOutput: string
  noticeLevel: string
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
