import { bundleManager, common } from '@kit.AbilityKit'
import { unifiedDataChannel, uniformTypeDescriptor } from '@kit.ArkData'
import { pasteboard } from '@kit.BasicServicesKit'
import { promptAction, window } from '@kit.ArkUI'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { i18n } from '@kit.LocalizationKit'
import { util } from '@kit.ArkTS'
import { http } from '@kit.NetworkKit'
import {
  BootstrapResponse,
  ChatViewItem,
  ConversationDisplayItem,
  AgentPresetOption,
  ApprovalRequestInfo,
  ConversationOptionsResponse,
  DeviceInfo,
  DirectoryEntry,
  DirectoryRoot,
  ModelAuxiliarySettings,
  ModelAuxiliarySavePayload,
  ModelCatalogInfo,
  ModelChannelInfo,
  ModelChannelResponse,
  ModelCredentialSetPayload,
  ModelCredentialStatus,
  ModelCredentialUnsetPayload,
  ModelDiscoveredModel,
  ModelDiscoverPayload,
  ModelDiscoveryResponse,
  ModelEditDraft,
  ModelCatalogModel,
  ModelProviderGroup,
  ModelProviderOption,
  ModelProviderProfileDraft,
  ModelProviderRemovePayload,
  ModelProviderSavePayload,
  ModelReasoningEditRow,
  ModelRetryBackoff,
  ModelReasoningEffort,
  ModelRetryDefaults,
  ModelRetryPolicy,
  ModelSelection,
  ModelSettingModel,
  ModelSettingProvider,
  ModelSettingsResponse,
  SecureEnvelope,
  PairResponse,
  PendingImage,
  PermissionOption,
  PluginBundleInfo,
  PluginBuiltinInfo,
  PluginBundleUpdateResponse,
  PreferenceEntry,
  PreferenceUpdateRequest,
  PreferencesResponse,
  PreferencesSettings,
  PromptImage,
  QueuedSend,
  SessionActionResponse,
  SessionCreateResponse,
  SessionInfo,
  SessionListGroup,
  SessionListRow,
  StreamFrame,
  StreamItem,
  WorkspaceInfo,
  shortText,
  toChatViewItem
} from '../model/Models'
import { GatewayClient, GatewayError, normalizeBaseUrl } from '../service/GatewayClient'
import { LocalStore } from '../service/LocalStore'
import { fingerprintSpki, sealModelPayload } from '../service/SecureChannel'
import {
  FONT_DEFAULT_LEVEL,
  FONT_SCALES,
  Palette,
  isPaletteDark,
  resolvePalette
} from '../ui/DesignSystem'
import {
  FOLDER_OPEN,
  PERMISSION_AUTO_REVIEW,
  PERMISSION_FULL_ACCESS,
  PERMISSION_NEUTRAL,
  PERMISSION_READ_ONLY,
  PERMISSION_WORKSPACE_WRITE,
  PRESET_NODES,
  PRESET_SWIRL
} from '../ui/DshGlyphs'
import {
  highlightCode,
  MdBlock,
  MdCodeToken,
  MdListItem,
  MdRow,
  MdSegment,
  parseMarkdown,
  parseMarkdownInline
} from '../ui/Markdown'
import {
  canonicalLocale,
  isSupportedLocale,
  localeName,
  translateExtra
} from '../ui/I18n'

const WIDE_LAYOUT_MIN_WIDTH: number = 840
const SIDEBAR_DEFAULT_WIDTH: number = 270
const SIDEBAR_MIN_WIDTH: number = SIDEBAR_DEFAULT_WIDTH
const SIDEBAR_MAX_WIDTH: number = 440
const SIDEBAR_FADE_HEIGHT: number = 18
const CHAT_MIN_WIDTH: number = 420
const PANE_RESIZER_WIDTH: number = 16
// Shared reading width for settings, sheets and composer content.
const CONTENT_MAX_WIDTH: number = 620
// Fallback device label before DSH reports a name; localized at display time.
const DEFAULT_DEVICE_NAME: string = 'HarmonyOS 设备'
const PI_AI_SETTINGS_NS: string = 'llm-pi-ai'

@Entry
@Component
struct Index {
  @State booting: boolean = true
  @State serverUrl: string = ''
  @State pairCode: string = ''
  @State hasToken: boolean = false
  @State online: boolean = false
  @State archiveStateAvailable: boolean = true
  @State deviceName: string = ''
  @State loading: boolean = false
  @State refreshing: boolean = false
  @State setupError: string = ''
  @State errorBanner: string = ''
  @State workspaces: WorkspaceInfo[] = []
  @State sessions: SessionInfo[] = []
  @State defaultWorkspaceId: string = ''
  @State currentPage: string = 'home'
  @State activeSessionId: string = ''
  @State activeSessionTitle: string = ''
  @State activeWorkspaceId: string = ''
  @State messages: ChatViewItem[] = []
  @State liveText: string = ''
  @State liveReasoning: string = ''
  @State showReasoning: boolean = false
  @State running: boolean = false
  @State inputText: string = ''
  @State pendingImages: PendingImage[] = []
  @State queuedSends: QueuedSend[] = []
  @State editingQueueId: string = ''
  @State queueEditText: string = ''
  @State queueBusyId: string = ''
  @State showScrollToBottom: boolean = false
  @State showSettings: boolean = false
  @State settingsPage: string = 'main'
  @State showLanguagePicker: boolean = false
  @State pendingLanguage: string = 'system'
  @State showAppearanceMenu: boolean = false
  @State languageMode: string = 'system'
  @State appearanceMode: string = 'system'
  @State languageShared: boolean = false
  @State appearanceShared: boolean = false
  @State preferencesError: string = ''
  @State preferencesSaving: boolean = false
  @State fontLevel: number = FONT_DEFAULT_LEVEL
  @State followSystem: boolean = true
  @State systemLanguage: string = 'en'
  @State systemDark: boolean = false
  @State searchQuery: string = ''
  @State searching: boolean = false
  @State editMode: boolean = false
  @State editVisual: boolean = false
  @State selectedSessionIds: string[] = []
  @State selectionBusy: boolean = false
  @State draggingRowKey: string = ''
  @State rowMenuKey: string = ''
  @State rowMenuAbove: boolean = false
  @State rowMenuKind: string = ''
  @State rowMenuTargetId: string = ''
  @State rowActionBusy: boolean = false
  @State renameKind: string = ''
  @State renameTargetId: string = ''
  @State renameDraft: string = ''
  @State renameError: string = ''
  @State renameBusy: boolean = false
  @State confirmKind: string = ''
  @State confirmTargetId: string = ''
  @State confirmTargetTitle: string = ''
  @State confirmBusy: boolean = false
  @State confirmError: string = ''
  @State copiedCodeId: string = ''
  @State sessionGroupMode: string = 'workspace'
  @State sessionSortMode: string = 'updated'
  @State sessionFilterMode: string = 'hideArchived'
  @State collapsedWorkspaceKeys: string[] = []
  @State manualSessionOrder: string[] = []
  @State manualWorkspaceOrder: string[] = []
  @State workspaceDragSourceId: string = ''
  @State workspaceDropTargetId: string = ''
  @State archivedSessionIds: string[] = []
  @State pinnedSessionIds: string[] = []
  @State expandedTraceIds: string[] = []
  @State showViewOptions: boolean = false
  @State isWide: boolean = false
  @State showSidebar: boolean = true
  @State sessionRowHeight: number = 48
  @State viewportWidth: number = 0
  @State sidebarWidth: number = SIDEBAR_DEFAULT_WIDTH
  @State resizingPane: boolean = false
  @State devices: DeviceInfo[] = []
  @State currentDeviceId: string = ''
  @State devicesLoading: boolean = false
  @State devicesError: string = ''
  @State pendingRevokeDeviceId: string = ''
  @State pendingRevokeName: string = ''
  @State showRevokeConfirm: boolean = false
  @State showAddWorkspace: boolean = false
  @State workspacePathDraft: string = ''
  @State workspaceTitleDraft: string = ''
  @State workspaceAddError: string = ''
  @State workspaceAddBusy: boolean = false
  @State conversationOptions: ConversationOptionsResponse = {}
  @State conversationOptionsLoaded: boolean = false
  @State conversationOptionsLoading: boolean = false
  @State conversationOptionsError: string = ''
  @State newChatWorkspaceId: string = ''
  @State newChatPresetId: string = ''
  @State newChatPermission: string = ''
  @State newChatModelProvider: string = ''
  @State newChatModelId: string = ''
  @State newChatReasoningEffort: string = ''
  @State chatOptionPopupVisible: boolean = false
  @State chatOptionPopupKind: string = ''
  @State chatOptionPopupPage: string = 'main'
  @State chatOptionBusy: boolean = false
  @State chatOptionError: string = ''
  @State defaultWorkspaceChoice: string = ''
  @State defaultPresetChoice: string = ''
  @State defaultPermissionChoice: string = ''
  @State defaultModelProvider: string = ''
  @State defaultModelId: string = ''
  @State defaultModelEffort: string = ''
  @State settingsDefaultsPage: string = 'main'
  @State settingsDefaultsError: string = ''
  @State settingsDefaultsBusy: boolean = false
  @State settingsModelDraftProvider: string = ''
  @State settingsModelDraftId: string = ''
  @State settingsModelDraftName: string = ''
  @State settingsModelDraftEffort: string = ''
  @State settingsModelPopupVisible: boolean = false
  @State settingsModelPopupPage: string = 'main'
  @State auxModelPopupVisible: boolean = false
  @State pluginBundles: PluginBundleInfo[] = []
  @State pluginBuiltins: PluginBuiltinInfo[] = []
  @State pluginsLoading: boolean = false
  @State pluginsLoaded: boolean = false
  @State pluginsError: string = ''
  @State pluginToggleBusy: string = ''
  @State pendingApprovals: ApprovalRequestInfo[] = []
  @State approvalBusyId: string = ''
  @State approvalErrorId: string = ''
  @State approvalError: string = ''
  @State settingsChoicePopupVisible: boolean = false
  @State settingsChoicePopupKind: string = ''
  @State sidebarDragNonce: number = 0
  @State editingWorkspaceId: string = ''
  @State editingWorkspaceTitleDraft: string = ''
  @State editingWorkspacePaths: string[] = []
  @State editingWorkspaceNewPath: string = ''
  @State editingWorkspaceIsDefault: boolean = false
  @State editingWorkspaceError: string = ''
  @State editingWorkspaceBusy: boolean = false
  @State showFolderBrowser: boolean = false
  @State folderBrowserTarget: string = ''
  @State folderBrowserPath: string = ''
  @State folderBrowserEditingPath: boolean = false
  @State folderBrowserPathDraft: string = ''
  @State folderBrowserParent: string = ''
  @State folderBrowserRoots: DirectoryRoot[] = []
  @State folderBrowserEntries: DirectoryEntry[] = []
  @State folderBrowserError: string = ''
  @State folderBrowserLoading: boolean = false
  @State folderBrowserTotal: number = 0
  @State folderBrowserTruncated: boolean = false
  @State launcherIconStyle: string = 'light'
  @State launcherIconBusy: boolean = false
  @State launcherIconError: string = ''
  @State modelsLoaded: boolean = false
  @State modelsLoading: boolean = false
  @State modelsBusy: boolean = false
  @State modelsError: string = ''
  @State modelsWritable: boolean = false
  @State modelProviders: ModelSettingProvider[] = []
  @State modelAvailableProviders: ModelProviderOption[] = []
  @State modelAuxiliary: ModelAuxiliarySettings = {}
  @State modelCatalog: ModelCatalogInfo = {}
  @State modelProtocols: string[] = []
  @State modelReasoningLevels: string[] = []
  @State modelRetryableCodes: string[] = []
  @State modelRetryDefaults: ModelRetryDefaults = {}
  @State modelRevisions: Record<string, number> = {}
  @State modelSecurityError: string = ''
  @State modelActionMessage: string = ''
  @State modelActionError: string = ''
  @State modelEditingProvider: string = ''
  @State modelEditBaseURL: string = ''
  @State modelEditDisplayName: string = ''
  @State modelEditApi: string = ''
  @State modelEditModels: ModelEditDraft[] = []
  @State modelModelsDirty: boolean = false
  @State modelModelsReset: boolean = false
  @State modelKeyEditing: boolean = false
  @State modelKeyDraft: string = ''
  @State modelKeyVisible: boolean = false
  @State modelConfirmClearKey: boolean = false
  @State modelConfirmRemoveProvider: boolean = false
  @State modelEditError: string = ''
  @State modelRetryMode: string = 'inherit'
  @State modelRetryMaxRetries: string = ''
  @State modelRetryInitialDelay: string = ''
  @State modelRetryMaxDelay: string = ''
  @State modelRetryJitter: string = ''
  @State modelRetryCodes: string[] = []
  @State modelRetryCustomCodes: string = ''
  @State modelRetryDirty: boolean = false
  @State modelRetryError: string = ''
  @State modelFormContext: string = 'provider'
  @State modelFormIndex: number = -1
  @State modelFormOriginalId: string = ''
  @State modelFormId: string = ''
  @State modelFormName: string = ''
  @State modelFormContextWindow: string = ''
  @State modelFormMaxTokens: string = ''
  @State modelFormInputText: boolean = false
  @State modelFormInputImage: boolean = false
  @State modelFormReasoningEnabled: boolean = false
  @State modelFormReasoningTouched: boolean = false
  @State modelFormReasoningWasExplicit: boolean = false
  @State modelFormReasoningOriginalFalse: boolean = false
  @State modelFormReasoningRows: ModelReasoningEditRow[] = []
  @State modelFormBadgeText: string = ''
  @State modelFormBadgeTone: string = ''
  @State modelFormError: string = ''
  @State modelAddMode: string = 'third-party'
  @State modelAddSearch: string = ''
  @State modelAddSelectedProvider: string = ''
  @State modelAddDisplayName: string = ''
  @State modelAddApi: string = 'openai-completions'
  @State modelAddBaseURL: string = ''
  @State modelAddKey: string = ''
  @State modelAddKeyVisible: boolean = false
  @State modelAddModels: ModelEditDraft[] = []
  @State modelAddError: string = ''
  @State modelDiscoveryLoading: boolean = false
  @State modelDiscoveryModels: ModelDiscoveredModel[] = []
  @State modelDiscoverySelected: string[] = []
  @State modelDiscoveryAttempted: boolean = false
  @State modelAuxPendingProvider: string = ''
  @State modelAuxPendingModel: string = ''
  @State modelAuxPendingEfforts: ModelReasoningEffort[] = []
  @State modelAuxSaving: boolean = false

  private store: LocalStore = new LocalStore()
  private client: GatewayClient | null = null
  private streamRequest: http.HttpRequest | null = null
  private streamSessionId: string = ''
  private streamGeneration: number = 0
  private streamBytes: number[] = []
  private reconnectTimer: number = -1
  private liveAttemptId: string = ''
  private localRequestImages: Map<string, PendingImage[]> = new Map<string, PendingImage[]>()
  private streamDecoder: util.TextDecoder = util.TextDecoder.create('utf-8')
  private scroller: Scroller = new Scroller()
  private sidebarListTop: number = 0
  private sidebarListBottom: number = 0
  private workspaceDragEndAt: number = 0
  private glyphCache: Map<string, string> = new Map<string, string>()
  private rowMenuTops: Map<string, number> = new Map<string, number>()
  private dotClickKey: string = ''
  private pressTimer: number = -1
  private pressKey: string = ''
  private pressRow: SessionListRow | null = null
  private pressX: number = 0
  private pressY: number = 0
  private longPressOpenedKey: string = ''
  private longPressClearTimer: number = -1
  private editVisualTimer: number = -1
  private copyResetTimer: number = -1
  private chatOptionPendingPage: string = ''
  private chatOptionAnchorTapKind: string = ''
  private appearanceAnchorTapWhileOpen: boolean = false
  private settingsChoiceAnchorTapKind: string = ''
  private languageRevision: number = 0
  private appearanceRevision: number = 0
  private legacyLanguage: string = 'system'
  private legacyAppearance: string = 'system'
  private folderBrowserRequestId: number = 0
  private paneDragStartWidth: number = SIDEBAR_DEFAULT_WIDTH
  private modelPinFingerprint: string = ''
  private modelPinPublicKey: string = ''
  private modelPinLoaded: boolean = false
  private approvalPollTimer: number = -1
  private approvalPolling: boolean = false

  aboutToAppear(): void {
    this.refreshSystemPreferences()
    this.initialize()
  }

  onPageShow(): void {
    this.refreshSystemPreferences()
    if (this.client !== null && this.hasToken && !this.booting) {
      this.refreshPreferences()
      this.startApprovalPolling()
      this.pollApprovals()
    }
  }

  aboutToDisappear(): void {
    this.stopStream()
    this.stopApprovalPolling()
    this.clearLongPressTimerOnly()
    if (this.editVisualTimer >= 0) {
      clearTimeout(this.editVisualTimer)
      this.editVisualTimer = -1
    }
    if (this.longPressClearTimer >= 0) {
      clearTimeout(this.longPressClearTimer)
      this.longPressClearTimer = -1
    }
    if (this.copyResetTimer >= 0) {
      clearTimeout(this.copyResetTimer)
      this.copyResetTimer = -1
    }
  }

  private refreshSystemPreferences(): void {
    try {
      const language: string = i18n.System.getSystemLanguage().toLowerCase()
      const canonical: string = canonicalLocale(language)
      this.systemLanguage = canonical.length > 0 ? canonical : 'en'
    } catch (e) {
    }
    try {
      const context = getContext(this) as common.UIAbilityContext
      this.systemDark = context.resourceManager.getConfigurationSync().colorMode === 0
    } catch (e) {
    }
  }

  private resolvedLanguage(): string {
    if (this.languageMode === 'system') {
      return this.systemLanguage
    }
    return isSupportedLocale(this.languageMode) ? canonicalLocale(this.languageMode) : 'en'
  }

  private t(zh: string, en: string): string {
    const language: string = this.resolvedLanguage()
    if (language === 'zh') {
      return zh
    }
    if (language === 'en') {
      return en
    }
    return translateExtra(language, en)
  }

  private localizedNotice(text: string): string {
    const language: string = this.resolvedLanguage()
    if (language === 'zh') {
      return text
    }
    if (text.startsWith('本轮已结束（') && text.endsWith('）')) {
      return this.noticeTemplate('Run ended ({value})').replace('{value}', text.substring(6, text.length - 1))
    }
    if (text.startsWith('审批已处理：')) {
      return this.noticeTemplate('Approval handled: {value}').replace('{value}',
        this.approvalOutcomeText(text.substring(6)))
    }
    return text
  }

  private approvalOutcomeText(value: string): string {
    if (value === '已允许') return 'Allowed'
    if (value === '已拒绝') return 'Rejected'
    if (value === '已取消') return 'Cancelled'
    if (value === '不可用') return 'Unavailable'
    return value
  }

  private noticeTemplate(english: string): string {
    const language: string = this.resolvedLanguage()
    if (language === 'en') {
      return english
    }
    return translateExtra(language, english)
  }

  private pal(): Palette {
    return resolvePalette(this.appearanceMode, this.systemDark)
  }

  private dark(): boolean {
    return isPaletteDark(this.appearanceMode, this.systemDark)
  }

  private emptyChatArtwork(): Resource {
    if (this.dark()) {
      return $r('app.media.dsha_image_chat_dark')
    }
    return $r('app.media.dsha_image_chat_light')
  }

  private emptyChatArtworkOpacity(): number {
    return this.dark() ? 0.55 : 0.82
  }

  private currentSidebarWidth(): number {
    return this.clampSidebarWidth(this.sidebarWidth)
  }

  private clampSidebarWidth(width: number): number {
    if (!Number.isFinite(width)) {
      return SIDEBAR_DEFAULT_WIDTH
    }
    const viewport: number = this.viewportWidth > 0 ? this.viewportWidth : WIDE_LAYOUT_MIN_WIDTH
    const fitMax: number = viewport - CHAT_MIN_WIDTH - PANE_RESIZER_WIDTH
    const upper: number = Math.max(SIDEBAR_MIN_WIDTH, Math.min(SIDEBAR_MAX_WIDTH, fitMax))
    return Math.max(SIDEBAR_MIN_WIDTH, Math.min(upper, width))
  }

  private beginPaneResize(): void {
    this.paneDragStartWidth = this.currentSidebarWidth()
    this.resizingPane = true
  }

  private updatePaneResize(offsetX: number): void {
    if (!this.resizingPane) {
      return
    }
    this.sidebarWidth = this.clampSidebarWidth(this.paneDragStartWidth + offsetX)
  }

  private finishPaneResize(): void {
    if (!this.resizingPane) {
      return
    }
    this.sidebarWidth = Math.round(this.clampSidebarWidth(this.sidebarWidth))
    this.resizingPane = false
    this.savePreference('sidebarWidth', this.sidebarWidth.toString())
  }

  private cancelPaneResize(): void {
    if (!this.resizingPane) {
      return
    }
    this.sidebarWidth = this.paneDragStartWidth
    this.resizingPane = false
  }

  // Resolve the device IANA time zone for prompt display; empty means "let the
  // gateway use its configured default" instead of assuming a fixed zone.
  private deviceTimeZone(): string {
    try {
      const zone: string = Intl.DateTimeFormat().resolvedOptions().timeZone
      return typeof zone === 'string' ? zone : ''
    } catch (e) {
      return ''
    }
  }

  private fs(size: number): string {
    const scale: number = this.followSystem ? 1 : FONT_SCALES[this.fontLevel]
    const value: string = (size * scale).toFixed(1)
    return this.followSystem ? value + 'fp' : value + 'vp'
  }

  private scaled(size: number): number {
    return this.followSystem ? size : size * FONT_SCALES[this.fontLevel]
  }

  private async savePreference(key: string, value: string): Promise<void> {
    try {
      await this.store.setString(key, value)
    } catch (e) {
    }
  }

  private applyWindowAppearance(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext
      window.getLastWindow(context).then((win: window.Window) => {
        const foreground: string = this.dark() ? '#FFFFFF' : '#17171A'
        win.setWindowSystemBarProperties({
          statusBarColor: this.pal().chatBg,
          navigationBarColor: this.pal().chatBg,
          statusBarContentColor: foreground,
          navigationBarContentColor: foreground
        })
      }).catch(() => {
      })
    } catch (e) {
    }
  }

  private applyLanguageEntry(entry: PreferenceEntry | undefined): void {
    if (entry === undefined || entry.available !== true) {
      this.languageShared = false
      return
    }
    this.languageShared = true
    this.languageRevision = entry.revision !== undefined ? entry.revision : 0
    const value: string | null = entry.value !== undefined ? entry.value : null
    this.languageMode = value !== null && value.length > 0 ? value : 'system'
  }

  private applyAppearanceEntry(entry: PreferenceEntry | undefined): void {
    if (entry === undefined || entry.available !== true) {
      this.appearanceShared = false
      return
    }
    this.appearanceShared = true
    this.appearanceRevision = entry.revision !== undefined ? entry.revision : 0
    const value: string | null = entry.value !== undefined ? entry.value : null
    if (value === 'light' || value === 'dark' || value === 'system') {
      this.appearanceMode = value
    } else {
      this.appearanceMode = 'system'
    }
  }

  private applyPreferencesSnapshot(settings: PreferencesSettings | undefined): void {
    if (settings === undefined) {
      this.languageShared = false
      this.appearanceShared = false
      return
    }
    this.applyLanguageEntry(settings.language)
    this.applyAppearanceEntry(settings.appearance)
    this.refreshSystemPreferences()
    this.applyWindowAppearance()
  }

  private async refreshPreferences(): Promise<void> {
    const client: GatewayClient | null = this.client
    if (client === null || this.preferencesSaving) {
      return
    }
    this.preferencesSaving = true
    try {
      const response: PreferencesResponse = await client.getPreferences()
      const settings: PreferencesSettings | undefined =
        await this.migrateLegacyPreferences(client, response.settings)
      this.applyPreferencesSnapshot(settings)
      this.preferencesError = ''
    } catch (e) {
      this.preferencesError = this.t('无法读取 DSH 共享设置：', 'Could not load shared DSH settings: ') +
        (e as Error).message
    } finally {
      this.preferencesSaving = false
    }
  }

  private async migrateLegacyPreferences(client: GatewayClient,
    current: PreferencesSettings | undefined): Promise<PreferencesSettings | undefined> {
    if (current === undefined) {
      return undefined
    }
    let settings: PreferencesSettings = current
    const languageEntry: PreferenceEntry | undefined = settings.language
    const languageMigrated: boolean =
      (await this.store.getString('languagePreferenceMigrated', '0')) === '1'
    if (!languageMigrated && languageEntry !== undefined && languageEntry.available === true) {
      if (languageEntry.hasUserValue !== true && this.legacyLanguage !== 'system' &&
        isSupportedLocale(this.legacyLanguage)) {
        const request: PreferenceUpdateRequest = {
          language: canonicalLocale(this.legacyLanguage),
          expectedRevision: {
            language: languageEntry.revision !== undefined ? languageEntry.revision : 0
          }
        }
        const result: PreferencesResponse = await client.updatePreferences(request)
        if (result.settings !== undefined) {
          settings = result.settings
        }
      }
      await this.store.setString('languagePreferenceMigrated', '1')
      await this.store.deleteKey('languageMode')
      this.legacyLanguage = 'system'
    }

    const appearanceEntry: PreferenceEntry | undefined = settings.appearance
    const appearanceMigrated: boolean =
      (await this.store.getString('appearancePreferenceMigrated', '0')) === '1'
    if (!appearanceMigrated && appearanceEntry !== undefined && appearanceEntry.available === true) {
      if (appearanceEntry.hasUserValue !== true && this.legacyAppearance !== 'system') {
        const request: PreferenceUpdateRequest = {
          appearance: this.legacyAppearance,
          expectedRevision: {
            appearance: appearanceEntry.revision !== undefined ? appearanceEntry.revision : 0
          }
        }
        const result: PreferencesResponse = await client.updatePreferences(request)
        if (result.settings !== undefined) {
          settings = result.settings
        }
      }
      await this.store.setString('appearancePreferenceMigrated', '1')
      await this.store.deleteKey('appearanceMode')
      this.legacyAppearance = 'system'
    }
    return settings
  }

  private async selectLanguage(mode: string): Promise<void> {
    if (this.preferencesSaving) {
      return
    }
    if (!this.languageShared) {
      this.languageMode = mode
      this.showLanguagePicker = false
      await this.savePreference('languageMode', mode)
      return
    }
    if (mode === this.languageMode) {
      this.showLanguagePicker = false
      return
    }
    const client: GatewayClient | null = this.client
    if (client === null) {
      return
    }
    this.preferencesSaving = true
    try {
      const request: PreferenceUpdateRequest = {
        language: mode === 'system' ? null : mode,
        expectedRevision: { language: this.languageRevision }
      }
      const response: PreferencesResponse = await client.updatePreferences(request)
      this.applyLanguageEntry(response.settings !== undefined ? response.settings.language : undefined)
      this.preferencesError = ''
      this.showLanguagePicker = false
    } catch (e) {
      this.preferencesError = this.t('无法保存 DSH 设置：', 'Could not save DSH settings: ') +
        (e as Error).message
    } finally {
      this.preferencesSaving = false
    }
  }

  private async selectAppearance(mode: string): Promise<void> {
    if (this.preferencesSaving) {
      return
    }
    if (!this.appearanceShared) {
      if (mode === 'system') {
        this.refreshSystemPreferences()
      }
      this.appearanceMode = mode
      this.showAppearanceMenu = false
      await this.savePreference('appearanceMode', mode)
      this.applyWindowAppearance()
      return
    }
    if (mode === this.appearanceMode) {
      this.showAppearanceMenu = false
      return
    }
    const client: GatewayClient | null = this.client
    if (client === null) {
      return
    }
    this.preferencesSaving = true
    try {
      const request: PreferenceUpdateRequest = {
        appearance: mode,
        expectedRevision: { appearance: this.appearanceRevision }
      }
      const response: PreferencesResponse = await client.updatePreferences(request)
      this.applyAppearanceEntry(response.settings !== undefined ? response.settings.appearance : undefined)
      this.refreshSystemPreferences()
      this.preferencesError = ''
      this.showAppearanceMenu = false
      this.applyWindowAppearance()
    } catch (e) {
      this.preferencesError = this.t('无法保存 DSH 设置：', 'Could not save DSH settings: ') +
        (e as Error).message
      this.showAppearanceMenu = false
      promptAction.showToast({ message: this.preferencesError, duration: 2200 })
    } finally {
      this.preferencesSaving = false
    }
  }

  private async updateFollowSystem(enabled: boolean): Promise<void> {
    this.followSystem = enabled
    if (enabled) {
      this.fontLevel = FONT_DEFAULT_LEVEL
    }
    await this.savePreference('followSystem', enabled ? '1' : '0')
    await this.savePreference('fontLevel', this.fontLevel.toString())
  }

  private async updateFontLevel(value: number): Promise<void> {
    let level: number = Math.round(value)
    if (level < 0) {
      level = 0
    }
    if (level >= FONT_SCALES.length) {
      level = FONT_SCALES.length - 1
    }
    this.fontLevel = level
    this.followSystem = false
    await this.savePreference('fontLevel', level.toString())
    await this.savePreference('followSystem', '0')
  }

  private openSettings(): void {
    if (this.searching || this.editMode) {
      this.resetSidebarModes()
    }
    this.showSettings = true
    this.settingsPage = 'main'
    this.settingsDefaultsPage = 'main'
    this.settingsDefaultsError = ''
    this.showAppearanceMenu = false
    this.showLanguagePicker = false
    this.refreshDevices()
    this.refreshPreferences()
  }

  private closeSettings(): void {
    this.showSettings = false
    this.settingsPage = 'main'
    this.settingsDefaultsPage = 'main'
    this.settingsDefaultsError = ''
    this.showAppearanceMenu = false
    this.showLanguagePicker = false
    this.showRevokeConfirm = false
    this.modelEditingProvider = ''
    this.modelConfirmClearKey = false
    this.modelConfirmRemoveProvider = false
    this.modelKeyDraft = ''
    this.modelKeyVisible = false
    this.modelSecurityError = ''
    this.modelActionMessage = ''
    this.modelActionError = ''
    this.modelAddKey = ''
    this.modelAddKeyVisible = false
  }

  private openPluginsPage(): void {
    this.showAppearanceMenu = false
    this.settingsPage = 'plugins'
    this.pluginsError = ''
    this.loadPlugins()
  }

  private async loadPlugins(): Promise<void> {
    if (this.client === null || this.pluginsLoading) {
      return
    }
    this.pluginsLoading = true
    this.pluginsError = ''
    try {
      const response = await this.client.listPlugins()
      this.pluginBundles = response.bundles !== undefined ? response.bundles : []
      this.pluginBuiltins = response.builtin !== undefined ? response.builtin : []
      this.pluginsLoaded = true
    } catch (e) {
      this.pluginsError = this.t('无法读取插件列表：', 'Could not load plugins: ') +
        this.gatewayErrorMessage(e as Error)
    } finally {
      this.pluginsLoading = false
    }
  }

  private pluginBundlesByOfficial(official: boolean): PluginBundleInfo[] {
    const result: PluginBundleInfo[] = []
    for (let i: number = 0; i < this.pluginBundles.length; i++) {
      const bundle: PluginBundleInfo = this.pluginBundles[i]
      const isOfficial: boolean = bundle.official === true
      if (isOfficial !== official) {
        continue
      }
      result.push(bundle)
    }
    return result
  }

  private pluginBuiltinTitle(item: PluginBuiltinInfo): string {
    const language: string = this.resolvedLanguage()
    if (language === 'zh') {
      return item.titleZh !== undefined ? item.titleZh : item.id
    }
    return item.titleEn !== undefined ? item.titleEn : (item.titleZh !== undefined ? item.titleZh : item.id)
  }

  private pluginBundleTitle(bundle: PluginBundleInfo): string {
    if (bundle.title !== undefined && bundle.title.length > 0) {
      return bundle.title
    }
    return bundle.name
  }

  private pluginBundleSubtitle(bundle: PluginBundleInfo): string {
    const parts: string[] = []
    if (bundle.description !== undefined && bundle.description.length > 0) {
      parts.push(bundle.description)
    } else if (bundle.name.length > 0) {
      parts.push(bundle.name)
    }
    if (bundle.version !== undefined && bundle.version.length > 0) {
      parts.push(bundle.version)
    }
    if (bundle.rowCount !== undefined && bundle.rowCount > 1) {
      parts.push(bundle.rowCount + this.t(' 个插件', ' plugins'))
    }
    return parts.join(' · ')
  }

  private onPluginBundleToggle(bundle: PluginBundleInfo, enabled: boolean): void {
    if (this.pluginToggleBusy.length > 0 || this.client === null) {
      return
    }
    if (enabled) {
      this.applyPluginBundleEnabled(bundle, true)
      return
    }
    AlertDialog.show({
      title: this.t('停用插件？', 'Disable plugin?'),
      message: this.t('停用后相关功能将立即不可用，可随时重新启用。',
        'Its features will stop working immediately until you enable it again.'),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: this.t('取消', 'Cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: this.t('停用', 'Disable'),
        action: () => {
          this.applyPluginBundleEnabled(bundle, false)
        }
      }
    })
  }

  private async applyPluginBundleEnabled(bundle: PluginBundleInfo, enabled: boolean): Promise<void> {
    if (this.pluginToggleBusy.length > 0 || this.client === null) {
      return
    }
    this.pluginToggleBusy = bundle.name
    this.pluginsError = ''
    try {
      const response: PluginBundleUpdateResponse = await this.client.setPluginBundleEnabled(bundle.name, enabled)
      const result = response.result
      if (result !== undefined && result !== null && result.error !== undefined && result.error !== null) {
        this.pluginsError = this.t('切换失败：', 'Could not switch: ') +
          (result.error.diagnostic !== undefined && result.error.diagnostic.length > 0
            ? result.error.diagnostic : (result.error.code !== undefined ? result.error.code : ''))
      } else if (result !== undefined && result !== null && result.application === 'restart-required') {
        promptAction.showToast({
          message: this.t('已保存，需要重启 DSH 生效', 'Saved; restart DSH to apply'),
          duration: 2200
        })
      } else if (result !== undefined && result !== null && result.application === 'failed') {
        this.pluginsError = this.t('切换失败：', 'Could not switch: ') + bundle.name
      } else {
        promptAction.showToast({ message: this.t('已更新', 'Updated'), duration: 1500 })
      }
    } catch (e) {
      this.pluginsError = this.t('切换失败：', 'Could not switch: ') + this.gatewayErrorMessage(e as Error)
    } finally {
      this.pluginToggleBusy = ''
    }
    await this.loadPlugins()
  }

  private startApprovalPolling(): void {
    if (this.approvalPollTimer >= 0) {
      return
    }
    this.approvalPollTimer = setInterval(() => {
      this.pollApprovals()
    }, 1500)
  }

  private stopApprovalPolling(): void {
    if (this.approvalPollTimer >= 0) {
      clearInterval(this.approvalPollTimer)
      this.approvalPollTimer = -1
    }
  }

  private async pollApprovals(): Promise<void> {
    if (this.approvalPolling || this.client === null || !this.hasToken) {
      return
    }
    this.approvalPolling = true
    try {
      const response = await this.client.listApprovals()
      const approvals: ApprovalRequestInfo[] = response.approvals !== undefined ? response.approvals : []
      let addedForActiveSession: boolean = false
      for (let i: number = 0; i < approvals.length; i++) {
        const item: ApprovalRequestInfo = approvals[i]
        if (item.sessionId !== this.activeSessionId) {
          continue
        }
        const id: string = item.id !== undefined ? item.id : ''
        if (id.length === 0) {
          continue
        }
        let known: boolean = false
        for (let j: number = 0; j < this.pendingApprovals.length; j++) {
          if (this.pendingApprovals[j].id === id) {
            known = true
            break
          }
        }
        if (!known) {
          addedForActiveSession = true
          break
        }
      }
      this.pendingApprovals = approvals
      if (addedForActiveSession) {
        this.scrollToBottom(true)
      }
    } catch (e) {
      // Keep the last known requests; a transient network error must not drop
      // a pending approval from this device.
    } finally {
      this.approvalPolling = false
    }
  }

  private async decideApproval(id: string, outcome: string): Promise<void> {
    if (this.approvalBusyId.length > 0 || this.client === null || id.length === 0) {
      return
    }
    this.approvalBusyId = id
    this.approvalErrorId = ''
    this.approvalError = ''
    let remove: boolean = false
    try {
      await this.client.decideApproval(id, outcome)
      remove = true
    } catch (e) {
      const error: Error = e as Error
      if (error instanceof GatewayError && error.code === 'approvals/not-found') {
        // Another device resolved it first; just drop the card.
        remove = true
      } else {
        this.approvalErrorId = id
        this.approvalError = this.t('无法提交审批结果：', 'Could not submit approval: ') +
          this.gatewayErrorMessage(error)
      }
    } finally {
      this.approvalBusyId = ''
    }
    if (remove) {
      const remaining: ApprovalRequestInfo[] = []
      for (let i: number = 0; i < this.pendingApprovals.length; i++) {
        if (this.pendingApprovals[i].id !== id) {
          remaining.push(this.pendingApprovals[i])
        }
      }
      this.pendingApprovals = remaining
    }
    await this.pollApprovals()
  }

  private approvalId(approval: ApprovalRequestInfo): string {
    return approval.id !== undefined ? approval.id : ''
  }

  private approvalTool(approval: ApprovalRequestInfo): string {
    const toolName: string | undefined = approval.toolName
    return toolName !== undefined && toolName.length > 0 ? toolName : this.t('工具调用', 'Tool call')
  }

  private approvalReason(approval: ApprovalRequestInfo): string {
    const reason: string | undefined = approval.reason
    return reason !== undefined ? reason : ''
  }

  private activeApprovals(): ApprovalRequestInfo[] {
    const result: ApprovalRequestInfo[] = []
    if (this.activeSessionId.length === 0) {
      return result
    }
    for (let i: number = 0; i < this.pendingApprovals.length; i++) {
      if (this.pendingApprovals[i].sessionId === this.activeSessionId) {
        result.push(this.pendingApprovals[i])
      }
    }
    return result
  }

  private async openModelsPage(): Promise<void> {
    this.settingsPage = 'models'
    this.modelEditingProvider = ''
    this.modelActionMessage = ''
    this.modelActionError = ''
    this.modelSecurityError = ''
    await this.refreshModels(true)
  }

  private async refreshModels(force: boolean): Promise<void> {
    const client: GatewayClient | null = this.client
    if (client === null || this.modelsLoading) {
      return
    }
    if (this.modelsLoaded && !force) {
      return
    }
    this.modelsLoading = true
    this.modelsError = ''
    try {
      const response: ModelSettingsResponse = await client.modelSettings()
      if (response.ok !== true) {
        this.modelsError = this.t('无法读取模型设置。', 'Could not read the model settings.')
      } else if (!await this.applyModelSnapshot(response)) {
        this.modelsError = this.t('模型设置响应无效。', 'The model settings response was invalid.')
      }
    } catch (e) {
      this.modelsError = this.t('无法读取模型设置：', 'Could not read the model settings: ') +
        (e as Error).message
    } finally {
      this.modelsLoading = false
    }
  }

  private async applyModelSnapshot(response: ModelSettingsResponse): Promise<boolean> {
    this.modelsWritable = response.writable === true
    this.modelProviders = response.providers !== undefined ? response.providers : []
    this.modelAvailableProviders = response.availableProviders !== undefined
      ? response.availableProviders : []
    this.modelAuxiliary = response.auxiliary !== undefined ? response.auxiliary : {}
    this.modelCatalog = response.catalog !== undefined ? response.catalog : {}
    this.modelProtocols = response.protocols !== undefined ? response.protocols : []
    this.modelReasoningLevels = response.reasoningLevels !== undefined ? response.reasoningLevels : []
    this.modelRetryableCodes = response.retryableCodes !== undefined ? response.retryableCodes : []
    this.modelRetryDefaults = response.retryDefaults !== undefined ? response.retryDefaults : {}
    this.modelRevisions = response.revisions !== undefined ? response.revisions : {}
    const channel: ModelChannelInfo | undefined = response.channel
    if (channel !== undefined && channel.publicKeySpki !== undefined &&
      channel.publicKeySpki.length > 0 && channel.fingerprint !== undefined) {
      await this.pinModelChannel(channel.publicKeySpki, channel.fingerprint)
    }
    this.modelsLoaded = true
    return true
  }

  // Pin the gateway channel key on first sight. A later key change is never
  // silently accepted: the page stays read-only for writes until the user
  // reopens this page after confirming the computer.
  private async pinModelChannel(publicKeySpki: string, fingerprint: string): Promise<void> {
    if (this.modelSecurityError.length > 0) {
      return
    }
    let computed: string
    try {
      computed = await fingerprintSpki(publicKeySpki)
    } catch (e) {
      this.modelSecurityError = this.t('电脑端模型加密公钥无效，已禁止写入。',
        'The computer’s model encryption key is invalid; writes are disabled.')
      this.modelPinPublicKey = ''
      return
    }
    // Verify the advertised fingerprint against the SPKI bytes; otherwise an
    // active MITM could replay a trusted fingerprint with its own key.
    if (computed !== fingerprint.toLowerCase()) {
      this.modelSecurityError = this.t('电脑端模型加密密钥指纹不匹配，已禁止写入。',
        'The computer’s model key fingerprint does not match; writes are disabled.')
      this.modelPinPublicKey = ''
      return
    }
    if (this.modelPinLoaded && (this.modelPinFingerprint !== computed ||
      this.modelPinPublicKey !== publicKeySpki)) {
      this.modelSecurityError = this.t(
        '电脑端模型加密密钥已变化，本次会话不再提交写入；请返回到电脑确认后重新打开此页。',
        'The computer’s model channel key changed. Writes are disabled in this session; verify the computer, then reopen this page.')
      this.modelPinPublicKey = ''
      return
    }
    this.modelPinFingerprint = computed
    this.modelPinPublicKey = publicKeySpki
    this.modelPinLoaded = true
  }

  private modelWriteBlocked(): boolean {
    if (this.modelSecurityError.length > 0) {
      return true
    }
    if (!this.modelsWritable) {
      this.modelActionError = this.t('当前 DSH 的模型设置为只读。',
        'The model settings are read-only in this DSH.')
      return true
    }
    if (!this.modelPinLoaded || this.modelPinPublicKey.length === 0) {
      this.modelSecurityError = this.t(
        '尚未取得电脑端模型加密公钥，请刷新后重试。',
        'The computer’s model encryption key is not available yet; refresh and try again.')
      return true
    }
    return false
  }

  private async sealModelRequest(payloadJson: string): Promise<SecureEnvelope> {
    const channel: ModelChannelResponse = await (this.client as GatewayClient).modelSettingsChannel()
    if (channel.ok !== true || channel.publicKeySpki === undefined || channel.publicKeySpki.length === 0 ||
      channel.challenge === undefined || channel.challenge.length === 0 || channel.fingerprint === undefined) {
      throw new Error(this.t('无法取得模型加密密钥。', 'Could not obtain the model encryption key.'))
    }
    await this.pinModelChannel(channel.publicKeySpki, channel.fingerprint)
    if (this.modelSecurityError.length > 0) {
      throw new Error(this.modelSecurityError)
    }
    // Append the protocol fields without assuming the payload is non-empty.
    const trimmed: string = payloadJson.trim()
    if (trimmed.length < 2 || !trimmed.endsWith('}')) {
      throw new Error(this.t('请求内容无效。', 'The request payload is invalid.'))
    }
    const head: string = trimmed.substring(0, trimmed.length - 1)
    const separator: string = head === '{' ? '' : ','
    const body: string = head + separator + '"v":1,"challenge":' +
      JSON.stringify(channel.challenge) + '}'
    return await sealModelPayload(body, this.modelPinPublicKey)
  }

  private async runModelAction(payloadJson: string): Promise<boolean> {
    const client: GatewayClient | null = this.client
    if (client === null) {
      return false
    }
    // Prevent overlapping writes from consuming challenges or applying stale
    // snapshots out of order.
    if (this.modelsBusy) {
      return false
    }
    if (this.modelWriteBlocked()) {
      return false
    }
    this.modelsBusy = true
    this.modelActionError = ''
    this.modelActionMessage = ''
    try {
      const envelope: SecureEnvelope = await this.sealModelRequest(payloadJson)
      const response: ModelSettingsResponse = await client.applyModelSettings({ envelope: envelope })
      if (response.ok !== true) {
        this.modelActionError = this.t('电脑拒绝了这次修改。', 'The computer rejected this change.')
        return false
      }
      await this.applyModelSnapshot(response)
      this.modelActionMessage = this.t('已保存', 'Saved')
      return true
    } catch (e) {
      this.modelActionError = (e as Error).message
      return false
    } finally {
      this.modelsBusy = false
    }
  }

  private providerFor(provider: string): ModelSettingProvider | undefined {
    for (let i: number = 0; i < this.modelProviders.length; i++) {
      if (this.modelProviders[i].provider === provider) {
        return this.modelProviders[i]
      }
    }
    return undefined
  }

  private modelInputLabel(input: string[] | undefined): string {
    const list: string[] = input !== undefined ? input : []
    const parts: string[] = []
    for (let i: number = 0; i < list.length; i++) {
      if (list[i] === 'text') {
        parts.push(this.t('文本', 'Text'))
      } else if (list[i] === 'image') {
        parts.push(this.t('图片', 'Image'))
      }
    }
    return parts.join(' · ')
  }

  private modelCapacityLabel(model: ModelSettingModel): string {
    const bits: string[] = []
    if (model.contextWindow !== undefined && model.contextWindow > 0) {
      bits.push('Ctx ' + this.compactNumber(model.contextWindow))
    }
    if (model.maxTokens !== undefined && model.maxTokens > 0) {
      bits.push('Max ' + this.compactNumber(model.maxTokens))
    }
    const input: string = this.modelInputLabel(model.input)
    if (input.length > 0) {
      bits.push(input)
    }
    return bits.join(' · ')
  }

  private compactNumber(value: number): string {
    if (value >= 1000000) {
      const millions: number = value / 1000000
      return (Math.round(millions * 10) / 10).toString() + 'M'
    }
    if (value >= 1000) {
      const thousands: number = value / 1000
      return (Math.round(thousands * 10) / 10).toString() + 'K'
    }
    return value.toString()
  }

  private keyStateLabel(provider: ModelSettingProvider): string {
    const credential: ModelCredentialStatus | null | undefined = provider.credential
    if (credential !== null && credential !== undefined && credential.configured === true) {
      return credential.masked !== undefined && credential.masked.length > 0
        ? this.t('已配置 · ', 'Configured · ') + credential.masked
        : this.t('已配置', 'Configured')
    }
    if (provider.nativeAuthEnv !== undefined && provider.nativeAuthEnv.length > 0) {
      return this.t('未配置（可用环境变量）', 'Not configured (environment fallback)')
    }
    return this.t('未配置', 'Not configured')
  }

  private async saveProviderKey(provider: string, value: string): Promise<void> {
    const row: ModelSettingProvider | undefined = this.providerFor(provider)
    if (row === undefined) {
      return
    }
    const payload: ModelCredentialSetPayload = {
      action: 'credential.set',
      provider: provider,
      value: value,
      expectedRevision: row.revision !== undefined ? row.revision : 0
    }
    const ok: boolean = await this.runModelAction(JSON.stringify(payload))
    if (ok) {
      this.modelKeyDraft = ''
      this.modelKeyVisible = false
      this.modelKeyEditing = false
      this.modelEditError = ''
    }
  }

  private async clearProviderKey(provider: string): Promise<void> {
    const row: ModelSettingProvider | undefined = this.providerFor(provider)
    if (row === undefined) {
      return
    }
    const payload: ModelCredentialUnsetPayload = {
      action: 'credential.unset',
      provider: provider,
      expectedRevision: row.revision !== undefined ? row.revision : 0
    }
    const ok: boolean = await this.runModelAction(JSON.stringify(payload))
    this.modelConfirmClearKey = false
    if (ok) {
      this.modelKeyDraft = ''
      this.modelKeyEditing = false
    }
  }

  private async removeProvider(provider: string): Promise<void> {
    const row: ModelSettingProvider | undefined = this.providerFor(provider)
    if (row === undefined) {
      return
    }
    const payload: ModelProviderRemovePayload = {
      action: 'provider.remove',
      provider: provider,
      expectedRevision: row.revision !== undefined ? row.revision : 0
    }
    const ok: boolean = await this.runModelAction(JSON.stringify(payload))
    this.modelConfirmRemoveProvider = false
    if (ok) {
      this.modelEditingProvider = ''
      this.settingsPage = 'models'
    }
  }

  private retryDraftFromProvider(row: ModelSettingProvider): void {
    const policy: ModelRetryPolicy | null | undefined = row.retryPolicy
    const defaults: ModelRetryDefaults = this.modelRetryDefaults
    const fallbackMax: number = defaults.maxRetries !== undefined ? defaults.maxRetries : 5
    const fallbackInitial: number = defaults.backoff !== undefined && defaults.backoff.initialDelayMs !== undefined
      ? defaults.backoff.initialDelayMs : 500
    const fallbackMaxDelay: number = defaults.backoff !== undefined && defaults.backoff.maxDelayMs !== undefined
      ? defaults.backoff.maxDelayMs : 10000
    const fallbackJitter: number = defaults.backoff !== undefined && defaults.backoff.jitterRatio !== undefined
      ? defaults.backoff.jitterRatio : 0.1
    if (policy === null || policy === undefined) {
      this.modelRetryMode = 'inherit'
      this.modelRetryMaxRetries = fallbackMax.toString()
      this.modelRetryInitialDelay = fallbackInitial.toString()
      this.modelRetryMaxDelay = fallbackMaxDelay.toString()
      this.modelRetryJitter = fallbackJitter.toString()
      this.modelRetryCodes = this.modelRetryableCodes.slice()
      this.modelRetryCustomCodes = ''
    } else {
      this.modelRetryMode = policy.mode === 'always' ? 'always' : 'normal'
      this.modelRetryMaxRetries = policy.maxRetries !== undefined
        ? policy.maxRetries.toString() : fallbackMax.toString()
      const backoff: ModelRetryBackoff | undefined = policy.backoff
      this.modelRetryInitialDelay = backoff !== undefined && backoff.initialDelayMs !== undefined
        ? backoff.initialDelayMs.toString() : fallbackInitial.toString()
      this.modelRetryMaxDelay = backoff !== undefined && backoff.maxDelayMs !== undefined
        ? backoff.maxDelayMs.toString() : fallbackMaxDelay.toString()
      this.modelRetryJitter = backoff !== undefined && backoff.jitterRatio !== undefined
        ? backoff.jitterRatio.toString() : fallbackJitter.toString()
      this.modelRetryCodes = policy.retryableCodes !== undefined ? policy.retryableCodes.slice()
        : this.modelRetryableCodes.slice()
      this.modelRetryCustomCodes = ''
    }
    this.modelRetryDirty = false
    this.modelRetryError = ''
  }

  private buildRetryPolicy(): ModelRetryPolicy | null {
    if (this.modelRetryMode === 'inherit') {
      return null
    }
    const initial: number = Number(this.modelRetryInitialDelay)
    const maxDelay: number = Number(this.modelRetryMaxDelay)
    const jitter: number = Number(this.modelRetryJitter)
    if (!isFinite(initial) || initial <= 0 || !isFinite(maxDelay) || maxDelay <= 0 ||
      !isFinite(jitter) || jitter < 0 || jitter > 1) {
      this.modelRetryError = this.t('退避数值无效：需为正数，抖动在 0 到 1 之间。',
        'Invalid backoff: use positive delays and a jitter between 0 and 1.')
      return null
    }
    const policy: ModelRetryPolicy = {
      mode: this.modelRetryMode,
      backoff: { initialDelayMs: initial, maxDelayMs: maxDelay, jitterRatio: jitter }
    }
    if (this.modelRetryMode === 'normal') {
      const retries: number = Number(this.modelRetryMaxRetries)
      if (!Number.isInteger(retries) || retries < 0) {
        this.modelRetryError = this.t('最大重试次数必须是非负整数。',
          'Max retries must be a non-negative whole number.')
        return null
      }
      const codes: string[] = this.modelRetryCodes.slice()
      const custom: string[] = this.modelRetryCustomCodes.split(',')
      for (let i: number = 0; i < custom.length; i++) {
        const code: string = custom[i].trim()
        if (code.length > 0 && codes.indexOf(code) < 0) {
          codes.push(code)
        }
      }
      if (codes.length === 0) {
        this.modelRetryError = this.t('至少选择一个可重试错误码。', 'Select at least one retryable error code.')
        return null
      }
      policy.maxRetries = retries
      policy.retryableCodes = codes
    }
    this.modelRetryError = ''
    return policy
  }

  private draftFromModel(model: ModelSettingModel): ModelEditDraft {
    const input: string[] = model.input !== undefined ? model.input : []
    const efforts: Record<string, string | null> | boolean | null | undefined = model.reasoningEfforts
    const levels: string[] = []
    const values: string[] = []
    let enabled: boolean = false
    if (efforts !== null && efforts !== undefined && efforts !== false && typeof efforts === 'object') {
      enabled = true
      for (let i: number = 0; i < this.modelReasoningLevels.length; i++) {
        const level: string = this.modelReasoningLevels[i]
        const value: string | null | undefined = efforts[level]
        if (value !== undefined) {
          levels.push(level)
          values.push(value !== null ? value : '')
        }
      }
    }
    return {
      originalId: model.id !== undefined ? model.id : '',
      id: model.id !== undefined ? model.id : '',
      name: model.name !== undefined ? model.name : '',
      contextWindow: model.contextWindow !== undefined ? model.contextWindow.toString() : '',
      maxTokens: model.maxTokens !== undefined ? model.maxTokens.toString() : '',
      inputText: input.indexOf('text') >= 0,
      inputImage: input.indexOf('image') >= 0,
      reasoningEnabled: enabled,
      reasoningWasExplicit: model.hasReasoningEfforts === true,
      reasoningOriginalFalse: efforts === false,
      reasoningTouched: false,
      reasoningLevels: levels,
      reasoningValues: values,
      badgeText: model.badge !== undefined && model.badge.text !== undefined ? model.badge.text : '',
      badgeTone: model.badge !== undefined && model.badge.tone !== undefined ? model.badge.tone : ''
    }
  }

  private modelFromDraft(draft: ModelEditDraft): ModelSettingModel {
    const model: ModelSettingModel = { id: draft.id, originalId: draft.originalId }
    if (draft.name.length > 0) {
      model.name = draft.name
    }
    const context: number = Number(draft.contextWindow)
    if (draft.contextWindow.length > 0 && isFinite(context) && context > 0) {
      model.contextWindow = Math.round(context)
    }
    const maxTokens: number = Number(draft.maxTokens)
    if (draft.maxTokens.length > 0 && isFinite(maxTokens) && maxTokens > 0) {
      model.maxTokens = Math.round(maxTokens)
    }
    const input: string[] = []
    if (draft.inputText) {
      input.push('text')
    }
    if (draft.inputImage) {
      input.push('image')
    }
    model.input = input
    if (draft.reasoningEnabled) {
      const efforts: Record<string, string | null> = {}
      for (let i: number = 0; i < draft.reasoningLevels.length; i++) {
        const value: string = draft.reasoningValues[i] !== undefined ? draft.reasoningValues[i] : ''
        efforts[draft.reasoningLevels[i]] = value.length > 0 ? value : null
      }
      model.reasoningEfforts = efforts
    }
    return model
  }

  private async saveProviderDraft(row: ModelSettingProvider, provider: string): Promise<void> {
    const models: ModelSettingModel[] = []
    for (let i: number = 0; i < this.modelEditModels.length; i++) {
      models.push(this.modelFromDraft(this.modelEditModels[i]))
    }
    const profile: ModelProviderProfileDraft = {}
    if (row.adapter === 'pi-ai' || row.adapter === 'deepseek') {
      if (this.modelEditBaseURL.length > 0) {
        profile.baseURL = this.modelEditBaseURL
      } else {
        profile.baseURL = ''
      }
    }
    if (row.isCustom === true) {
      profile.displayName = this.modelEditDisplayName
      profile.api = this.modelEditApi
    }
    profile.models = this.modelModelsReset ? null : models
    const retry: ModelRetryPolicy | null = this.buildRetryPolicy()
    if (this.modelRetryError.length > 0) {
      return
    }
    if (this.modelRetryMode === 'inherit') {
      profile.retryPolicy = null
    } else if (retry !== null) {
      profile.retryPolicy = retry
    }
    const payload: ModelProviderSavePayload = {
      action: 'provider.save',
      provider: provider,
      mode: 'update',
      profile: profile,
      expectedRevision: row.revision !== undefined ? row.revision : 0
    }
    this.modelEditError = ''
    const ok: boolean = await this.runModelAction(JSON.stringify(payload))
    if (ok) {
      this.modelModelsDirty = false
      this.modelModelsReset = false
      this.modelEditError = ''
      const fresh: ModelSettingProvider | undefined = this.providerFor(provider)
      if (fresh !== undefined) {
        this.loadProviderDraft(fresh)
      }
    } else if (this.modelActionError.length > 0) {
      this.modelEditError = this.modelActionError
    }
  }

  private openProviderEditor(provider: string): void {
    const row: ModelSettingProvider | undefined = this.providerFor(provider)
    if (row === undefined) {
      return
    }
    this.modelEditingProvider = provider
    this.settingsPage = 'modelProvider'
    this.modelEditError = ''
    this.modelActionMessage = ''
    this.modelActionError = ''
    this.modelKeyEditing = false
    this.modelKeyDraft = ''
    this.modelKeyVisible = false
    this.modelConfirmClearKey = false
    this.modelConfirmRemoveProvider = false
    this.loadProviderDraft(row)
  }

  private loadProviderDraft(row: ModelSettingProvider): void {
    this.modelEditBaseURL = row.baseURL !== undefined && row.baseURL.length > 0
      ? row.baseURL : ''
    this.modelEditDisplayName = row.displayName !== undefined ? row.displayName : ''
    this.modelEditApi = row.api !== undefined && row.api.length > 0 ? row.api : 'openai-completions'
    const drafts: ModelEditDraft[] = []
    const models: ModelSettingModel[] = row.models !== undefined ? row.models : []
    for (let i: number = 0; i < models.length; i++) {
      drafts.push(this.draftFromModel(models[i]))
    }
    this.modelEditModels = drafts
    this.modelModelsDirty = false
    this.modelModelsReset = false
    this.retryDraftFromProvider(row)
  }

  private openModelForm(context: string, index: number): void {
    this.modelFormContext = context
    this.modelFormIndex = index
    let draft: ModelEditDraft
    if (index >= 0) {
      const source: ModelEditDraft[] = context === 'add' ? this.modelAddModels : this.modelEditModels
      draft = source[index]
    } else {
      draft = {
        originalId: '', id: '', name: '', contextWindow: '', maxTokens: '',
        inputText: true, inputImage: false,
        reasoningEnabled: false, reasoningWasExplicit: false, reasoningOriginalFalse: false,
        reasoningTouched: false, reasoningLevels: [], reasoningValues: [],
        badgeText: '', badgeTone: ''
      }
    }
    this.modelFormOriginalId = draft.originalId
    this.modelFormId = draft.id
    this.modelFormName = draft.name
    this.modelFormContextWindow = draft.contextWindow
    this.modelFormMaxTokens = draft.maxTokens
    this.modelFormInputText = draft.inputText
    this.modelFormInputImage = draft.inputImage
    this.modelFormReasoningEnabled = draft.reasoningEnabled
    this.modelFormReasoningTouched = false
    this.modelFormReasoningWasExplicit = draft.reasoningWasExplicit
    this.modelFormReasoningOriginalFalse = draft.reasoningOriginalFalse
    this.modelFormBadgeText = draft.badgeText
    this.modelFormBadgeTone = draft.badgeTone
    const rows: ModelReasoningEditRow[] = []
    if (draft.reasoningEnabled && draft.reasoningLevels.length > 0) {
      for (let i: number = 0; i < draft.reasoningLevels.length; i++) {
        rows.push({ level: draft.reasoningLevels[i], value: draft.reasoningValues[i] })
      }
    } else {
      for (let i: number = 0; i < this.modelReasoningLevels.length; i++) {
        const level: string = this.modelReasoningLevels[i]
        if (level === 'low' || level === 'medium' || level === 'high') {
          rows.push({ level: level, value: level })
        }
      }
    }
    this.modelFormReasoningRows = rows
    this.modelFormError = ''
    this.settingsPage = 'modelForm'
  }

  private toggleReasoningLevel(level: string): void {
    const rows: ModelReasoningEditRow[] = this.modelFormReasoningRows.slice()
    let found: number = -1
    for (let i: number = 0; i < rows.length; i++) {
      if (rows[i].level === level) {
        found = i
        break
      }
    }
    if (found >= 0) {
      rows.splice(found, 1)
    } else {
      const order: string[] = this.modelReasoningLevels
      const next: ModelReasoningEditRow[] = []
      const inserted: ModelReasoningEditRow = { level: level, value: level }
      let placed: boolean = false
      for (let i: number = 0; i < order.length; i++) {
        for (let j: number = 0; j < rows.length; j++) {
          if (rows[j].level === order[i]) {
            next.push(rows[j])
          }
        }
        if (order[i] === level && !placed) {
          next.push(inserted)
          placed = true
        }
      }
      this.modelFormReasoningRows = next
      this.modelFormReasoningTouched = true
      return
    }
    this.modelFormReasoningRows = rows
    this.modelFormReasoningTouched = true
  }

  private saveModelForm(): void {
    const id: string = this.modelFormId.trim()
    if (id.length === 0) {
      this.modelFormError = this.t('模型 ID 不能为空。', 'The model ID cannot be empty.')
      return
    }
    const draft: ModelEditDraft = {
      originalId: this.modelFormOriginalId,
      id: id,
      name: this.modelFormName.trim(),
      contextWindow: this.modelFormContextWindow.trim(),
      maxTokens: this.modelFormMaxTokens.trim(),
      inputText: this.modelFormInputText,
      inputImage: this.modelFormInputImage,
      reasoningEnabled: this.modelFormReasoningEnabled,
      reasoningWasExplicit: this.modelFormReasoningWasExplicit,
      reasoningOriginalFalse: this.modelFormReasoningOriginalFalse,
      reasoningTouched: this.modelFormReasoningTouched,
      reasoningLevels: [],
      reasoningValues: [],
      badgeText: this.modelFormBadgeText,
      badgeTone: this.modelFormBadgeTone
    }
    if (this.modelFormReasoningEnabled) {
      const levels: string[] = []
      const values: string[] = []
      for (let i: number = 0; i < this.modelFormReasoningRows.length; i++) {
        levels.push(this.modelFormReasoningRows[i].level)
        values.push(this.modelFormReasoningRows[i].value)
      }
      draft.reasoningLevels = levels
      draft.reasoningValues = values
    }
    if (this.modelFormContext === 'add') {
      const list: ModelEditDraft[] = this.modelAddModels.slice()
      if (this.modelFormIndex >= 0) {
        list[this.modelFormIndex] = draft
      } else {
        list.push(draft)
      }
      this.modelAddModels = list
      this.settingsPage = 'modelsAdd'
      return
    }
    const list: ModelEditDraft[] = this.modelEditModels.slice()
    if (this.modelFormIndex >= 0) {
      list[this.modelFormIndex] = draft
    } else {
      list.push(draft)
    }
    this.modelEditModels = list
    this.modelModelsDirty = true
    this.modelModelsReset = false
    this.settingsPage = 'modelProvider'
  }

  private deleteModelDraft(index: number): void {
    if (this.modelEditModels.length <= 1) {
      this.modelEditError = this.t('至少保留一个模型。', 'Keep at least one model.')
      return
    }
    const list: ModelEditDraft[] = this.modelEditModels.slice()
    list.splice(index, 1)
    this.modelEditModels = list
    this.modelModelsDirty = true
    this.modelEditError = ''
  }

  private openAddProvider(): void {
    this.settingsPage = 'modelsAdd'
    this.modelAddMode = this.modelAvailableProviders.length > 0 ? 'third-party' : 'custom'
    this.modelAddSearch = ''
    this.modelAddSelectedProvider = ''
    this.modelAddDisplayName = ''
    this.modelAddApi = this.modelProtocols.length > 0 ? this.modelProtocols[0] : 'openai-completions'
    this.modelAddBaseURL = ''
    this.modelAddKey = ''
    this.modelAddKeyVisible = false
    this.modelAddModels = []
    this.modelAddError = ''
    this.modelDiscoveryModels = []
    this.modelDiscoverySelected = []
    this.modelDiscoveryAttempted = false
  }

  private filteredAvailableProviders(): ModelProviderOption[] {
    const query: string = this.modelAddSearch.trim().toLowerCase()
    const out: ModelProviderOption[] = []
    for (let i: number = 0; i < this.modelAvailableProviders.length; i++) {
      const item: ModelProviderOption = this.modelAvailableProviders[i]
      const name: string = (item.provider !== undefined ? item.provider : '') + ' ' +
        (item.displayName !== undefined ? item.displayName : '')
      if (query.length === 0 || name.toLowerCase().indexOf(query) >= 0) {
        out.push(item)
      }
    }
    return out
  }

  private selectAvailableProvider(provider: string): void {
    this.modelAddSelectedProvider = provider
    for (let i: number = 0; i < this.modelAvailableProviders.length; i++) {
      const item: ModelProviderOption = this.modelAvailableProviders[i]
      if (item.provider === provider) {
        this.modelAddBaseURL = item.defaultBaseURL !== undefined ? item.defaultBaseURL : ''
        this.modelAddDisplayName = item.displayName !== undefined ? item.displayName : provider
        break
      }
    }
    this.modelAddError = ''
  }

  private async discoverModelCandidates(): Promise<void> {
    const client: GatewayClient | null = this.client
    if (client === null) {
      return
    }
    if (this.modelWriteBlocked()) {
      return
    }
    this.modelDiscoveryLoading = true
    this.modelAddError = ''
    this.modelDiscoveryAttempted = true
    try {
      const targetProvider: string = this.modelAddMode === 'custom'
        ? this.modelAddSelectedProvider : this.modelAddSelectedProvider
      const payload: ModelDiscoverPayload = { action: 'models.discover' }
      if (targetProvider.length > 0) {
        payload.provider = targetProvider
      }
      if (this.modelAddBaseURL.trim().length > 0) {
        payload.baseURL = this.modelAddBaseURL.trim()
      }
      if (this.modelAddMode === 'custom') {
        payload.api = this.modelAddApi
      }
      if (this.modelAddKey.trim().length > 0) {
        payload.apiKey = this.modelAddKey.trim()
      }
      const envelope: SecureEnvelope = await this.sealModelRequest(JSON.stringify(payload))
      const response: ModelDiscoveryResponse = await client.discoverModels({ envelope: envelope })
      if (response.ok !== true) {
        this.modelAddError = this.t('模型发现失败。', 'Model discovery failed.')
        this.modelDiscoveryModels = []
        return
      }
      const found: ModelDiscoveredModel[] = response.models !== undefined ? response.models : []
      this.modelDiscoveryModels = found
      const selected: string[] = []
      for (let i: number = 0; i < found.length; i++) {
        if (found[i].id !== undefined) {
          selected.push(found[i].id as string)
        }
      }
      this.modelDiscoverySelected = selected
      this.modelAddModels = []
      this.modelAddError = found.length === 0
        ? this.t('端点没有公布任何模型。', 'The endpoint published no models.') : ''
    } catch (e) {
      this.modelAddError = (e as Error).message
      this.modelDiscoveryModels = []
    } finally {
      this.modelDiscoveryLoading = false
    }
  }

  private toggleDiscoveryModel(id: string): void {
    const selected: string[] = this.modelDiscoverySelected.slice()
    const index: number = selected.indexOf(id)
    if (index >= 0) {
      selected.splice(index, 1)
    } else {
      selected.push(id)
    }
    this.modelDiscoverySelected = selected
  }

  private adoptDiscoveredModels(): void {
    const drafts: ModelEditDraft[] = []
    for (let i: number = 0; i < this.modelDiscoveryModels.length; i++) {
      const model: ModelDiscoveredModel = this.modelDiscoveryModels[i]
      if (model.id === undefined || this.modelDiscoverySelected.indexOf(model.id) < 0) {
        continue
      }
      drafts.push({
        originalId: '', id: model.id,
        name: model.name !== undefined && model.name.length > 0 ? model.name : model.id,
        contextWindow: model.contextWindow !== undefined ? model.contextWindow.toString() : '',
        maxTokens: model.maxTokens !== undefined ? model.maxTokens.toString() : '',
        inputText: (model.input === undefined || model.input.length === 0 || model.input.indexOf('text') >= 0),
        inputImage: model.input !== undefined && model.input.indexOf('image') >= 0,
        reasoningEnabled: false, reasoningWasExplicit: false, reasoningOriginalFalse: false,
        reasoningTouched: false, reasoningLevels: [], reasoningValues: [],
        badgeText: '', badgeTone: ''
      })
    }
    if (drafts.length === 0) {
      this.modelAddError = this.t('请至少选择一个模型。', 'Select at least one model.')
      return
    }
    this.modelAddModels = drafts
    this.modelAddError = ''
  }

  private async saveNewProvider(): Promise<void> {
    const custom: boolean = this.modelAddMode === 'custom'
    const provider: string = this.modelAddSelectedProvider.trim()
    if (provider.length === 0) {
      this.modelAddError = this.t('请选择或填写提供商 ID。', 'Choose or enter a provider ID.')
      return
    }
    const profile: ModelProviderProfileDraft = {}
    if (this.modelAddBaseURL.trim().length > 0) {
      profile.baseURL = this.modelAddBaseURL.trim()
    }
    const models: ModelSettingModel[] = []
    for (let i: number = 0; i < this.modelAddModels.length; i++) {
      models.push(this.modelFromDraft(this.modelAddModels[i]))
    }
    if (models.length > 0) {
      profile.models = models
    }
    if (custom) {
      profile.displayName = this.modelAddDisplayName.trim().length > 0
        ? this.modelAddDisplayName.trim() : provider
      profile.api = this.modelAddApi
      if (profile.baseURL === undefined || models.length === 0) {
        this.modelAddError = this.t('自定义 API 需要基础地址和至少一个模型。',
          'A custom API needs a base URL and at least one model.')
        return
      }
    }
    const expected: number = this.modelRevisions[PI_AI_SETTINGS_NS] !== undefined
      ? this.modelRevisions[PI_AI_SETTINGS_NS] : 0
    const payload: ModelProviderSavePayload = {
      action: 'provider.save',
      provider: provider,
      mode: 'add',
      custom: custom,
      profile: profile,
      expectedRevision: expected
    }
    this.modelAddError = ''
    const ok: boolean = await this.runModelAction(JSON.stringify(payload))
    if (!ok) {
      this.modelAddError = this.modelActionError.length > 0
        ? this.modelActionError : this.t('保存提供商失败。', 'Could not save the provider.')
      return
    }
    const key: string = this.modelAddKey.trim()
    if (key.length > 0) {
      await this.saveProviderKey(provider, key)
      if (this.modelActionError.length > 0 || this.modelEditError.length > 0) {
        this.modelAddError = this.t('提供商已创建，但密钥保存失败：',
          'Provider created, but the API key could not be saved: ') +
          (this.modelActionError.length > 0 ? this.modelActionError : this.modelEditError)
        return
      }
    }
    this.settingsPage = 'models'
    this.modelActionMessage = this.t('提供商已保存', 'Provider saved')
  }

  private async saveAuxiliary(selection: string | ModelSelection): Promise<void> {
    const revision: number = this.modelAuxiliary.revision !== undefined ? this.modelAuxiliary.revision : 0
    const payload: ModelAuxiliarySavePayload = {
      action: 'auxiliary.save',
      model: selection,
      expectedRevision: revision
    }
    this.modelAuxSaving = true
    const ok: boolean = await this.runModelAction(JSON.stringify(payload))
    this.modelAuxSaving = false
    if (ok) {
      this.clearAuxPending()
      if (this.auxModelPopupVisible) {
        this.auxModelPopupVisible = false
      } else {
        this.settingsPage = 'models'
      }
      this.modelActionMessage = this.t('辅助模型已保存', 'Auxiliary model saved')
    }
  }

  private clearAuxPending(): void {
    this.modelAuxPendingProvider = ''
    this.modelAuxPendingModel = ''
    this.modelAuxPendingEfforts = []
  }

  private chooseAuxiliaryModel(provider: string, modelId: string): void {
    if (this.modelAuxSaving) {
      return
    }
    const efforts: ModelReasoningEffort[] = this.modelEffortsFor(provider, modelId)
    if (efforts.length > 0) {
      this.modelAuxPendingProvider = provider
      this.modelAuxPendingModel = modelId
      this.modelAuxPendingEfforts = efforts
      return
    }
    this.saveAuxiliary({ provider: provider, model: modelId })
  }

  private chooseAuxiliaryEffort(effort: string): void {
    if (this.modelAuxSaving || this.modelAuxPendingProvider.length === 0 ||
      this.modelAuxPendingModel.length === 0) {
      return
    }
    this.saveAuxiliary({
      provider: this.modelAuxPendingProvider,
      model: this.modelAuxPendingModel,
      reasoningEffort: effort
    })
  }

  private auxEffortIs(effort: string): boolean {
    const value: string | ModelSelection | undefined = this.modelAuxiliary.value
    if (value === undefined || typeof value === 'string') {
      return false
    }
    const selection: ModelSelection = value as ModelSelection
    if (selection.provider !== this.modelAuxPendingProvider ||
      selection.model !== this.modelAuxPendingModel) {
      return false
    }
    const selected: string = selection.reasoningEffort !== undefined ? selection.reasoningEffort : ''
    return selected === effort
  }

  private async refreshDevices(): Promise<void> {
    if (this.client === null) {
      return
    }
    this.devicesLoading = true
    this.devicesError = ''
    let lastMessage: string = ''
    for (let attempt: number = 0; attempt < 2; attempt++) {
      try {
        const result = await this.client.listDevices()
        this.devices = result.devices ? result.devices : []
        this.currentDeviceId = result.currentDeviceId ? result.currentDeviceId : ''
        this.devicesLoading = false
        return
      } catch (e) {
        lastMessage = (e as Error).message
        if (attempt === 0) {
          await new Promise<void>((resolve: () => void) => {
            setTimeout(() => {
              resolve()
            }, 400)
          })
        }
      }
    }
    this.devicesError = this.t('读取设备列表失败：', 'Could not load paired devices: ') + lastMessage
    this.devicesLoading = false
  }

  private askRevokeDevice(device: DeviceInfo): void {
    this.pendingRevokeDeviceId = device.id ? device.id : ''
    this.pendingRevokeName = device.name ? device.name : ''
    this.showRevokeConfirm = true
  }

  private async confirmRevokeDevice(): Promise<void> {
    if (this.client === null || this.pendingRevokeDeviceId.length === 0) {
      return
    }
    try {
      await this.client.revokeDeviceById(this.pendingRevokeDeviceId)
      this.showRevokeConfirm = false
      this.pendingRevokeDeviceId = ''
      promptAction.showToast({
        message: this.t('已移除设备', 'Device removed'),
        duration: 1600
      })
      await this.refreshDevices()
    } catch (e) {
      this.showRevokeConfirm = false
      this.devicesError = this.t('移除设备失败：', 'Could not remove device: ') + (e as Error).message
    }
  }

  private async initialize(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext
      await this.store.init(context)
      const savedUrl: string = await this.store.getString('serverUrl', '')
      const savedToken: string = await this.store.getString('token', '')
      const savedName: string = await this.store.getString('deviceName', '')
      const savedLanguage: string = await this.store.getString('languageMode', 'system')
      if (savedLanguage === 'system') {
        this.languageMode = 'system'
        this.legacyLanguage = 'system'
      } else if (isSupportedLocale(savedLanguage)) {
        this.languageMode = canonicalLocale(savedLanguage)
        this.legacyLanguage = this.languageMode
      }
      const savedAppearance: string = await this.store.getString('appearanceMode', 'system')
      if (savedAppearance === 'system' || savedAppearance === 'light' || savedAppearance === 'dark') {
        this.appearanceMode = savedAppearance
        this.legacyAppearance = savedAppearance
      }
      const savedLauncherIcon: string = await this.store.getString('launcherIconStyle', '')
      if (savedLauncherIcon === 'light' || savedLauncherIcon === 'dark') {
        this.launcherIconStyle = savedLauncherIcon
        try {
          await bundleManager.setAlternateIcon(savedLauncherIcon)
        } catch (e) {
          // The launcher keeps the primary Light icon when alternate icons are unavailable.
        }
      }
      this.defaultWorkspaceChoice = await this.store.getString('defaultWorkspaceChoice', '')
      this.defaultPresetChoice = await this.store.getString('defaultPresetChoice', '')
      this.defaultPermissionChoice = await this.store.getString('defaultPermissionChoice', '')
      this.defaultModelProvider = await this.store.getString('defaultModelProvider', '')
      this.defaultModelId = await this.store.getString('defaultModelId', '')
      this.defaultModelEffort = await this.store.getString('defaultModelEffort', '')
      this.followSystem = (await this.store.getString('followSystem', '1')) !== '0'
      const savedFontLevel: number = parseInt(await this.store.getString('fontLevel', '3'))
      if (!isNaN(savedFontLevel) && savedFontLevel >= 0 && savedFontLevel < FONT_SCALES.length) {
        this.fontLevel = savedFontLevel
      }
      const savedSidebarWidth: string = await this.store.getString('sidebarWidth', '')
      if (savedSidebarWidth.length > 0) {
        const parsedSidebarWidth: number = Number(savedSidebarWidth)
        if (!isNaN(parsedSidebarWidth) && Number.isFinite(parsedSidebarWidth) && parsedSidebarWidth > 0) {
          this.sidebarWidth = parsedSidebarWidth
        }
      }
      const savedGroupMode: string = await this.store.getString('sessionGroupMode', 'workspace')
      if (savedGroupMode === 'workspace' || savedGroupMode === 'tree' || savedGroupMode === 'flat') {
        this.sessionGroupMode = savedGroupMode
      }
      const savedSortMode: string = await this.store.getString('sessionSortMode', 'updated')
      if (savedSortMode === 'manual' || savedSortMode === 'updated') {
        this.sessionSortMode = savedSortMode
      }
      const savedFilterMode: string = await this.store.getString('sessionFilterMode', 'hideArchived')
      if (savedFilterMode === 'hideArchived' || savedFilterMode === 'showArchived' ||
        savedFilterMode === 'onlyArchived') {
        this.sessionFilterMode = savedFilterMode
      }
      const savedCollapsed: string = await this.store.getString('collapsedWorkspaceKeys', '')
      if (savedCollapsed.length > 0) {
        try {
          const parsed: string[] = JSON.parse(savedCollapsed) as string[]
          const keys: string[] = []
          if (Array.isArray(parsed)) {
            for (let i: number = 0; i < parsed.length; i++) {
              if (typeof parsed[i] === 'string' && parsed[i].length > 0 && keys.indexOf(parsed[i]) < 0) {
                keys.push(parsed[i])
              }
            }
          }
          this.collapsedWorkspaceKeys = keys
        } catch (e) {
        }
      }
      const savedManualOrder: string = await this.store.getString('sessionManualOrder', '')
      if (savedManualOrder.length > 0) {
        try {
          const parsed: string[] = JSON.parse(savedManualOrder) as string[]
          const validOrder: string[] = []
          if (Array.isArray(parsed)) {
            for (let i: number = 0; i < parsed.length; i++) {
              if (typeof parsed[i] === 'string' && parsed[i].length > 0) {
                validOrder.push(parsed[i])
              }
            }
          }
          this.manualSessionOrder = validOrder
        } catch (e) {
        }
      }
      const savedWorkspaceOrder: string = await this.store.getString('workspaceManualOrder', '')
      if (savedWorkspaceOrder.length > 0) {
        try {
          const parsed: string[] = JSON.parse(savedWorkspaceOrder) as string[]
          const validWorkspaceOrder: string[] = []
          if (Array.isArray(parsed)) {
            for (let i: number = 0; i < parsed.length; i++) {
              if (typeof parsed[i] === 'string' && parsed[i].length > 0 &&
                validWorkspaceOrder.indexOf(parsed[i]) < 0) {
                validWorkspaceOrder.push(parsed[i])
              }
            }
          }
          this.manualWorkspaceOrder = validWorkspaceOrder
        } catch (e) {
        }
      }
      this.serverUrl = savedUrl
      this.deviceName = savedName.length > 0 ? savedName : DEFAULT_DEVICE_NAME
      if (savedUrl.length > 0 && savedToken.length > 0) {
        this.client = new GatewayClient(savedUrl, savedToken)
        this.hasToken = true
        this.startApprovalPolling()
        await this.refreshBootstrap(true)
        await this.refreshPreferences()
      }
    } catch (e) {
      this.setupError = (e as Error).message
    } finally {
      this.booting = false
      this.applyWindowAppearance()
    }
  }

  private async refreshBootstrap(fromStartup: boolean): Promise<void> {
    if (this.client === null) {
      return
    }
    if (!fromStartup) {
      this.refreshing = true
    }
    try {
      const data: BootstrapResponse = await this.client.bootstrap()
      this.online = true
      this.errorBanner = ''
      this.workspaces = data.workspaces ? data.workspaces : []
      this.sessions = data.sessions ? data.sessions : []
      this.archivedSessionIds = data.archivedSessionIds ? data.archivedSessionIds : []
      this.pinnedSessionIds = data.pinnedSessionIds ? data.pinnedSessionIds : []
      this.archiveStateAvailable = data.archiveStateAvailable !== false
      this.defaultWorkspaceId = data.defaultWorkspaceId ? data.defaultWorkspaceId : ''
      if (data.device && data.device.name) {
        this.deviceName = data.device.name
      }
      this.closeRowMenu()
      this.rowMenuTops.clear()
      this.dotClickKey = ''
      this.syncActiveSessionAfterMutation()
      await this.loadConversationOptions()
    } catch (e) {
      const message: string = this.gatewayErrorMessage(e as Error)
      this.online = false
      if (message.includes('配对设备令牌')) {
        await this.disconnect(false, false)
        this.setupError = this.t('与电脑的配对已失效，请重新输入配对码',
          'This pairing with your computer expired. Enter a new pairing code.')
      } else if (fromStartup) {
        this.errorBanner = this.t('暂时连不上电脑：', 'Cannot reach your computer: ') + message
      } else {
        this.errorBanner = this.t('刷新失败：', 'Refresh failed: ') + message
      }
    } finally {
      this.refreshing = false
    }
    if (this.online && !fromStartup) {
      await this.refreshPreferences()
    }
  }

  private async pairAndConnect(): Promise<void> {
    const base: string = normalizeBaseUrl(this.serverUrl)
    const code: string = this.pairCode.trim()
    if (base.length === 0) {
      this.setupError = this.t('请填写电脑地址，例如 http://192.168.1.10:17890',
        'Enter your computer address, for example http://192.168.1.10:17890')
      return
    }
    if (code.length < 4) {
      this.setupError = this.t('请输入电脑配对页上的配对码',
        'Enter the pairing code shown on your computer')
      return
    }
    this.loading = true
    this.setupError = ''
    try {
      const probe: GatewayClient = new GatewayClient(base, '')
      await probe.health()
      const result: PairResponse = await probe.pair(code, this.deviceName)
      const token: string = result.token ? result.token : ''
      if (token.length === 0) {
        throw new Error(this.t('电脑没有返回设备令牌', 'The computer did not return a device token'))
      }
      this.serverUrl = base
      this.client = new GatewayClient(base, token)
      await this.store.setString('serverUrl', base)
      await this.store.setString('token', token)
      await this.store.setString('deviceName', this.deviceName)
      this.hasToken = true
      this.startApprovalPolling()
      this.pairCode = ''
      await this.refreshBootstrap(true)
      await this.refreshPreferences()
      promptAction.showToast({ message: this.t('已连接电脑上的 DSH', 'Connected to DSH on your computer'), duration: 1800 })
    } catch (e) {
      this.setupError = this.t('连接失败：', 'Connection failed: ') + (e as Error).message
    } finally {
      this.loading = false
    }
  }

  private async disconnect(showToast: boolean, revokeOnServer: boolean = true): Promise<void> {
    const previousClient: GatewayClient | null = this.client
    let revoked: boolean = false
    if (revokeOnServer && previousClient !== null) {
      try {
        await previousClient.revokeDevice()
        revoked = true
      } catch (e) {
      }
    }
    this.stopStream()
    this.stopApprovalPolling()
    this.pendingApprovals = []
    this.approvalError = ''
    this.approvalErrorId = ''
    this.approvalBusyId = ''
    this.hasToken = false
    this.online = false
    this.client = null
    this.currentPage = 'home'
    this.messages = []
    this.liveText = ''
    this.liveReasoning = ''
    this.showReasoning = false
    this.expandedTraceIds = []
    this.running = false
    this.queuedSends = []
    this.editingQueueId = ''
    this.queueEditText = ''
    this.queueBusyId = ''
    this.showScrollToBottom = false
    this.activeSessionId = ''
    this.activeSessionTitle = ''
    this.closeSettings()
    this.errorBanner = ''
    this.sessions = []
    this.workspaces = []
    this.archivedSessionIds = []
    this.pinnedSessionIds = []
    this.expandedTraceIds = []
    this.activeWorkspaceId = ''
    this.searching = false
    this.searchQuery = ''
    this.editMode = false
    this.editVisual = false
    this.selectedSessionIds = []
    this.selectionBusy = false
    this.devices = []
    this.currentDeviceId = ''
    this.devicesError = ''
    this.languageShared = false
    this.appearanceShared = false
    this.preferencesError = ''
    await this.store.clearAuth()
    if (showToast) {
      promptAction.showToast({
        message: revoked ? this.t('已断开并撤销这台设备', 'Disconnected and revoked this device') :
          this.t('已清除本机连接；电脑端令牌未撤销', 'Local connection cleared; the computer-side token was not revoked'),
        duration: 1800
      })
    }
  }

  private preferredWorkspaceId(): string {
    if (this.defaultWorkspaceId.length > 0) {
      return this.defaultWorkspaceId
    }
    if (this.workspaces.length > 0) {
      return this.workspaces[0].id
    }
    return ''
  }

  private async loadConversationOptions(): Promise<void> {
    const client: GatewayClient | null = this.client
    if (client === null || this.conversationOptionsLoading) {
      return
    }
    this.conversationOptionsLoading = true
    try {
      const options: ConversationOptionsResponse = await client.conversationOptions()
      this.conversationOptions = options
      this.conversationOptionsLoaded = true
      this.conversationOptionsError = ''
      this.ensureConversationSelections()
    } catch (e) {
      this.conversationOptionsError = this.gatewayErrorMessage(e as Error)
    } finally {
      this.conversationOptionsLoading = false
    }
  }

  private presetItems(): AgentPresetOption[] {
    const catalog = this.conversationOptions.presets
    if (catalog === undefined || catalog.items === undefined) {
      return []
    }
    return catalog.items
  }

  private permissionOptions(): PermissionOption[] {
    const catalog = this.conversationOptions.permissions
    if (catalog === undefined || catalog.options === undefined) {
      return []
    }
    return catalog.options
  }

  private modelGroups(): ModelProviderGroup[] {
    const catalog = this.conversationOptions.models
    if (catalog === undefined || catalog.groups === undefined) {
      return []
    }
    return catalog.groups
  }

  private modelModels(group: ModelProviderGroup): ModelCatalogModel[] {
    return group.models === undefined ? [] : group.models
  }

  private makeModelSelection(provider: string, model: string, effort: string): ModelSelection {
    const selection: ModelSelection = { provider: provider, model: model }
    if (effort.length > 0) {
      selection.reasoningEffort = effort
    }
    return selection
  }

  private findModel(provider: string, modelId: string): ModelCatalogModel | undefined {
    const groups: ModelProviderGroup[] = this.modelGroups()
    for (let i: number = 0; i < groups.length; i++) {
      const group: ModelProviderGroup = groups[i]
      if (group.id !== provider) {
        continue
      }
      const models: ModelCatalogModel[] = this.modelModels(group)
      for (let j: number = 0; j < models.length; j++) {
        if (models[j].id === modelId) {
          return models[j]
        }
      }
    }
    return undefined
  }

  private defaultModelSelection(): ModelSelection {
    const catalog = this.conversationOptions.models
    if (catalog !== undefined && catalog.default !== undefined && catalog.default !== null &&
      catalog.default.provider.length > 0 && catalog.default.model.length > 0) {
      const fallback: ModelSelection = catalog.default
      return this.makeModelSelection(fallback.provider, fallback.model,
        fallback.reasoningEffort !== undefined ? fallback.reasoningEffort : '')
    }
    const groups: ModelProviderGroup[] = this.modelGroups()
    for (let i: number = 0; i < groups.length; i++) {
      const group: ModelProviderGroup = groups[i]
      const models: ModelCatalogModel[] = this.modelModels(group)
      if (models.length === 0) {
        continue
      }
      const model: ModelCatalogModel = models[0]
      let effort: string = ''
      if (model.reasoning !== undefined && model.reasoning.defaultEffort !== undefined) {
        effort = model.reasoning.defaultEffort
      }
      return this.makeModelSelection(group.id, model.id, effort)
    }
    return this.makeModelSelection('', '', '')
  }

  private defaultPresetValue(): string {
    const items: AgentPresetOption[] = this.presetItems()
    let first: string = ''
    for (let i: number = 0; i < items.length; i++) {
      const item: AgentPresetOption = items[i]
      if (item.available === false) {
        continue
      }
      if (first.length === 0) {
        first = item.id
      }
      if (item.isDefault === true) {
        return item.id
      }
    }
    return first
  }

  private defaultPermissionValue(): string {
    const catalog = this.conversationOptions.permissions
    const options: PermissionOption[] = this.permissionOptions()
    let fallback: string = ''
    for (let i: number = 0; i < options.length; i++) {
      if (fallback.length === 0) {
        fallback = options[i].value
      }
      if (catalog !== undefined && catalog.defaultPreset !== undefined &&
        options[i].value === catalog.defaultPreset) {
        return options[i].value
      }
    }
    return fallback
  }

  private normalizedStoredEffort(provider: string, modelId: string, effort: string): string {
    if (effort.length === 0) {
      return ''
    }
    const model: ModelCatalogModel | undefined = this.findModel(provider, modelId)
    if (model !== undefined && model.reasoning !== undefined && model.reasoning.efforts !== undefined) {
      for (let i: number = 0; i < model.reasoning.efforts.length; i++) {
        if (model.reasoning.efforts[i].id === effort) {
          return effort
        }
      }
      if (model.reasoning.defaultEffort !== undefined) {
        return model.reasoning.defaultEffort
      }
      return ''
    }
    return effort
  }

  private effectiveDefaultWorkspaceId(): string {
    if (this.defaultWorkspaceChoice.length > 0) {
      for (let i: number = 0; i < this.workspaces.length; i++) {
        if (this.workspaces[i].id === this.defaultWorkspaceChoice) {
          return this.defaultWorkspaceChoice
        }
      }
    }
    return this.preferredWorkspaceId()
  }

  private effectiveDefaultPresetId(): string {
    if (this.defaultPresetChoice.length > 0) {
      const presets: AgentPresetOption[] = this.presetItems()
      for (let i: number = 0; i < presets.length; i++) {
        if (presets[i].id === this.defaultPresetChoice && presets[i].available !== false) {
          return this.defaultPresetChoice
        }
      }
    }
    return this.defaultPresetValue()
  }

  private effectiveDefaultPermission(): string {
    if (this.defaultPermissionChoice.length > 0) {
      const permissions: PermissionOption[] = this.permissionOptions()
      for (let i: number = 0; i < permissions.length; i++) {
        if (permissions[i].value === this.defaultPermissionChoice) {
          return this.defaultPermissionChoice
        }
      }
    }
    return this.defaultPermissionValue()
  }

  private effectiveDefaultModel(): ModelSelection {
    if (this.defaultModelProvider.length > 0 && this.defaultModelId.length > 0) {
      const model: ModelCatalogModel | undefined = this.findModel(this.defaultModelProvider, this.defaultModelId)
      if (model !== undefined) {
        const effort: string = this.normalizedStoredEffort(this.defaultModelProvider,
          this.defaultModelId, this.defaultModelEffort)
        return this.makeModelSelection(this.defaultModelProvider, this.defaultModelId, effort)
      }
    }
    return this.defaultModelSelection()
  }

  private ensureConversationSelections(): void {
    let workspaceExists: boolean = false
    for (let i: number = 0; i < this.workspaces.length; i++) {
      if (this.workspaces[i].id === this.newChatWorkspaceId) {
        workspaceExists = true
        break
      }
    }
    if (this.newChatWorkspaceId.length === 0 || !workspaceExists) {
      this.newChatWorkspaceId = this.effectiveDefaultWorkspaceId()
    }

    let presetExists: boolean = false
    const presets: AgentPresetOption[] = this.presetItems()
    for (let i: number = 0; i < presets.length; i++) {
      if (presets[i].id === this.newChatPresetId && presets[i].available !== false) {
        presetExists = true
        break
      }
    }
    if (!presetExists) {
      this.newChatPresetId = this.effectiveDefaultPresetId()
    }

    let permissionExists: boolean = false
    const permissions: PermissionOption[] = this.permissionOptions()
    for (let i: number = 0; i < permissions.length; i++) {
      if (permissions[i].value === this.newChatPermission) {
        permissionExists = true
        break
      }
    }
    if (!permissionExists) {
      this.newChatPermission = this.effectiveDefaultPermission()
    }

    const model: ModelCatalogModel | undefined = this.findModel(this.newChatModelProvider, this.newChatModelId)
    if (this.newChatModelProvider.length === 0 || this.newChatModelId.length === 0 || model === undefined) {
      const fallback: ModelSelection = this.effectiveDefaultModel()
      this.newChatModelProvider = fallback.provider
      this.newChatModelId = fallback.model
      this.newChatReasoningEffort = fallback.reasoningEffort !== undefined ? fallback.reasoningEffort : ''
      return
    }
    this.newChatReasoningEffort = this.normalizedStoredEffort(this.newChatModelProvider,
      this.newChatModelId, this.newChatReasoningEffort)
  }

  private resetNewChatSelections(): void {
    this.newChatWorkspaceId = this.effectiveDefaultWorkspaceId()
    this.newChatPresetId = this.effectiveDefaultPresetId()
    this.newChatPermission = this.effectiveDefaultPermission()
    const model: ModelSelection = this.effectiveDefaultModel()
    this.newChatModelProvider = model.provider
    this.newChatModelId = model.model
    this.newChatReasoningEffort = model.reasoningEffort !== undefined ? model.reasoningEffort : ''
  }

  private presetDisplayName(presetId: string): string {
    const items: AgentPresetOption[] = this.presetItems()
    for (let i: number = 0; i < items.length; i++) {
      if (items[i].id === presetId) {
        return items[i].name
      }
    }
    return presetId
  }

  private permissionDisplayName(value: string): string {
    if (value === 'workspace-write') {
      return this.t('工作区内写入', 'Workspace write')
    }
    if (value === 'danger-full-access') {
      return this.t('完全访问', 'Full access')
    }
    if (value === 'read-only') {
      return this.t('只读', 'Read-only')
    }
    if (value === 'auto') {
      return this.t('自动审查', 'Auto review')
    }
    if (value === 'custom') {
      return this.t('自定义', 'Custom')
    }
    const options: PermissionOption[] = this.permissionOptions()
    for (let i: number = 0; i < options.length; i++) {
      if (options[i].value === value && options[i].name.length > 0) {
        return options[i].name
      }
    }
    return value
  }

  private modelDisplayName(provider: string, modelId: string): string {
    const model: ModelCatalogModel | undefined = this.findModel(provider, modelId)
    if (model !== undefined && model.name.length > 0) {
      return model.name
    }
    return modelId
  }

  private modelEffortName(provider: string, modelId: string, effort: string): string {
    if (effort.length === 0) {
      return ''
    }
    const model: ModelCatalogModel | undefined = this.findModel(provider, modelId)
    if (model !== undefined && model.reasoning !== undefined && model.reasoning.efforts !== undefined) {
      for (let i: number = 0; i < model.reasoning.efforts.length; i++) {
        if (model.reasoning.efforts[i].id === effort) {
          return model.reasoning.efforts[i].name
        }
      }
    }
    return effort
  }

  private workspaceTitleForId(workspaceId: string): string {
    for (let i: number = 0; i < this.workspaces.length; i++) {
      if (this.workspaces[i].id === workspaceId) {
        return this.workspaces[i].title
      }
    }
    return ''
  }

  private newChatWorkspaceLabel(): string {
    const title: string = this.workspaceTitleForId(this.newChatWorkspaceId)
    return title.length > 0 ? title : this.t('选择工作区', 'Choose workspace')
  }

  private newChatPresetLabel(): string {
    const label: string = this.presetDisplayName(this.newChatPresetId)
    return label.length > 0 ? label : this.t('默认', 'Default')
  }

  private defaultWorkspaceLabel(): string {
    const title: string = this.workspaceTitleForId(this.effectiveDefaultWorkspaceId())
    return title.length > 0 ? title : this.t('选择工作区', 'Choose workspace')
  }

  private defaultPresetLabel(): string {
    const label: string = this.presetDisplayName(this.effectiveDefaultPresetId())
    return label.length > 0 ? label : this.t('默认', 'Default')
  }

  private defaultPermissionLabel(): string {
    const value: string = this.effectiveDefaultPermission()
    return value.length > 0 ? this.permissionDisplayName(value) : this.t('默认权限', 'Default permission')
  }

  private defaultModelLabel(): string {
    return this.modelSelectionLabel(this.effectiveDefaultModel())
  }

  private defaultModelNameLabel(): string {
    const selection: ModelSelection = this.effectiveDefaultModel()
    if (selection.provider.length === 0 || selection.model.length === 0) {
      return this.t('默认模型', 'Default model')
    }
    return this.modelDisplayName(selection.provider, selection.model)
  }

  private defaultReasoningEffortLabel(): string {
    const selection: ModelSelection = this.effectiveDefaultModel()
    const effort: string = selection.reasoningEffort !== undefined ? selection.reasoningEffort : ''
    if (effort.length === 0) {
      return this.t('默认', 'Default')
    }
    return this.modelEffortName(selection.provider, selection.model, effort)
  }

  private optionEntryLabel(kind: string): string {
    if (kind === 'workspace') {
      return this.newChatWorkspaceLabel()
    }
    if (kind === 'preset') {
      return this.newChatPresetLabel()
    }
    if (kind === 'model') {
      return this.currentModelLabel()
    }
    if (kind === 'permission') {
      return this.currentPermissionLabel()
    }
    return ''
  }

  private optionEntryHasIcon(kind: string): boolean {
    return kind === 'workspace' || kind === 'preset' || kind === 'permission'
  }

  private optionRowHasIcon(kind: string): boolean {
    return kind === 'permission' || kind === 'workspace'
  }

  private permissionGlyph(value: string): string {
    if (value === 'read-only') {
      return PERMISSION_READ_ONLY
    }
    if (value === 'workspace-write') {
      return PERMISSION_WORKSPACE_WRITE
    }
    if (value === 'danger-full-access') {
      return PERMISSION_FULL_ACCESS
    }
    if (value === 'auto') {
      return PERMISSION_AUTO_REVIEW
    }
    return PERMISSION_NEUTRAL
  }

  private scaledGlyph(key: string, commands: string, size: number): string {
    const cacheKey: string = key + ':' + size
    const cached: string | undefined = this.glyphCache.get(cacheKey)
    if (cached !== undefined) {
      return cached
    }
    const factor: number = vp2px(size) / 16
    const scaled: string = commands.replace(/-?\d+(?:\.\d+)?/g, (token: string): string => {
      return (parseFloat(token) * factor).toFixed(2)
    })
    this.glyphCache.set(cacheKey, scaled)
    return scaled
  }

  private optionEntryMaxWidth(kind: string): string {
    if (kind === 'workspace') {
      return '220vp'
    }
    if (kind === 'preset') {
      return '180vp'
    }
    if (kind === 'permission') {
      return '26%'
    }
    if (kind === 'model') {
      return '38%'
    }
    return '160vp'
  }

  private activeSessionInfo(): SessionInfo | undefined {
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === this.activeSessionId) {
        return this.sessions[i]
      }
    }
    return undefined
  }

  private currentModelSelection(): ModelSelection {
    if (this.activeSessionId.length > 0) {
      const session: SessionInfo | undefined = this.activeSessionInfo()
      if (session !== undefined && session.model !== undefined) {
        return session.model
      }
      return this.defaultModelSelection()
    }
    return this.makeModelSelection(this.newChatModelProvider, this.newChatModelId, this.newChatReasoningEffort)
  }

  private currentModelLabel(): string {
    return this.modelSelectionLabel(this.currentModelSelection())
  }

  private currentModelNameLabel(): string {
    const selection: ModelSelection = this.currentModelSelection()
    if (selection.provider.length === 0 || selection.model.length === 0) {
      return this.t('默认模型', 'Default model')
    }
    return this.modelDisplayName(selection.provider, selection.model)
  }

  private currentReasoningEffortValue(): string {
    const selection: ModelSelection = this.currentModelSelection()
    if (selection.provider.length === 0 || selection.model.length === 0) {
      return ''
    }
    return selection.reasoningEffort !== undefined ? selection.reasoningEffort : ''
  }

  private currentReasoningEffortLabel(): string {
    const selection: ModelSelection = this.currentModelSelection()
    if (selection.provider.length === 0 || selection.model.length === 0) {
      return this.t('默认', 'Default')
    }
    const effort: string = this.currentReasoningEffortValue()
    if (effort.length === 0) {
      return this.t('默认', 'Default')
    }
    return this.modelEffortName(selection.provider, selection.model, effort)
  }

  private currentReasoningEfforts(): ModelReasoningEffort[] {
    const selection: ModelSelection = this.currentModelSelection()
    if (selection.provider.length === 0 || selection.model.length === 0) {
      return []
    }
    return this.modelEffortsFor(selection.provider, selection.model)
  }

  private modelSelectionLabel(selection: ModelSelection): string {
    if (selection.provider.length === 0 || selection.model.length === 0) {
      return this.t('默认模型', 'Default model')
    }
    let label: string = this.modelDisplayName(selection.provider, selection.model)
    const effort: string = selection.reasoningEffort !== undefined ? selection.reasoningEffort : ''
    const effortName: string = this.modelEffortName(selection.provider, selection.model, effort)
    if (effortName.length > 0) {
      label = label + ' · ' + effortName
    }
    return label
  }

  private currentPermissionValue(): string {
    if (this.activeSessionId.length > 0) {
      const session: SessionInfo | undefined = this.activeSessionInfo()
      if (session !== undefined && session.permission !== undefined) {
        return session.permission
      }
      return this.defaultPermissionValue()
    }
    return this.newChatPermission
  }

  private currentPermissionLabel(): string {
    const value: string = this.currentPermissionValue()
    return value.length > 0 ? this.permissionDisplayName(value) : this.t('默认权限', 'Default permission')
  }

  private openConversationOptionPage(kind: string): void {
    if (this.client === null || this.chatOptionBusy) {
      return
    }
    if (this.chatOptionPopupVisible && this.chatOptionPopupKind === kind) {
      this.closeChatOptionPopup()
      return
    }
    this.chatOptionPendingPage = ''
    this.chatOptionAnchorTapKind = ''
    this.chatOptionPopupKind = kind
    this.chatOptionPopupPage = 'main'
    this.chatOptionError = ''
    this.chatOptionPopupVisible = true
    if (!this.conversationOptionsLoaded) {
      this.loadConversationOptions()
    }
  }

  private closeChatOptionPopup(): void {
    this.chatOptionPendingPage = ''
    this.chatOptionAnchorTapKind = ''
    this.chatOptionPopupVisible = false
    this.chatOptionPopupKind = ''
    this.chatOptionPopupPage = 'main'
    this.chatOptionError = ''
  }

  private onOptionEntryTap(kind: string): void {
    // Tapping the entry that owns the open popup dismisses it; autoCancel may
    // hide the popup before onClick runs, so remember the touch-down state and
    // never reopen from the same tap.
    const suppressReopen: boolean = this.chatOptionAnchorTapKind === kind
    this.chatOptionAnchorTapKind = ''
    if (suppressReopen) {
      if (this.chatOptionPopupVisible && this.chatOptionPopupKind === kind) {
        this.closeChatOptionPopup()
      }
      return
    }
    this.openConversationOptionPage(kind)
  }

  private switchChatOptionPage(page: string): void {
    if (this.chatOptionBusy || this.chatOptionPopupKind !== 'model') {
      return
    }
    if (this.chatOptionPopupPage === page) {
      return
    }
    // Fade the current popup out; its hide event then fades the new page in
    // through the same anchor, so switching never hard-cuts or races a timer.
    this.chatOptionError = ''
    this.chatOptionPendingPage = page
    this.chatOptionPopupVisible = false
  }

  private onChatOptionPopupStateChange(event: PopupStateChangeParam, kind: string): void {
    if (event.isVisible) {
      return
    }
    if (this.chatOptionPopupKind !== kind) {
      return
    }
    if (this.chatOptionPendingPage.length > 0) {
      const next: string = this.chatOptionPendingPage
      this.chatOptionPendingPage = ''
      this.chatOptionPopupPage = next
      this.chatOptionPopupVisible = true
      return
    }
    if (this.chatOptionPopupVisible) {
      this.chatOptionPopupVisible = false
      this.chatOptionPopupKind = ''
      this.chatOptionPopupPage = 'main'
      this.chatOptionError = ''
    }
  }

  private presetOptionDetail(preset: AgentPresetOption): string {
    const description: string = preset.description !== undefined ? preset.description : ''
    if (preset.isDefault === true) {
      return description.length > 0 ? this.t('默认', 'Default') + ' · ' + description : this.t('默认', 'Default')
    }
    return description
  }

  private onOptionsChoice(kind: string, value: string): void {
    if (this.chatOptionBusy) {
      return
    }
    if (kind === 'workspace') {
      this.newChatWorkspaceId = value
      this.closeChatOptionPopup()
    } else if (kind === 'preset') {
      this.newChatPresetId = value
      this.closeChatOptionPopup()
    } else if (kind === 'permission') {
      if (value === this.currentPermissionValue()) {
        this.closeChatOptionPopup()
        return
      }
      this.requestPermissionChoice(value)
    } else if (kind === 'effort') {
      this.chooseModelEffort(value)
    }
  }

  private updateSessionOptionsInList(sessionId: string, model?: ModelSelection, permission?: string): void {
    const next: SessionInfo[] = []
    for (let i: number = 0; i < this.sessions.length; i++) {
      const item: SessionInfo = this.sessions[i]
      if (item.id !== sessionId) {
        next.push(item)
        continue
      }
      const updated: SessionInfo = {
        id: item.id,
        title: item.title,
        workspaceId: item.workspaceId,
        running: item.running,
        updatedAt: item.updatedAt
      }
      if (item.preset !== undefined) updated.preset = item.preset
      if (item.presetSelectable !== undefined) updated.presetSelectable = item.presetSelectable
      const nextModel: ModelSelection | undefined = model !== undefined ? model : item.model
      if (nextModel !== undefined) updated.model = nextModel
      const nextPermission: string | undefined = permission !== undefined ? permission : item.permission
      if (nextPermission !== undefined) updated.permission = nextPermission
      next.push(updated)
    }
    this.sessions = next
  }

  private async commitModelSelection(selection: ModelSelection): Promise<void> {
    if (this.activeSessionId.length === 0) {
      this.newChatModelProvider = selection.provider
      this.newChatModelId = selection.model
      this.newChatReasoningEffort = selection.reasoningEffort !== undefined ? selection.reasoningEffort : ''
      this.closeChatOptionPopup()
      return
    }
    if (this.chatOptionBusy || this.client === null) {
      return
    }
    const sessionId: string = this.activeSessionId
    this.chatOptionBusy = true
    this.chatOptionError = ''
    try {
      const result = await this.client.updateSessionModel(sessionId, selection)
      const selected: ModelSelection = result.model !== undefined ? result.model : selection
      this.updateSessionOptionsInList(sessionId, selected, undefined)
      this.closeChatOptionPopup()
    } catch (e) {
      this.chatOptionError = this.gatewayErrorMessage(e as Error)
    } finally {
      this.chatOptionBusy = false
    }
  }

  private async chooseModelOption(provider: string, modelId: string): Promise<void> {
    if (this.chatOptionBusy) {
      return
    }
    const current: ModelSelection = this.currentModelSelection()
    if (current.provider === provider && current.model === modelId) {
      this.closeChatOptionPopup()
      return
    }
    let effort: string = ''
    const model: ModelCatalogModel | undefined = this.findModel(provider, modelId)
    if (model !== undefined && model.reasoning !== undefined && model.reasoning.defaultEffort !== undefined) {
      effort = this.normalizedStoredEffort(provider, modelId, model.reasoning.defaultEffort)
    }
    await this.commitModelSelection(this.makeModelSelection(provider, modelId, effort))
  }

  private async chooseModelEffort(effort: string): Promise<void> {
    if (this.chatOptionBusy) {
      return
    }
    const current: ModelSelection = this.currentModelSelection()
    if (current.provider.length === 0 || current.model.length === 0) {
      return
    }
    if (effort === this.currentReasoningEffortValue()) {
      this.closeChatOptionPopup()
      return
    }
    await this.commitModelSelection(this.makeModelSelection(current.provider, current.model, effort))
  }

  private modelChoiceSelected(provider: string, modelId: string): boolean {
    const current: ModelSelection = this.currentModelSelection()
    return current.provider === provider && current.model === modelId
  }

  private permissionNeedsConfirm(value: string): boolean {
    return value === 'danger-full-access' || value === 'auto'
  }

  private requestPermissionChoice(value: string): void {
    if (this.chatOptionBusy) {
      return
    }
    if (!this.permissionNeedsConfirm(value)) {
      this.commitPermissionSelection(value)
      return
    }
    const auto: boolean = value === 'auto'
    AlertDialog.show({
      title: auto ? this.t('启用自动审查？', 'Enable automatic review?') : this.t('启用完全访问？', 'Enable full access?'),
      message: auto
        ? this.t('DSH 会自动审查工具调用：通过的直接运行，未通过的会请求你确认。建议只在可信任务中启用。',
          'DSH reviews tool calls automatically: approved calls run immediately; others ask for your confirmation. Enable it only for trusted tasks.')
        : this.t('DSH 将可以访问工作区之外的文件，并且不再逐项请求批准。仅在你信任当前任务时启用。',
          'DSH will be able to access files outside the workspace and will not ask for approval each time. Enable it only for tasks you trust.'),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: this.t('取消', 'Cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: this.t('允许', 'Allow'),
        action: () => {
          this.commitPermissionSelection(value)
        }
      }
    })
  }

  private async commitPermissionSelection(value: string): Promise<void> {
    if (this.activeSessionId.length === 0) {
      this.newChatPermission = value
      this.closeChatOptionPopup()
      return
    }
    if (this.chatOptionBusy || this.client === null) {
      return
    }
    const sessionId: string = this.activeSessionId
    this.chatOptionBusy = true
    this.chatOptionError = ''
    try {
      const result = await this.client.updateSessionPermission(sessionId, value)
      const selected: string = result.permission !== undefined ? result.permission : value
      this.updateSessionOptionsInList(sessionId, undefined, selected)
      this.closeChatOptionPopup()
    } catch (e) {
      this.chatOptionError = this.gatewayErrorMessage(e as Error)
    } finally {
      this.chatOptionBusy = false
    }
  }

  private optionValueSelected(kind: string, value: string, mode: string): boolean {
    if (mode === 'defaults') {
      if (kind === 'workspace') {
        return value === this.effectiveDefaultWorkspaceId()
      }
      if (kind === 'preset') {
        return value === this.effectiveDefaultPresetId()
      }
      if (kind === 'permission') {
        return value === this.effectiveDefaultPermission()
      }
      return false
    }
    if (kind === 'workspace') {
      return value === this.newChatWorkspaceId
    }
    if (kind === 'preset') {
      return value === this.newChatPresetId
    }
    if (kind === 'permission') {
      return value === this.currentPermissionValue()
    }
    return false
  }

  private modelChoiceSelectedFor(provider: string, modelId: string, mode: string): boolean {
    if (mode === 'defaults') {
      const current: ModelSelection = this.effectiveDefaultModel()
      return current.provider === provider && current.model === modelId
    }
    return this.modelChoiceSelected(provider, modelId)
  }

  private modelEffortSelected(effort: string, mode: string): boolean {
    if (mode === 'defaults') {
      return this.settingsModelDraftEffort === effort
    }
    return this.currentReasoningEffortValue() === effort
  }

  private optionPickerBusy(mode: string): boolean {
    return mode === 'defaults' ? this.settingsDefaultsBusy : this.chatOptionBusy
  }

  private modelEffortsFor(provider: string, modelId: string): ModelReasoningEffort[] {
    const model: ModelCatalogModel | undefined = this.findModel(provider, modelId)
    if (model !== undefined && model.reasoning !== undefined && model.reasoning.efforts !== undefined) {
      return model.reasoning.efforts
    }
    return []
  }

  private settingsModelDraftEfforts(): ModelReasoningEffort[] {
    return this.modelEffortsFor(this.settingsModelDraftProvider, this.settingsModelDraftId)
  }

  private openSettingsDefaults(): void {
    this.showAppearanceMenu = false
    this.settingsPage = 'defaults'
    this.settingsDefaultsPage = 'main'
    this.settingsDefaultsError = ''
    if (!this.conversationOptionsLoaded) {
      this.loadConversationOptions()
    }
  }

  private openSettingsDefaultsPicker(page: string): void {
    this.settingsDefaultsError = ''
    this.settingsDefaultsPage = page
    if (!this.conversationOptionsLoaded) {
      this.loadConversationOptions()
    }
  }

  private settingsDefaultsBack(): void {
    if (this.settingsDefaultsBusy) {
      return
    }
    this.settingsDefaultsError = ''
    this.settingsDefaultsPage = 'main'
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private async saveDefaultString(key: string, value: string, kind: string): Promise<void> {
    if (this.settingsDefaultsBusy) {
      return
    }
    this.settingsDefaultsBusy = true
    this.settingsDefaultsError = ''
    try {
      await this.store.setString(key, value)
      if (kind === 'workspace') {
        this.defaultWorkspaceChoice = value
        this.newChatWorkspaceId = value
      } else if (kind === 'preset') {
        this.defaultPresetChoice = value
        this.newChatPresetId = value
      } else if (kind === 'permission') {
        this.defaultPermissionChoice = value
        this.newChatPermission = value
      }
      if (this.settingsChoicePopupVisible) {
        this.settingsChoicePopupVisible = false
        this.settingsChoicePopupKind = ''
        this.settingsChoiceAnchorTapKind = ''
      } else {
        this.settingsDefaultsPage = 'main'
      }
    } catch (e) {
      this.settingsDefaultsError = this.t('无法保存默认设置：', 'Could not save defaults: ') +
        (e as Error).message
    } finally {
      this.settingsDefaultsBusy = false
    }
  }

  private onDefaultOptionsChoice(kind: string, value: string): void {
    if (this.settingsDefaultsBusy) {
      return
    }
    if (kind === 'workspace') {
      this.saveDefaultString('defaultWorkspaceChoice', value, 'workspace')
    } else if (kind === 'preset') {
      this.saveDefaultString('defaultPresetChoice', value, 'preset')
    } else if (kind === 'permission') {
      this.requestDefaultPermissionChoice(value)
    } else if (kind === 'effort') {
      this.commitDefaultModelEffort(value)
    }
  }

  private requestDefaultPermissionChoice(value: string): void {
    if (this.settingsDefaultsBusy) {
      return
    }
    if (!this.permissionNeedsConfirm(value)) {
      this.saveDefaultString('defaultPermissionChoice', value, 'permission')
      return
    }
    const auto: boolean = value === 'auto'
    AlertDialog.show({
      title: auto ? this.t('启用自动审查？', 'Enable automatic review?') : this.t('启用完全访问？', 'Enable full access?'),
      message: auto
        ? this.t('DSH 会自动审查工具调用：通过的直接运行，未通过的会请求你确认。建议只在可信任务中启用。',
          'DSH reviews tool calls automatically: approved calls run immediately; others ask for your confirmation. Enable it only for trusted tasks.')
        : this.t('DSH 将可以访问工作区之外的文件，并且不再逐项请求批准。仅在你信任当前任务时启用。',
          'DSH will be able to access files outside the workspace and will not ask for approval each time. Enable it only for tasks you trust.'),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: this.t('取消', 'Cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: this.t('允许', 'Allow'),
        action: () => {
          this.saveDefaultString('defaultPermissionChoice', value, 'permission')
        }
      }
    })
  }

  private async chooseDefaultModelOption(provider: string, modelId: string, name: string): Promise<void> {
    if (this.settingsDefaultsBusy) {
      return
    }
    this.settingsModelDraftProvider = provider
    this.settingsModelDraftId = modelId
    this.settingsModelDraftName = name
    const efforts: ModelReasoningEffort[] = this.modelEffortsFor(provider, modelId)
    if (efforts.length > 0) {
      const model: ModelCatalogModel | undefined = this.findModel(provider, modelId)
      let effort: string = ''
      if (model !== undefined && model.reasoning !== undefined && model.reasoning.defaultEffort !== undefined) {
        effort = model.reasoning.defaultEffort
      }
      this.settingsModelDraftEffort = effort
      this.settingsDefaultsError = ''
      if (this.settingsModelPopupVisible) {
        this.settingsModelPopupPage = 'effort'
      } else {
        this.settingsDefaultsPage = 'effort'
      }
      return
    }
    await this.saveDefaultModel(this.makeModelSelection(provider, modelId, ''))
  }

  private commitDefaultModelEffort(effort: string): void {
    if (this.settingsModelDraftProvider.length === 0 || this.settingsModelDraftId.length === 0) {
      return
    }
    this.saveDefaultModel(this.makeModelSelection(this.settingsModelDraftProvider,
      this.settingsModelDraftId, effort))
  }

  private async saveDefaultModel(selection: ModelSelection): Promise<void> {
    if (this.settingsDefaultsBusy) {
      return
    }
    this.settingsDefaultsBusy = true
    this.settingsDefaultsError = ''
    const effort: string = selection.reasoningEffort !== undefined ? selection.reasoningEffort : ''
    try {
      await this.store.setString('defaultModelProvider', selection.provider)
      await this.store.setString('defaultModelId', selection.model)
      await this.store.setString('defaultModelEffort', effort)
      this.defaultModelProvider = selection.provider
      this.defaultModelId = selection.model
      this.defaultModelEffort = effort
      this.newChatModelProvider = selection.provider
      this.newChatModelId = selection.model
      this.newChatReasoningEffort = effort
      if (this.settingsModelPopupVisible) {
        this.settingsModelPopupVisible = false
        this.settingsModelPopupPage = 'main'
      } else {
        this.settingsDefaultsPage = 'main'
      }
    } catch (e) {
      this.settingsDefaultsError = this.t('无法保存默认设置：', 'Could not save defaults: ') +
        (e as Error).message
    } finally {
      this.settingsDefaultsBusy = false
    }
  }

  private openWorkspaceEditor(workspaceId: string): void {
    let target: WorkspaceInfo | undefined = undefined
    for (let i: number = 0; i < this.workspaces.length; i++) {
      if (this.workspaces[i].id === workspaceId) {
        target = this.workspaces[i]
        break
      }
    }
    if (target === undefined) {
      return
    }
    this.closeRowMenu()
    this.clearRowLongPress()
    this.editingWorkspaceId = workspaceId
    this.editingWorkspaceTitleDraft = target.title
    const paths: string[] = target.paths !== undefined && target.paths.length > 0 ?
      target.paths.slice() : [target.path]
    this.editingWorkspacePaths = paths
    this.editingWorkspaceNewPath = ''
    this.editingWorkspaceIsDefault = target.isDefault === true
    this.editingWorkspaceError = ''
    this.editingWorkspaceBusy = false
    setTimeout(() => {
      if (this.editingWorkspaceId.length > 0) {
        try {
          this.getUIContext().getFocusController().requestFocus('workspace-edit-title')
        } catch (e) {
        }
      }
    }, 120)
  }

  private closeWorkspaceEditor(): void {
    if (this.editingWorkspaceBusy) {
      return
    }
    this.editingWorkspaceId = ''
    this.editingWorkspaceTitleDraft = ''
    this.editingWorkspacePaths = []
    this.editingWorkspaceNewPath = ''
    this.editingWorkspaceIsDefault = false
    this.editingWorkspaceError = ''
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private addEditingWorkspacePath(rawPath: string): void {
    if (this.editingWorkspaceBusy) {
      return
    }
    const value: string = rawPath.trim()
    if (value.length === 0) {
      this.editingWorkspaceError = this.t('请输入文件夹路径', 'Enter a folder path')
      return
    }
    for (let i: number = 0; i < this.editingWorkspacePaths.length; i++) {
      if (this.editingWorkspacePaths[i] === value) {
        this.editingWorkspaceError = this.t('该文件夹已在列表中', 'This folder is already in the list')
        return
      }
    }
    const next: string[] = this.editingWorkspacePaths.slice()
    next.push(value)
    this.editingWorkspacePaths = next
    this.editingWorkspaceNewPath = ''
    this.editingWorkspaceError = ''
  }

  private moveEditingWorkspacePath(from: number, to: number): void {
    if (this.editingWorkspaceBusy || this.editingWorkspaceIsDefault) {
      return
    }
    const length: number = this.editingWorkspacePaths.length
    if (from < 0 || from >= length || to < 0 || to >= length || from === to) {
      return
    }
    const next: string[] = this.editingWorkspacePaths.slice()
    const moved: string[] = next.splice(from, 1)
    next.splice(to, 0, moved[0])
    this.editingWorkspacePaths = next
    this.editingWorkspaceError = ''
  }

  private removeEditingWorkspacePath(index: number): void {
    if (this.editingWorkspaceBusy || index < 0 || index >= this.editingWorkspacePaths.length) {
      return
    }
    if (this.editingWorkspaceIsDefault && index === 0) {
      return
    }
    const next: string[] = []
    for (let i: number = 0; i < this.editingWorkspacePaths.length; i++) {
      if (i !== index) {
        next.push(this.editingWorkspacePaths[i])
      }
    }
    this.editingWorkspacePaths = next
    this.editingWorkspaceError = ''
  }

  private promoteEditingWorkspacePath(index: number): void {
    if (this.editingWorkspaceBusy || this.editingWorkspaceIsDefault ||
      index <= 0 || index >= this.editingWorkspacePaths.length) {
      return
    }
    const next: string[] = [this.editingWorkspacePaths[index]]
    for (let i: number = 0; i < this.editingWorkspacePaths.length; i++) {
      if (i !== index) {
        next.push(this.editingWorkspacePaths[i])
      }
    }
    this.editingWorkspacePaths = next
    this.editingWorkspaceError = ''
  }

  private async submitWorkspaceEdit(): Promise<void> {
    if (this.editingWorkspaceBusy || this.client === null || this.editingWorkspaceId.length === 0) {
      return
    }
    const title: string = this.editingWorkspaceTitleDraft.trim()
    if (title.length === 0) {
      this.editingWorkspaceError = this.t('工作区名称不能为空', 'The workspace name cannot be empty')
      return
    }
    if (this.editingWorkspacePaths.length === 0) {
      this.editingWorkspaceError = this.t('工作区至少需要一个文件夹',
        'A workspace needs at least one folder.')
      return
    }
    const workspaceId: string = this.editingWorkspaceId
    this.editingWorkspaceBusy = true
    this.editingWorkspaceError = ''
    try {
      await this.client.editWorkspace(workspaceId, title, this.editingWorkspacePaths)
      this.editingWorkspaceBusy = false
      this.closeWorkspaceEditor()
      await this.refreshBootstrap(false)
      promptAction.showToast({
        message: this.t('已保存工作区', 'Workspace saved'),
        duration: 1800
      })
    } catch (e) {
      this.editingWorkspaceBusy = false
      this.editingWorkspaceError = this.gatewayErrorMessage(e as Error)
    }
  }

  private openFolderBrowser(target: string, initialPath: string): void {
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
    this.folderBrowserTarget = target
    this.showFolderBrowser = true
    this.folderBrowserPath = ''
    this.folderBrowserEditingPath = false
    this.folderBrowserPathDraft = ''
    this.folderBrowserParent = ''
    this.folderBrowserRoots = []
    this.folderBrowserEntries = []
    this.folderBrowserError = ''
    this.folderBrowserLoading = false
    this.folderBrowserTotal = 0
    this.folderBrowserTruncated = false
    this.openFolderBrowserAt(initialPath.trim())
  }

  private async openFolderBrowserAt(initialPath: string): Promise<void> {
    const initialOk: boolean = await this.loadFolderDirectory(initialPath)
    if (!initialOk && initialPath.length > 0) {
      const fallbackOk: boolean = await this.loadFolderDirectory('')
      if (fallbackOk) {
        this.folderBrowserError = this.t('无法打开输入的路径，已显示主目录',
          'Could not open that path. Showing your home folder.')
      }
    }
  }

  private async loadFolderDirectory(pathValue: string, keepOnFailure: boolean = false): Promise<boolean> {
    this.folderBrowserRequestId++
    const requestId: number = this.folderBrowserRequestId
    this.folderBrowserLoading = true
    this.folderBrowserError = ''
    try {
      if (this.client === null) {
        throw new Error(this.t('电脑未连接', 'Computer is not connected'))
      }
      const result = await this.client.listDirectories(pathValue)
      if (requestId !== this.folderBrowserRequestId) {
        return false
      }
      this.folderBrowserPath = result.path !== undefined ? result.path : pathValue
      this.folderBrowserParent = result.parent !== undefined && result.parent !== null ? result.parent : ''
      this.folderBrowserRoots = result.roots !== undefined ? result.roots : []
      this.folderBrowserEntries = result.entries !== undefined ? result.entries : []
      this.folderBrowserTotal = result.total !== undefined ? result.total : 0
      this.folderBrowserTruncated = result.truncated === true
      if (this.folderBrowserEditingPath) {
        this.folderBrowserEditingPath = false
        this.folderBrowserPathDraft = ''
        try {
          this.getUIContext().getFocusController().clearFocus()
        } catch (e) {
        }
      }
      return true
    } catch (e) {
      if (requestId !== this.folderBrowserRequestId) {
        return false
      }
      this.folderBrowserError = this.gatewayErrorMessage(e as Error)
      if (!keepOnFailure) {
        this.folderBrowserEntries = []
        this.folderBrowserParent = ''
        this.folderBrowserTotal = 0
        this.folderBrowserTruncated = false
      }
      return false
    } finally {
      if (requestId === this.folderBrowserRequestId) {
        this.folderBrowserLoading = false
      }
    }
  }

  private clearFolderBrowserState(): void {
    this.folderBrowserTarget = ''
    this.folderBrowserPath = ''
    this.folderBrowserEditingPath = false
    this.folderBrowserPathDraft = ''
    this.folderBrowserParent = ''
    this.folderBrowserRoots = []
    this.folderBrowserEntries = []
    this.folderBrowserError = ''
    this.folderBrowserLoading = false
    this.folderBrowserTotal = 0
    this.folderBrowserTruncated = false
  }

  private beginFolderBrowserPathEdit(): void {
    if (this.folderBrowserLoading) {
      return
    }
    this.folderBrowserPathDraft = this.folderBrowserPath
    this.folderBrowserEditingPath = true
    this.folderBrowserError = ''
    setTimeout(() => {
      if (this.showFolderBrowser && this.folderBrowserEditingPath) {
        try {
          this.getUIContext().getFocusController().requestFocus('folder-browser-path-input')
        } catch (e) {
        }
      }
    }, 80)
  }

  private cancelFolderBrowserPathEdit(): void {
    this.folderBrowserEditingPath = false
    this.folderBrowserPathDraft = ''
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private async submitFolderBrowserPath(): Promise<void> {
    if (this.folderBrowserLoading) {
      return
    }
    const requested: string = this.folderBrowserPathDraft.trim()
    if (requested.length === 0) {
      this.folderBrowserError = this.t('请输入电脑上的目录路径',
        'Enter a directory path on your computer')
      return
    }
    this.folderBrowserPathDraft = requested
    await this.loadFolderDirectory(requested, true)
  }

  private closeFolderBrowser(): void {
    this.folderBrowserRequestId++
    this.showFolderBrowser = false
    this.clearFolderBrowserState()
  }

  private chooseFolderBrowserCurrent(): void {
    if (this.folderBrowserLoading || this.folderBrowserPath.length === 0) {
      return
    }
    const target: string = this.folderBrowserTarget
    const selectedPath: string = this.folderBrowserPath
    this.folderBrowserRequestId++
    this.showFolderBrowser = false
    this.clearFolderBrowserState()
    if (target === 'add') {
      this.workspacePathDraft = selectedPath
      this.workspaceAddError = ''
      if (!this.showAddWorkspace) {
        this.showAddWorkspace = true
        setTimeout(() => {
          if (this.showAddWorkspace) {
            try {
              this.getUIContext().getFocusController().requestFocus('workspace-title-input')
            } catch (e) {
            }
          }
        }, 120)
      }
    } else if (target === 'edit') {
      this.addEditingWorkspacePath(selectedPath)
    }
  }

  private folderBrowserRootLabel(root: DirectoryRoot): string {
    if (root.kind === 'home') {
      return this.t('主目录', 'Home')
    }
    return root.name
  }

  private async selectLauncherIcon(style: string): Promise<void> {
    if (this.launcherIconBusy || style === this.launcherIconStyle) {
      return
    }
    this.launcherIconBusy = true
    this.launcherIconError = ''
    try {
      await bundleManager.setAlternateIcon(style)
      this.launcherIconStyle = style
      await this.store.setString('launcherIconStyle', style)
      promptAction.showToast({
        message: style === 'dark' ? this.t('已切换到 Dark 图标', 'Switched to the Dark icon') :
          this.t('已切换到 Light 图标', 'Switched to the Light icon'),
        duration: 1600
      })
    } catch (e) {
      this.launcherIconError = this.t('无法更换应用图标：', 'Could not change the app icon: ') +
        (e as Error).message
    } finally {
      this.launcherIconBusy = false
    }
  }

  private launcherIconLabel(): string {
    return this.launcherIconStyle === 'dark' ? this.t('深海夜光', 'Deep sea') :
      this.t('雾蓝柔光', 'Mist blue')
  }

  private isSessionArchived(sessionId: string): boolean {
    return this.archivedSessionIds.indexOf(sessionId) >= 0
  }

  private isSessionPinned(sessionId: string): boolean {
    return this.pinnedSessionIds.indexOf(sessionId) >= 0
  }

  private isSessionRunning(sessionId: string): boolean {
    const session: SessionInfo | undefined = this.sessionById(sessionId)
    return session !== undefined && session.running
  }

  private sessionTitleForRow(sessionId: string, fallback: string): string {
    const session: SessionInfo | undefined = this.sessionById(sessionId)
    return session !== undefined ? session.title : fallback
  }

  private sessionById(sessionId: string): SessionInfo | undefined {
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === sessionId) {
        return this.sessions[i]
      }
    }
    return undefined
  }

  private workspaceTitleById(workspaceId: string): string {
    for (let i: number = 0; i < this.workspaces.length; i++) {
      if (this.workspaces[i].id === workspaceId) {
        return this.workspaces[i].title
      }
    }
    return ''
  }

  private relativeTime(timestamp: number): string {
    if (timestamp <= 0) {
      return ''
    }
    const diff: number = Date.now() - timestamp
    if (diff < 60 * 1000) {
      return this.t('刚刚', 'Just now')
    }
    if (diff < 60 * 60 * 1000) {
      return Math.floor(diff / 60000) + this.t(' 分钟前', ' min ago')
    }
    if (diff < 24 * 60 * 60 * 1000) {
      return Math.floor(diff / 3600000) + this.t(' 小时前', ' hr ago')
    }
    const date: Date = new Date(timestamp)
    const language: string = this.resolvedLanguage()
    if (language === 'zh' || language === 'ja') {
      return (date.getMonth() + 1) + '月' + date.getDate() + '日'
    }
    if (language === 'en') {
      return (date.getMonth() + 1) + '/' + date.getDate()
    }
    return (date.getMonth() + 1) + '/' + date.getDate()
  }

  private updateSessionMeta(sessionId: string, title: string, running: boolean, updatedAt: number): void {
    let next: SessionInfo[] = []
    let found: boolean = false
    for (let i: number = 0; i < this.sessions.length; i++) {
      const item: SessionInfo = this.sessions[i]
      if (item.id === sessionId) {
        found = true
        next.push({
          id: item.id,
          title: title.length > 0 ? title : item.title,
          workspaceId: item.workspaceId,
          running: running,
          updatedAt: updatedAt > 0 ? updatedAt : item.updatedAt,
          preset: item.preset,
          model: item.model,
          permission: item.permission,
          presetSelectable: item.presetSelectable
        })
      } else {
        next.push(item)
      }
    }
    if (!found && title.length > 0) {
      next.unshift({
        id: sessionId,
        title: title,
        workspaceId: this.activeWorkspaceId.length > 0 ? this.activeWorkspaceId : this.preferredWorkspaceId(),
        running: running,
        updatedAt: updatedAt > 0 ? updatedAt : Date.now()
      })
    }
    next.sort((a: SessionInfo, b: SessionInfo): number => b.updatedAt - a.updatedAt)
    this.sessions = next
  }

  private newChat(): void {
    if (this.queueBlocksNavigation()) {
      return
    }
    this.stopStream()
    this.resetSidebarModes()
    this.currentPage = 'chat'
    this.activeSessionId = ''
    this.activeSessionTitle = ''
    this.activeWorkspaceId = this.preferredWorkspaceId()
    this.messages = []
    this.liveText = ''
    this.liveReasoning = ''
    this.running = false
    this.inputText = ''
    this.pendingImages = []
    this.errorBanner = ''
    this.showScrollToBottom = false
    this.localRequestImages.clear()
    this.resetNewChatSelections()
  }

  private openSession(session: SessionInfo): void {
    if (this.queueBlocksNavigation()) {
      return
    }
    this.stopStream()
    this.resetSidebarModes()
    this.currentPage = 'chat'
    this.activeSessionId = session.id
    this.activeSessionTitle = session.title
    this.activeWorkspaceId = session.workspaceId
    this.messages = []
    this.liveText = ''
    this.liveReasoning = ''
    this.showReasoning = false
    this.expandedTraceIds = []
    this.running = session.running
    this.errorBanner = ''
    this.showScrollToBottom = false
    this.localRequestImages.clear()
    this.startStream(session.id)
  }

  private leaveChat(): void {
    this.stopStream()
    this.currentPage = 'home'
    this.liveText = ''
    this.liveReasoning = ''
    this.refreshBootstrap(false)
  }

  private stopStream(): void {
    this.streamGeneration++
    this.streamSessionId = ''
    this.streamBytes = []
    if (this.reconnectTimer >= 0) {
      clearTimeout(this.reconnectTimer)
      this.reconnectTimer = -1
    }
    if (this.streamRequest !== null) {
      try {
        this.streamRequest.destroy()
      } catch (e) {
        // The request is already gone.
      }
      this.streamRequest = null
    }
  }

  private startStream(sessionId: string): void {
    this.stopStream()
    this.streamSessionId = sessionId
    const generation: number = this.streamGeneration
    this.openStreamConnection(sessionId, generation)
  }

  private openStreamConnection(sessionId: string, generation: number): void {
    const client: GatewayClient | null = this.client
    if (client === null || this.streamGeneration !== generation) {
      return
    }
    if (this.streamRequest !== null) {
      try {
        this.streamRequest.destroy()
      } catch (e) {
      }
      this.streamRequest = null
    }
    this.streamBytes = []
    const request: http.HttpRequest = http.createHttp()
    this.streamRequest = request
    request.on('dataReceive', (data: ArrayBuffer) => {
      if (this.streamGeneration === generation && this.streamSessionId === sessionId) {
        this.consumeStreamBytes(data)
      }
    })
    request.on('dataEnd', () => {
      if (this.streamGeneration === generation && this.streamSessionId === sessionId) {
        this.scheduleReconnect(sessionId, generation)
      }
    })
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      header: client.authHeader(),
      connectTimeout: 8000,
      readTimeout: 0
    }
    request.requestInStream(client.streamUrl(sessionId), options)
      .then((code: number) => {
        if (this.streamGeneration === generation) {
          if (code === 401) {
            this.online = false
            this.errorBanner = this.t('设备配对已失效，请在设置中断开并重新配对',
              'This device pairing expired. Disconnect and pair again in Settings.')
          } else if (code !== 200) {
            this.scheduleReconnect(sessionId, generation)
          }
        }
      })
      .catch((err: Error) => {
        if (this.streamGeneration === generation && this.streamSessionId === sessionId) {
          this.scheduleReconnect(sessionId, generation)
        }
      })
  }

  private scheduleReconnect(sessionId: string, generation: number): void {
    if (this.streamGeneration !== generation || this.streamSessionId !== sessionId) {
      return
    }
    if (this.reconnectTimer >= 0) {
      return
    }
    if (this.online) {
      this.errorBanner = this.t('连接短暂中断，正在重新连接电脑…',
        'Connection interrupted; reconnecting to your computer…')
    }
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1
      if (this.streamGeneration === generation && this.streamSessionId === sessionId && this.currentPage === 'chat') {
        this.startStream(sessionId)
      }
    }, 1500)
  }

  private consumeStreamBytes(data: ArrayBuffer): void {
    const incoming: Uint8Array = new Uint8Array(data)
    for (let i: number = 0; i < incoming.length; i++) {
      this.streamBytes.push(incoming[i])
    }
    let start: number = 0
    for (let i: number = 0; i < this.streamBytes.length; i++) {
      if (this.streamBytes[i] === 10) {
        if (i > start) {
          const lineBytes: Uint8Array = new Uint8Array(i - start)
          for (let j: number = start; j < i; j++) {
            lineBytes[j - start] = this.streamBytes[j]
          }
          this.handleStreamLine(this.streamDecoder.decodeToString(lineBytes))
        }
        start = i + 1
      }
    }
    if (start > 0) {
      const remaining: number[] = []
      for (let i: number = start; i < this.streamBytes.length; i++) {
        remaining.push(this.streamBytes[i])
      }
      this.streamBytes = remaining
    }
  }

  private itemToMessage(item: StreamItem): ChatViewItem {
    const message: ChatViewItem = toChatViewItem(item)
    if (message.kind === 'user' && message.imageCount > 0 && message.requestId.length > 0) {
      const local: PendingImage[] | undefined = this.localRequestImages.get(message.requestId)
      if (local !== undefined) {
        message.imageUris = local.map((img: PendingImage): string => img.uri)
        message.imageCount = local.length
      }
    }
    return message
  }

  private handleStreamLine(line: string): void {
    let frame: StreamFrame
    try {
      frame = JSON.parse(line) as StreamFrame
    } catch (e) {
      return
    }
    if (!frame.type) {
      return
    }
    if (frame.type === 'snapshot') {
      this.applySnapshot(frame)
    } else if (frame.type === 'item' && frame.item) {
      this.applyItem(frame.item)
    } else if (frame.type === 'delta') {
      if (frame.channel === 'text') {
        this.liveText += frame.text ? frame.text : ''
        this.scrollToBottom()
      } else if (frame.channel === 'reasoning') {
        this.liveReasoning += frame.text ? frame.text : ''
      }
    } else if (frame.type === 'live-clear' || frame.type === 'live-reset') {
      this.liveText = ''
      this.liveReasoning = ''
      this.showReasoning = false
      this.liveAttemptId = frame.attemptId ? frame.attemptId : ''
    } else if (frame.type === 'status') {
      this.running = frame.running === true
      if (!this.running) {
        this.liveText = ''
        this.liveReasoning = ''
        this.updateSessionMeta(this.activeSessionId, this.activeSessionTitle, false, Date.now())
        this.maybeDrainQueue()
      } else {
        this.updateSessionMeta(this.activeSessionId, this.activeSessionTitle, true, Date.now())
      }
    } else if (frame.type === 'title' && frame.title) {
      this.activeSessionTitle = frame.title
      this.updateSessionMeta(this.activeSessionId, frame.title, this.running, Date.now())
    } else if (frame.type === 'error') {
      this.errorBanner = this.t('电脑端返回错误：', 'The computer returned an error: ') +
        (frame.message ? frame.message : this.t('会话流中断', 'The session stream was interrupted'))
    }
  }

  private applySnapshot(frame: StreamFrame): void {
    this.errorBanner = ''
    this.online = true
    this.running = frame.running === true
    if (frame.session && frame.session.title) {
      this.activeSessionTitle = frame.session.title
    }
    if (frame.session && frame.session.workspaceId) {
      this.activeWorkspaceId = frame.session.workspaceId
    }
    this.liveText = ''
    this.liveReasoning = ''
    this.liveAttemptId = ''
    this.showReasoning = false
    const incoming: ChatViewItem[] = []
    const incomingRequestIds: string[] = []
    const items: StreamItem[] = frame.items ? frame.items : []
    for (let i: number = 0; i < items.length; i++) {
      const converted: ChatViewItem = this.itemToMessage(items[i])
      incoming.push(converted)
      if (converted.kind === 'user' && converted.requestId.length > 0) {
        incomingRequestIds.push(converted.requestId)
      }
    }
    // Keep optimistic sends that have not appeared in the durable snapshot yet.
    const pending: ChatViewItem[] = []
    for (let i: number = 0; i < this.messages.length; i++) {
      const existing: ChatViewItem = this.messages[i]
      if (existing.local && existing.requestId.length > 0 && incomingRequestIds.indexOf(existing.requestId) < 0) {
        pending.push(existing)
      }
    }
    this.messages = incoming.concat(pending)
    this.updateSessionMeta(this.activeSessionId, this.activeSessionTitle, this.running, Date.now())
    this.scrollToBottom()
    if (!this.running) {
      this.maybeDrainQueue()
    }
  }

  private applyItem(item: StreamItem): void {
    const converted: ChatViewItem = this.itemToMessage(item)
    let next: ChatViewItem[] = []
    let replaced: boolean = false
    for (let i: number = 0; i < this.messages.length; i++) {
      const existing: ChatViewItem = this.messages[i]
      if (converted.kind === 'user' && converted.requestId.length > 0 &&
        existing.local && existing.requestId === converted.requestId) {
        next.push(converted)
        replaced = true
      } else if (existing.id === converted.id) {
        next.push(converted)
        replaced = true
      } else {
        next.push(existing)
      }
    }
    if (!replaced) {
      next.push(converted)
    }
    this.messages = next
    if (converted.kind === 'assistant') {
      this.liveText = ''
      this.liveReasoning = ''
    }
    if (converted.requestId.length > 0) {
      this.localRequestImages.delete(converted.requestId)
    }
    this.scrollToBottom()
  }

  private scrollToBottom(force: boolean = false): void {
    // With only the first user bubble and a live assistant bubble, the list is
    // shorter than the viewport. Calling scrollEdge(Bottom) while the soft
    // keyboard resizes the window can overscroll such a short list and leave
    // the new chat looking blank until the keyboard is dismissed.
    if (!force && this.messages.length < 3) {
      return
    }
    setTimeout(() => {
      try {
        this.scroller.scrollEdge(Edge.Bottom)
      } catch (e) {
      }
    }, 40)
  }

  private async sendMessage(): Promise<void> {
    const text: string = this.inputText.trim()
    if ((text.length === 0 && this.pendingImages.length === 0) || this.loading) {
      return
    }
    if (this.running) {
      this.enqueueDraft()
      return
    }
    if (this.queuedSends.length > 0) {
      if (this.editingQueueId.length > 0) {
        promptAction.showToast({
          message: this.t('请先保存正在编辑的排队消息', 'Save the queued message being edited first'),
          duration: 2000
        })
        return
      }
      this.maybeDrainQueue()
      return
    }
    const alreadyRunning: boolean = false
    const mode: string = 'queue'
    // On the tablet's windowing mode the IME can pan/resize the page while
    // the first bubbles of a brand-new chat are being laid out. Dismissing the
    // keyboard on send gives the answer the full window and is the expected
    // chat gesture on this form factor.
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
    const client: GatewayClient | null = this.client
    if (client === null) {
      return
    }
    if (!alreadyRunning && this.currentPage !== 'chat') {
      if (this.activeSessionId.length > 0) {
        this.newChat()
      } else {
        this.currentPage = 'chat'
        this.resetSidebarModes()
      }
    }
    this.errorBanner = ''
    this.loading = true
    if (!alreadyRunning) {
      try {
        if (this.activeSessionId.length === 0) {
          let workspaceId: string = this.newChatWorkspaceId
          if (workspaceId.length === 0) {
            workspaceId = this.activeWorkspaceId
          }
          if (workspaceId.length === 0) {
            workspaceId = this.preferredWorkspaceId()
          }
          const selection: ModelSelection = this.makeModelSelection(this.newChatModelProvider,
            this.newChatModelId, this.newChatReasoningEffort)
          const created: SessionCreateResponse = await client.createSession(workspaceId, this.newChatPresetId,
            selection, this.newChatPermission)
          if (!created.session) {
            throw new Error(this.t('电脑没有返回新会话', 'The computer did not return the new session'))
          }
          this.activeSessionId = created.session.id
          this.activeWorkspaceId = created.session.workspaceId
          this.activeSessionTitle = created.session.title
          this.sessions = [created.session].concat(this.sessions)
          this.startStream(this.activeSessionId)
        }
      } catch (e) {
        this.errorBanner = this.t('无法创建对话：', 'Could not create the conversation: ') + (e as Error).message
        this.loading = false
        return
      }
    }
    this.loading = false

    const requestId: string = 'req-' + Date.now() + '-' + Math.floor(Math.random() * 1000000)
    const images: PendingImage[] = this.pendingImages.slice()
    const imageUris: string[] = images.map((img: PendingImage): string => img.uri)
    const localMessage: ChatViewItem = {
      id: 'local:' + requestId,
      kind: 'user',
      text: text,
      time: Date.now(),
      local: true,
      requestId: requestId,
      localDelivery: alreadyRunning ? mode : '',
      imageUris: imageUris,
      imageCount: images.length,
      toolName: '',
      toolStatus: '',
      toolArguments: '',
      toolOutput: '',
      noticeLevel: 'info'
    }
    if (images.length > 0) {
      this.localRequestImages.set(requestId, images)
    }
    this.messages = this.messages.concat([localMessage])
    this.inputText = ''
    this.pendingImages = []
    if (!alreadyRunning) {
      this.running = true
    }
    this.scrollToBottom(alreadyRunning)

    const payloadImages: PromptImage[] = []
    for (let i: number = 0; i < images.length; i++) {
      payloadImages.push({
        mediaType: images[i].mediaType,
        data: images[i].data,
        name: images[i].name
      })
    }
    try {
      await client.sendPrompt(this.activeSessionId, requestId, text, payloadImages, this.deviceTimeZone(), mode)
    } catch (e) {
      if (!alreadyRunning) {
        this.running = false
      }
      this.errorBanner = this.t('发送失败：', 'Send failed: ') + (e as Error).message
      let restored: ChatViewItem[] = []
      for (let i: number = 0; i < this.messages.length; i++) {
        if (this.messages[i].id !== localMessage.id) {
          restored.push(this.messages[i])
        }
      }
      this.messages = restored
      if (this.inputText.length === 0) {
        this.inputText = text
      }
      if (this.pendingImages.length === 0) {
        this.pendingImages = images
      }
      this.localRequestImages.delete(requestId)
    }
  }

  private enqueueDraft(): void {
    const text: string = this.inputText.trim()
    if (text.length === 0 && this.pendingImages.length === 0) {
      return
    }
    if (!this.running || this.loading || this.activeSessionId.length === 0) {
      return
    }
    const item: QueuedSend = {
      id: 'queued-' + Date.now() + '-' + Math.floor(Math.random() * 1000000),
      sessionId: this.activeSessionId,
      text: text,
      images: this.pendingImages.slice()
    }
    this.queuedSends = this.queuedSends.concat([item])
    this.inputText = ''
    this.pendingImages = []
    this.errorBanner = ''
    this.maybeDrainQueue()
  }

  private beginQueueEdit(item: QueuedSend): void {
    if (this.queueBusyId.length > 0) {
      return
    }
    this.editingQueueId = item.id
    this.queueEditText = item.text
  }

  private cancelQueueEdit(): void {
    this.editingQueueId = ''
    this.queueEditText = ''
    this.maybeDrainQueue()
  }

  private saveQueueEdit(): void {
    const id: string = this.editingQueueId
    if (id.length === 0) {
      return
    }
    const text: string = this.queueEditText.trim()
    let found: boolean = false
    let imagesCount: number = 0
    const next: QueuedSend[] = []
    for (let i: number = 0; i < this.queuedSends.length; i++) {
      const item: QueuedSend = this.queuedSends[i]
      if (item.id === id) {
        found = true
        imagesCount = item.images.length
        next.push({ id: item.id, sessionId: item.sessionId, text: text, images: item.images })
      } else {
        next.push(item)
      }
    }
    if (!found) {
      this.editingQueueId = ''
      this.queueEditText = ''
      return
    }
    if (text.length === 0 && imagesCount === 0) {
      promptAction.showToast({
        message: this.t('排队消息不能为空；可直接删除这一条', 'A queued message cannot be empty; delete it instead'),
        duration: 2000
      })
      return
    }
    this.queuedSends = next
    this.editingQueueId = ''
    this.queueEditText = ''
    this.maybeDrainQueue()
  }

  private removeQueuedSend(id: string): void {
    if (this.queueBusyId.length > 0) {
      return
    }
    const next: QueuedSend[] = []
    for (let i: number = 0; i < this.queuedSends.length; i++) {
      if (this.queuedSends[i].id !== id) {
        next.push(this.queuedSends[i])
      }
    }
    this.queuedSends = next
    if (this.editingQueueId === id) {
      this.editingQueueId = ''
      this.queueEditText = ''
    }
    this.maybeDrainQueue()
  }

  private maybeDrainQueue(): void {
    if (this.running || this.loading || this.queueBusyId.length > 0 ||
      this.editingQueueId.length > 0 || this.queuedSends.length === 0 ||
      this.client === null || this.currentPage !== 'chat') {
      return
    }
    const first: QueuedSend = this.queuedSends[0]
    if (first.sessionId !== this.activeSessionId) {
      return
    }
    this.dispatchQueuedSend(first.id, false)
  }

  private queueBlocksNavigation(): boolean {
    if (this.queuedSends.length === 0) {
      return false
    }
    promptAction.showToast({
      message: this.t('请先发送或删除排队消息', 'Send or delete queued messages first'),
      duration: 2000
    })
    return true
  }

  private steerQueuedSend(id: string): void {
    if (this.editingQueueId.length > 0) {
      return
    }
    this.dispatchQueuedSend(id, true)
  }

  private async dispatchQueuedSend(id: string, steer: boolean): Promise<void> {
    const client: GatewayClient | null = this.client
    if (client === null || this.queueBusyId.length > 0 || this.loading) {
      return
    }
    let target: QueuedSend | null = null
    for (let i: number = 0; i < this.queuedSends.length; i++) {
      if (this.queuedSends[i].id === id) {
        target = this.queuedSends[i]
        break
      }
    }
    if (target === null || target.sessionId !== this.activeSessionId ||
      this.currentPage !== 'chat' || this.editingQueueId === target.id) {
      return
    }
    const item: QueuedSend = target
    const mode: string = steer && this.running ? 'steer' : 'queue'
    const wasRunning: boolean = this.running
    this.queueBusyId = item.id
    this.errorBanner = ''
    const requestId: string = 'req-' + Date.now() + '-' + Math.floor(Math.random() * 1000000)
    const localMessage: ChatViewItem = {
      id: 'local:' + requestId,
      kind: 'user',
      text: item.text,
      time: Date.now(),
      local: true,
      requestId: requestId,
      localDelivery: mode === 'steer' ? 'steer' : '',
      imageUris: item.images.map((img: PendingImage): string => img.uri),
      imageCount: item.images.length,
      toolName: '',
      toolStatus: '',
      toolArguments: '',
      toolOutput: '',
      noticeLevel: 'info'
    }
    if (item.images.length > 0) {
      this.localRequestImages.set(requestId, item.images)
    }
    this.messages = this.messages.concat([localMessage])
    if (!wasRunning) {
      this.running = true
    }
    this.scrollToBottom(true)

    const payloadImages: PromptImage[] = []
    for (let i: number = 0; i < item.images.length; i++) {
      payloadImages.push({
        mediaType: item.images[i].mediaType,
        data: item.images[i].data,
        name: item.images[i].name
      })
    }
    let sent: boolean = false
    try {
      await client.sendPrompt(item.sessionId, requestId, item.text, payloadImages,
        this.deviceTimeZone(), mode)
      sent = true
    } catch (e) {
      this.errorBanner = this.t('发送失败：', 'Send failed: ') + (e as Error).message
    }
    if (sent) {
      const next: QueuedSend[] = []
      for (let i: number = 0; i < this.queuedSends.length; i++) {
        if (this.queuedSends[i].id !== item.id) {
          next.push(this.queuedSends[i])
        }
      }
      this.queuedSends = next
      if (this.editingQueueId === item.id) {
        this.editingQueueId = ''
        this.queueEditText = ''
      }
    } else {
      const restored: ChatViewItem[] = []
      for (let i: number = 0; i < this.messages.length; i++) {
        if (this.messages[i].id !== localMessage.id) {
          restored.push(this.messages[i])
        }
      }
      this.messages = restored
      this.localRequestImages.delete(requestId)
      if (!wasRunning) {
        this.running = false
      }
    }
    this.queueBusyId = ''
    if (sent) {
      this.maybeDrainQueue()
    }
  }

  private async stopGeneration(): Promise<void> {
    if (this.activeSessionId.length === 0 || this.client === null) {
      return
    }
    try {
      await this.client.cancel(this.activeSessionId)
    } catch (e) {
      this.errorBanner = this.t('停止失败：', 'Stop failed: ') + (e as Error).message
    }
  }

  private async pickImages(): Promise<void> {
    const remaining: number = 4 - this.pendingImages.length
    if (remaining <= 0) {
      promptAction.showToast({ message: this.t('一次最多添加 4 张图片', 'You can attach up to 4 images'), duration: 1500 })
      return
    }
    try {
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions()
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
      options.maxSelectNumber = remaining
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker()
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(options)
      const additions: PendingImage[] = []
      for (let i: number = 0; i < result.photoUris.length; i++) {
        if (additions.length >= remaining) {
          break
        }
        try {
          additions.push(await this.readImage(result.photoUris[i]))
        } catch (e) {
          promptAction.showToast({ message: (e as Error).message, duration: 1800 })
        }
      }
      this.pendingImages = this.pendingImages.concat(additions)
    } catch (e) {
      const message: string = (e as Error).message
      if (!message.includes('cancel') && !message.includes('Cancel')) {
        promptAction.showToast({ message: this.t('选图失败：', 'Image selection failed: ') + message, duration: 1800 })
      }
    }
  }

  private async readImage(uri: string): Promise<PendingImage> {
    const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY)
    try {
      const stat = fs.statSync(file.fd)
      if (stat.size > 8 * 1024 * 1024) {
        throw new Error(this.t('单张图片不能超过 8 MB', 'Each image must be 8 MB or smaller'))
      }
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size)
      fs.readSync(file.fd, buffer)
      const bytes: Uint8Array = new Uint8Array(buffer)
      const data: string = new util.Base64Helper().encodeToStringSync(bytes)
      const lower: string = uri.toLowerCase()
      let mediaType: string = 'image/jpeg'
      if (lower.includes('.png')) {
        mediaType = 'image/png'
      } else if (lower.includes('.webp')) {
        mediaType = 'image/webp'
      } else if (lower.includes('.gif')) {
        mediaType = 'image/gif'
      }
      return {
        uri: uri,
        mediaType: mediaType,
        data: data,
        name: 'image-' + Date.now()
      }
    } finally {
      fs.closeSync(file)
    }
  }

  private removePendingImage(index: number): void {
    let next: PendingImage[] = []
    for (let i: number = 0; i < this.pendingImages.length; i++) {
      if (i !== index) {
        next.push(this.pendingImages[i])
      }
    }
    this.pendingImages = next
  }

  private toolStatusLabel(status: string): string {
    if (status === 'running') {
      return this.t('进行中', 'Running')
    }
    if (status === 'done') {
      return this.t('已完成', 'Done')
    }
    if (status === 'error') {
      return this.t('失败', 'Failed')
    }
    return ''
  }

  private traceExpanded(id: string): boolean {
    return this.expandedTraceIds.indexOf(id) >= 0
  }

  private toggleTrace(id: string): void {
    const next: string[] = this.expandedTraceIds.slice()
    const index: number = next.indexOf(id)
    if (index >= 0) {
      next.splice(index, 1)
    } else {
      next.push(id)
    }
    this.expandedTraceIds = next
  }

  private traceSummary(text: string, limit: number): string {
    let value: string = text.trim()
    const newline: number = value.indexOf('\n')
    if (newline >= 0) {
      value = value.substring(0, newline)
    }
    value = value.split('\t').join(' ').trim()
    while (value.indexOf('  ') >= 0) {
      value = value.split('  ').join(' ')
    }
    return shortText(value, limit)
  }

  private reasoningSummary(): string {
    return this.traceSummary(this.liveReasoning.split('**').join(''), 84)
  }

  private toolSummary(message: ChatViewItem): string {
    return this.traceSummary(message.toolArguments, 76)
  }

  private toolHasDetails(message: ChatViewItem): boolean {
    return message.toolArguments.length > 0 || message.toolOutput.length > 0
  }

  private markdownHeadingSize(level: number): number {
    if (level <= 1) {
      return 21
    }
    if (level === 2) {
      return 19
    }
    if (level === 3) {
      return 18
    }
    return 14
  }

  private markdownHeadingLine(level: number): number {
    if (level <= 1) {
      return 30
    }
    if (level === 2) {
      return 28
    }
    if (level === 3) {
      return 26
    }
    return 24
  }

  private markdownHeadingWeight(level: number): FontWeight {
    return level <= 3 ? FontWeight.Bold : FontWeight.Medium
  }

  private markdownDark(): boolean {
    return isPaletteDark(this.appearanceMode, this.systemDark)
  }

  private markdownInlineBg(): string {
    return this.markdownDark() ? '#292929' : '#FAFAFA'
  }

  private markdownCodeBg(): string {
    return this.markdownDark() ? '#1B1B1C' : '#F9FAFB'
  }

  private markdownBannerBg(): string {
    return this.markdownDark() ? '#2C2C2E' : '#F3F4F6'
  }

  private markdownBorder(): string {
    return this.markdownDark() ? '#303033' : '#E6E8EC'
  }

  private markdownRuleColor(): string {
    return this.markdownDark() ? '#3A3A3D' : '#E3E5E8'
  }

  private markdownCodeColor(kind: string): string {
    const dark: boolean = this.markdownDark()
    if (kind === 'constant') {
      return dark ? '#4DABF7' : '#1C7ED6'
    }
    if (kind === 'string') {
      return dark ? '#69DB7C' : '#2F9E44'
    }
    if (kind === 'comment') {
      return dark ? '#ADB5BD' : '#868E96'
    }
    if (kind === 'keyword') {
      return dark ? '#FAA2C1' : '#D6336C'
    }
    if (kind === 'parameter') {
      return dark ? '#FFA94D' : '#E8590C'
    }
    if (kind === 'function') {
      return dark ? '#B197FC' : '#6741D9'
    }
    if (kind === 'punct') {
      return dark ? '#CED4DA' : '#495057'
    }
    if (kind === 'link') {
      return dark ? '#74C0FC' : '#1971C2'
    }
    return this.pal().text
  }

  private markdownVisualLength(text: string): number {
    let total: number = 0
    for (let i: number = 0; i < text.length; i++) {
      total += text.charCodeAt(i) > 255 ? 1.8 : 1
    }
    return total
  }

  private markdownColumnWidth(block: MdBlock, column: number): number {
    let widest: number = 4
    for (let i: number = 0; i < block.rows.length; i++) {
      const cells: string[] = block.rows[i].cells
      if (column < cells.length) {
        widest = Math.max(widest, this.markdownVisualLength(cells[column]))
      }
    }
    return Math.max(this.scaled(68), Math.min(this.scaled(290), this.scaled(widest * 7.4 + 34)))
  }

  private markdownTableWidth(block: MdBlock): number {
    if (block.rows.length === 0) {
      return 0
    }
    const columns: number = block.rows[0].cells.length
    let total: number = 0
    for (let i: number = 0; i < columns; i++) {
      total += this.markdownColumnWidth(block, i)
    }
    return total
  }

  private markdownCellAlign(block: MdBlock, column: number): TextAlign {
    const align: string = column < block.alignments.length ? block.alignments[column] : 'left'
    if (align === 'center') {
      return TextAlign.Center
    }
    if (align === 'right') {
      return TextAlign.End
    }
    return TextAlign.Start
  }

  private markdownCellHorizontal(block: MdBlock, column: number): HorizontalAlign {
    const align: string = column < block.alignments.length ? block.alignments[column] : 'left'
    if (align === 'center') {
      return HorizontalAlign.Center
    }
    if (align === 'right') {
      return HorizontalAlign.End
    }
    return HorizontalAlign.Start
  }

  private markdownBlockKey(block: MdBlock): string {
    let size: number = block.raw.length + block.rows.length + block.items.length
    for (let i: number = 0; i < block.items.length; i++) {
      size += block.items[i].raw.length + block.items[i].indent
    }
    return block.id + ':' + block.kind + ':' + size
  }

  private markdownCopyKey(scope: string, blockId: string): string {
    return scope + ':' + blockId
  }

  private async copyMarkdownCode(block: MdBlock, scope: string): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, block.raw)
      await pasteboard.getSystemPasteboard().setData(data)
      this.copiedCodeId = this.markdownCopyKey(scope, block.id)
      if (this.copyResetTimer >= 0) {
        clearTimeout(this.copyResetTimer)
      }
      this.copyResetTimer = setTimeout(() => {
        this.copyResetTimer = -1
        this.copiedCodeId = ''
      }, 1600)
    } catch (e) {
      promptAction.showToast({
        message: this.t('复制失败', 'Copy failed'),
        duration: 1600
      })
    }
  }

  private openMarkdownLink(url: string): void {
    if (!url.startsWith('https://') && !url.startsWith('http://')) {
      return
    }
    try {
      const context = getContext(this) as common.UIAbilityContext
      context.openLink(url).catch((err: Error) => {
        promptAction.showToast({
          message: this.t('无法打开链接', 'Could not open link'),
          duration: 1600
        })
      })
    } catch (e) {
      promptAction.showToast({
        message: this.t('无法打开链接', 'Could not open link'),
        duration: 1600
      })
    }
  }

  private messageRenderKey(message: ChatViewItem): string {
    return message.id + ':' + message.kind + ':' + message.text.length + ':' +
      message.toolStatus + ':' + message.toolArguments.length + ':' + message.toolOutput.length + ':' +
      message.noticeLevel + ':' + message.imageCount
  }

  private conversationDisplayItems(): ConversationDisplayItem[] {
    const messages: ChatViewItem[] = this.messages
    const result: ConversationDisplayItem[] = []
    let index: number = 0
    while (index < messages.length) {
      const message: ChatViewItem = messages[index]
      if (message.kind === 'tool') {
        let runEnd: number = index
        while (runEnd + 1 < messages.length && messages[runEnd + 1].kind === 'tool') {
          runEnd++
        }
        const next: ChatViewItem | undefined = runEnd + 1 < messages.length ? messages[runEnd + 1] : undefined
        if (next !== undefined && next.kind === 'assistant') {
          const tools: ChatViewItem[] = []
          let startTime: number = 0
          let displayKey: string = 'process:' + message.id + ':' + next.time
          for (let i: number = index; i <= runEnd; i++) {
            tools.push(messages[i])
            displayKey += ':' + this.messageRenderKey(messages[i])
          }
          for (let i: number = index - 1; i >= 0; i--) {
            if (messages[i].kind === 'user') {
              startTime = messages[i].time
              break
            }
          }
          displayKey += ':' + startTime
          result.push({
            id: 'process:' + message.id,
            renderKey: displayKey,
            kind: 'process',
            message: message,
            tools: tools,
            startTime: startTime,
            endTime: next.time
          })
          index = runEnd + 1
          continue
        }
      }
      result.push({
        id: message.id,
        renderKey: this.messageRenderKey(message),
        kind: message.kind,
        message: message,
        tools: [],
        startTime: 0,
        endTime: 0
      })
      index++
    }
    return result
  }

  private processSummaryLabel(startTime: number, endTime: number): string {
    const elapsed: number = startTime > 0 && endTime > startTime
      ? Math.round((endTime - startTime) / 1000) : 0
    if (elapsed <= 0) {
      return this.t('已完成', 'Completed')
    }
    const hours: number = Math.floor(elapsed / 3600)
    const minutes: number = Math.floor((elapsed % 3600) / 60)
    const seconds: number = elapsed % 60
    if (hours > 0) {
      return this.t('已完成，用时 {h} 小时 {m} 分', 'Completed in {h}h {m}m')
        .replace('{h}', hours.toString()).replace('{m}', minutes.toString())
    }
    if (minutes > 0) {
      return this.t('已完成，用时 {m} 分 {s} 秒', 'Completed in {m}m {s}s')
        .replace('{m}', minutes.toString()).replace('{s}', seconds.toString())
    }
    return this.t('已完成，用时 {s} 秒', 'Completed in {s}s').replace('{s}', seconds.toString())
  }

  private conversationListCount(): number {
    let count: number = this.conversationDisplayItems().length
    if (this.running || this.liveText.length > 0 || this.liveReasoning.length > 0) {
      count++
    }
    count += this.activeApprovals().length
    return count
  }

  private scrollConversationToBottom(): void {
    this.showScrollToBottom = false
    try {
      this.scroller.scrollEdge(Edge.Bottom)
    } catch (e) {
    }
  }

  private hasDraft(): boolean {
    return this.inputText.trim().length > 0 || this.pendingImages.length > 0
  }

  private canSend(): boolean {
    return !this.running && this.hasDraft()
  }

  private iconRes(name: string): Resource {
    if (name === 'menu') {
      return $r('sys.symbol.line_3_horizontal')
    }
    if (name === 'search') {
      return $r('sys.symbol.magnifyingglass')
    }
    if (name === 'workspace') {
      return $r('sys.symbol.square_grid_2x2')
    }
    if (name === 'view_options') {
      return $r('sys.symbol.slider_horizontal_2')
    }
    if (name === 'multi_select') {
      return $r('sys.symbol.list_checkmark')
    }
    if (name === 'folder') {
      return $r('sys.symbol.folder')
    }
    if (name === 'folder_fill') {
      return $r('sys.symbol.folder_fill')
    }
    if (name === 'folder_plus') {
      return $r('sys.symbol.folder_badge_plus')
    }
    if (name === 'lock') {
      return $r('sys.symbol.lock')
    }
    if (name === 'edit') {
      return $r('sys.symbol.square_and_pencil')
    }
    if (name === 'trash') {
      return $r('sys.symbol.trash')
    }
    if (name === 'pin') {
      return $r('sys.symbol.pin')
    }
    if (name === 'drag_handle') {
      return $r('sys.symbol.line_3_horizontal')
    }
    if (name === 'think') {
      return $r('sys.symbol.lightbulb')
    }
    if (name === 'tool') {
      return $r('sys.symbol.wrench_and_screwdriver')
    }
    if (name === 'pin_fill') {
      return $r('sys.symbol.pin_fill')
    }
    if (name === 'archive') {
      return $r('sys.symbol.archivebox')
    }
    if (name === 'chevron_down') {
      return $r('sys.symbol.chevron_down')
    }
    if (name === 'chevron_right') {
      return $r('sys.symbol.chevron_right')
    }
    if (name === 'chevron_left') {
      return $r('sys.symbol.chevron_left_2')
    }
    if (name === 'more') {
      return $r('sys.symbol.ellipsis_circle')
    }
    if (name === 'settings') {
      return $r('sys.symbol.gearshape')
    }
    if (name === 'user') {
      return $r('sys.symbol.person')
    }
    if (name === 'refresh') {
      return $r('sys.symbol.arrow_clockwise')
    }
    if (name === 'plus') {
      return $r('sys.symbol.plus')
    }
    if (name === 'plus_circle') {
      return $r('sys.symbol.plus_circle')
    }
    if (name === 'send') {
      return $r('sys.symbol.arrow_up')
    }
    if (name === 'stop') {
      return $r('sys.symbol.square_fill')
    }
    if (name === 'close') {
      return $r('sys.symbol.xmark')
    }
    if (name === 'sun') {
      return $r('sys.symbol.sun_max')
    }
    if (name === 'moon') {
      return $r('sys.symbol.moon_fill')
    }
    if (name === 'language') {
      return $r('sys.symbol.translate')
    }
    if (name === 'font') {
      return $r('sys.symbol.textformat')
    }
    if (name === 'devices' || name === 'device') {
      return $r('sys.symbol.pad_and_iphone')
    }
    if (name === 'info') {
      return $r('sys.symbol.info_circle')
    }
    if (name === 'power') {
      return $r('sys.symbol.power_circle_fill')
    }
    if (name === 'check') {
      return $r('sys.symbol.checkmark')
    }
    if (name === 'check_circle') {
      return $r('sys.symbol.checkmark_circle_fill')
    }
    if (name === 'circle') {
      return $r('sys.symbol.circle')
    }
    return $r('sys.symbol.circle')
  }

  private iconColor(role: string): string {
    if (role === 'accent') {
      return this.pal().accent
    }
    if (role === 'muted') {
      return this.pal().iconMuted
    }
    if (role === 'secondary') {
      return this.pal().textMuted
    }
    if (role === 'selected') {
      return this.pal().selectedRowText
    }
    if (role === 'danger') {
      return this.pal().danger
    }
    if (role === 'onAccent') {
      return this.pal().onAccent
    }
    if (role === 'white') {
      return '#FFFFFF'
    }
    return this.pal().icon
  }

  @Builder
  AppIcon(name: string, size: number, role: string) {
    SymbolGlyph(this.iconRes(name))
      .fontSize(size)
      .fontColor([this.iconColor(role)])
  }

  private activeSessionPresetLabel(): string {
    if (this.currentPage !== 'chat' || this.activeSessionId.length === 0) {
      return ''
    }
    const session: SessionInfo | undefined = this.activeSessionInfo()
    if (session === undefined || session.preset === undefined || session.preset.length === 0) {
      return ''
    }
    const label: string = this.presetDisplayName(session.preset)
    return label.length > 0 ? label : ''
  }

  private displayTitle(): string {
    if (this.currentPage === 'chat' && this.activeSessionTitle.length > 0 &&
      this.activeSessionTitle !== '新对话' && this.activeSessionTitle !== 'New chat') {
      return this.activeSessionTitle
    }
    return this.t('新对话', 'New chat')
  }

  private matchesSessionFilter(session: SessionInfo): boolean {
    const archived: boolean = this.isSessionArchived(session.id)
    if (this.sessionFilterMode === 'hideArchived') {
      return !archived
    }
    if (this.sessionFilterMode === 'onlyArchived') {
      return archived
    }
    return true
  }

  private sessionMatchesQuery(session: SessionInfo, query: string): boolean {
    if (session.title.toLowerCase().indexOf(query) >= 0) {
      return true
    }
    return this.workspaceTitleById(session.workspaceId).toLowerCase().indexOf(query) >= 0
  }

  private compareManualOrder(a: SessionInfo, b: SessionInfo): number {
    const aIndex: number = this.manualSessionOrder.indexOf(a.id)
    const bIndex: number = this.manualSessionOrder.indexOf(b.id)
    if (aIndex >= 0 && bIndex >= 0) {
      return aIndex - bIndex
    }
    if (aIndex >= 0) {
      return -1
    }
    if (bIndex >= 0) {
      return 1
    }
    const aArchived: number = this.isSessionArchived(a.id) ? 1 : 0
    const bArchived: number = this.isSessionArchived(b.id) ? 1 : 0
    if (aArchived !== bArchived) {
      return aArchived - bArchived
    }
    return b.updatedAt - a.updatedAt
  }

  private sortSessions(source: SessionInfo[], mode: string): SessionInfo[] {
    const pinned: SessionInfo[] = []
    const ordinary: SessionInfo[] = []
    for (let i: number = 0; i < source.length; i++) {
      if (this.isSessionPinned(source[i].id)) {
        pinned.push(source[i])
      } else {
        ordinary.push(source[i])
      }
    }
    if (mode === 'manual') {
      pinned.sort((a: SessionInfo, b: SessionInfo): number => this.compareManualOrder(a, b))
      ordinary.sort((a: SessionInfo, b: SessionInfo): number => this.compareManualOrder(a, b))
    } else {
      pinned.sort((a: SessionInfo, b: SessionInfo): number => b.updatedAt - a.updatedAt)
      ordinary.sort((a: SessionInfo, b: SessionInfo): number => b.updatedAt - a.updatedAt)
    }
    return pinned.concat(ordinary)
  }

  private orderedWorkspaces(): WorkspaceInfo[] {
    if (this.sessionSortMode !== 'manual' || this.manualWorkspaceOrder.length === 0) {
      return this.workspaces.slice()
    }
    const ordered: WorkspaceInfo[] = []
    const remaining: WorkspaceInfo[] = this.workspaces.slice()
    for (let i: number = 0; i < this.manualWorkspaceOrder.length; i++) {
      const id: string = this.manualWorkspaceOrder[i]
      for (let j: number = 0; j < remaining.length; j++) {
        if (remaining[j].id === id) {
          ordered.push(remaining[j])
          remaining.splice(j, 1)
          break
        }
      }
    }
    for (let i: number = 0; i < remaining.length; i++) {
      ordered.push(remaining[i])
    }
    return ordered
  }

  private sessionListRow(session: SessionInfo, depth: number): SessionListRow {
    return {
      key: 'session:' + session.id,
      kind: 'session',
      title: session.title,
      depth: depth,
      sessionId: session.id,
      workspaceId: session.workspaceId,
      running: session.running,
      updatedAt: session.updatedAt,
      archived: this.isSessionArchived(session.id),
      pinned: this.isSessionPinned(session.id)
    }
  }

  private workspaceListRow(workspace: WorkspaceInfo, depth: number): SessionListRow {
    return {
      key: 'workspace:' + workspace.id,
      kind: 'workspace',
      title: workspace.title,
      depth: depth,
      sessionId: '',
      workspaceId: workspace.id,
      running: false,
      updatedAt: 0,
      archived: false,
      pinned: false
    }
  }

  private ungroupedListRow(depth: number): SessionListRow {
    return {
      key: 'ungrouped',
      kind: 'ungrouped',
      title: '',
      depth: depth,
      sessionId: '',
      workspaceId: '',
      running: false,
      updatedAt: 0,
      archived: false,
      pinned: false
    }
  }

  private workspaceTitleForRow(row: SessionListRow): string {
    if (row.kind === 'ungrouped' || row.workspaceId.length === 0) {
      return this.t('未分组', 'Ungrouped')
    }
    for (let i: number = 0; i < this.workspaces.length; i++) {
      if (this.workspaces[i].id === row.workspaceId) {
        return this.workspaces[i].title
      }
    }
    return row.title
  }

  private workspaceIds(): string[] {
    const ids: string[] = []
    for (let i: number = 0; i < this.workspaces.length; i++) {
      ids.push(this.workspaces[i].id)
    }
    return ids
  }

  private looseSessions(sorted: SessionInfo[]): SessionInfo[] {
    const ids: string[] = this.workspaceIds()
    const loose: SessionInfo[] = []
    for (let i: number = 0; i < sorted.length; i++) {
      if (sorted[i].workspaceId.length === 0 || ids.indexOf(sorted[i].workspaceId) < 0) {
        loose.push(sorted[i])
      }
    }
    return loose
  }

  private isWorkspaceGroupExpanded(key: string, collapsed: string[]): boolean {
    return collapsed.indexOf(key) < 0
  }

  private toggleWorkspaceGroup(key: string): void {
    const next: string[] = this.collapsedWorkspaceKeys.slice()
    const index: number = next.indexOf(key)
    if (index >= 0) {
      next.splice(index, 1)
    } else {
      next.push(key)
    }
    try {
      this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
        this.collapsedWorkspaceKeys = next
      })
    } catch (e) {
      this.collapsedWorkspaceKeys = next
    }
    this.store.setString('collapsedWorkspaceKeys', JSON.stringify(next))
  }

  private workspaceParentId(workspace: WorkspaceInfo): string {
    const parentId: string = workspace.parentId ? workspace.parentId : ''
    if (parentId.length === 0) {
      return ''
    }
    for (let i: number = 0; i < this.workspaces.length; i++) {
      if (this.workspaces[i].id === parentId) {
        return parentId
      }
    }
    return ''
  }

  private appendTreeRows(rows: SessionListRow[], parentId: string, depth: number,
    sorted: SessionInfo[], visited: string[], collapsed: string[]): void {
    const workspaces: WorkspaceInfo[] = this.orderedWorkspaces()
    for (let i: number = 0; i < workspaces.length; i++) {
      const workspace: WorkspaceInfo = workspaces[i]
      if (visited.indexOf(workspace.id) >= 0 || this.workspaceParentId(workspace) !== parentId) {
        continue
      }
      visited.push(workspace.id)
      rows.push(this.workspaceListRow(workspace, depth))
      if (!this.isWorkspaceGroupExpanded('workspace:' + workspace.id, collapsed)) {
        continue
      }
      for (let j: number = 0; j < sorted.length; j++) {
        if (sorted[j].workspaceId === workspace.id) {
          rows.push(this.sessionListRow(sorted[j], depth + 1))
        }
      }
      this.appendTreeRows(rows, workspace.id, depth + 1, sorted, visited, collapsed)
    }
  }

  private sessionRows(collapsed: string[]): SessionListRow[] {
    const query: string = this.searching ? this.searchQuery.trim().toLowerCase() : ''
    const filtered: SessionInfo[] = []
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.matchesSessionFilter(this.sessions[i])) {
        filtered.push(this.sessions[i])
      }
    }
    if (query.length > 0) {
      const matched: SessionInfo[] = []
      for (let i: number = 0; i < filtered.length; i++) {
        if (this.sessionMatchesQuery(filtered[i], query)) {
          matched.push(filtered[i])
        }
      }
      const sortedMatches: SessionInfo[] = this.sortSessions(matched, this.sessionSortMode)
      const searchRows: SessionListRow[] = []
      for (let i: number = 0; i < sortedMatches.length; i++) {
        searchRows.push(this.sessionListRow(sortedMatches[i], 1))
      }
      return searchRows
    }
    const sorted: SessionInfo[] = this.sortSessions(filtered, this.sessionSortMode)
    const rows: SessionListRow[] = []
    if (this.sessionGroupMode === 'flat') {
      for (let i: number = 0; i < sorted.length; i++) {
        rows.push(this.sessionListRow(sorted[i], 1))
      }
      return rows
    }
    if (this.sessionGroupMode === 'tree') {
      this.appendTreeRows(rows, '', 0, sorted, [], collapsed)
      const loose: SessionInfo[] = this.looseSessions(sorted)
      if (loose.length > 0) {
        rows.push(this.ungroupedListRow(0))
        if (this.isWorkspaceGroupExpanded('ungrouped', collapsed)) {
          for (let i: number = 0; i < loose.length; i++) {
            rows.push(this.sessionListRow(loose[i], 1))
          }
        }
      }
      return rows
    }
    const workspaces: WorkspaceInfo[] = this.orderedWorkspaces()
    for (let i: number = 0; i < workspaces.length; i++) {
      const workspace: WorkspaceInfo = workspaces[i]
      const own: SessionInfo[] = []
      for (let j: number = 0; j < sorted.length; j++) {
        if (sorted[j].workspaceId === workspace.id) {
          own.push(sorted[j])
        }
      }
      rows.push(this.workspaceListRow(workspace, 0))
      if (this.isWorkspaceGroupExpanded('workspace:' + workspace.id, collapsed)) {
        for (let j: number = 0; j < own.length; j++) {
          rows.push(this.sessionListRow(own[j], 1))
        }
      }
    }
    const loose: SessionInfo[] = this.looseSessions(sorted)
    if (loose.length > 0) {
      rows.push(this.ungroupedListRow(0))
      if (this.isWorkspaceGroupExpanded('ungrouped', collapsed)) {
        for (let i: number = 0; i < loose.length; i++) {
          rows.push(this.sessionListRow(loose[i], 1))
        }
      }
    }
    return rows
  }

  private sessionGroups(collapsed: string[]): SessionListGroup[] {
    const rows: SessionListRow[] = this.sessionRows(collapsed)
    const groups: SessionListGroup[] = []
    let current: SessionListGroup | null = null
    for (let i: number = 0; i < rows.length; i++) {
      const row: SessionListRow = rows[i]
      if (row.kind === 'workspace' || row.kind === 'ungrouped') {
        current = { key: row.key, header: row, sessions: [] }
        groups.push(current)
      } else if (row.kind === 'session') {
        if (current === null) {
          current = { key: 'flat', header: null, sessions: [] }
          groups.push(current)
        }
        current.sessions.push(row)
      }
    }
    return groups
  }

  private groupHeaderRow(group: SessionListGroup): SessionListRow {
    if (group.header !== null) {
      return group.header
    }
    return {
      key: '', kind: '', title: '', depth: 0, sessionId: '', workspaceId: '',
      running: false, updatedAt: 0, archived: false, pinned: false
    }
  }

  private sessionListKey(row: SessionListRow, collapsed: string[]): string {
    if (row.kind === 'session') {
      return row.key + ':' + this.sessionGroupMode
    }
    return row.key + ':' + this.sessionGroupMode + ':' +
      (this.isWorkspaceGroupExpanded(row.key, collapsed) ? '1' : '0')
  }

  private sessionGroupRenderKey(group: SessionListGroup): string {
    let key: string = group.key + ':' + this.sessionGroupMode + ':' +
      (group.header !== null ? group.header.title : '')
    for (let i: number = 0; i < group.sessions.length; i++) {
      const row: SessionListRow = group.sessions[i]
      key += ':' + row.key + ':' + row.title + ':' + (row.running ? '1' : '0') +
        ':' + (row.archived ? '1' : '0') + ':' + (row.pinned ? '1' : '0')
    }
    return key
  }

  private viewOptionSelected(kind: string, value: string): boolean {
    if (kind === 'group') {
      return this.sessionGroupMode === value
    }
    if (kind === 'sort') {
      return this.sessionSortMode === value
    }
    return this.sessionFilterMode === value
  }

  private emptySessionListLabel(): string {
    if (this.searching && this.searchQuery.trim().length > 0) {
      return this.t('没有匹配的对话', 'No matching chats')
    }
    if (this.sessionFilterMode === 'onlyArchived') {
      return this.t('还没有已归档的对话', 'No archived sessions yet')
    }
    return this.t('还没有对话', 'No conversations yet')
  }

  private async selectSessionViewOption(kind: string, value: string): Promise<void> {
    if (kind === 'group' && (value === 'workspace' || value === 'tree' || value === 'flat')) {
      this.sessionGroupMode = value
      await this.store.setString('sessionGroupMode', value)
      return
    }
    if (kind === 'filter' && (value === 'hideArchived' || value === 'showArchived' ||
      value === 'onlyArchived')) {
      this.sessionFilterMode = value
      await this.store.setString('sessionFilterMode', value)
      return
    }
    if (kind !== 'sort' || (value !== 'manual' && value !== 'updated')) {
      return
    }
    if (value === 'updated') {
      this.sessionSortMode = 'updated'
      this.manualSessionOrder = []
      this.manualWorkspaceOrder = []
      await this.store.setString('sessionSortMode', 'updated')
      await this.store.deleteKey('sessionManualOrder')
      await this.store.deleteKey('workspaceManualOrder')
      return
    }
    if (this.sessionSortMode !== 'manual' || this.manualSessionOrder.length === 0) {
      const snapshot: SessionInfo[] = this.sortSessions(this.sessions, 'updated')
      const order: string[] = []
      for (let i: number = 0; i < snapshot.length; i++) {
        order.push(snapshot[i].id)
      }
      this.manualSessionOrder = order
      await this.store.setString('sessionManualOrder', JSON.stringify(order))
    }
    if (this.manualWorkspaceOrder.length === 0) {
      const workspaceOrder: string[] = []
      for (let i: number = 0; i < this.workspaces.length; i++) {
        workspaceOrder.push(this.workspaces[i].id)
      }
      this.manualWorkspaceOrder = workspaceOrder
      await this.store.setString('workspaceManualOrder', JSON.stringify(workspaceOrder))
    }
    this.sessionSortMode = 'manual'
    await this.store.setString('sessionSortMode', 'manual')
  }

  private manualOrderWithSessions(): string[] {
    const order: string[] = this.manualSessionOrder.slice()
    const sorted: SessionInfo[] = this.sortSessions(this.sessions, 'manual')
    for (let i: number = 0; i < sorted.length; i++) {
      if (order.indexOf(sorted[i].id) < 0) {
        order.push(sorted[i].id)
      }
    }
    return order
  }

  private dragReorderEnabled(): boolean {
    return this.editMode && this.sessionSortMode === 'manual' && !this.searching &&
      !this.selectionBusy && this.searchQuery.trim().length === 0
  }

  private workspaceDragEnabled(): boolean {
    return this.dragReorderEnabled() &&
      (this.sessionGroupMode === 'workspace' || this.sessionGroupMode === 'tree')
  }

  private workspaceById(workspaceId: string): WorkspaceInfo | undefined {
    for (let i: number = 0; i < this.workspaces.length; i++) {
      if (this.workspaces[i].id === workspaceId) {
        return this.workspaces[i]
      }
    }
    return undefined
  }

  private canDropWorkspace(sourceId: string, targetId: string): boolean {
    if (!this.workspaceDragEnabled() || sourceId.length === 0 || targetId.length === 0 ||
      sourceId === targetId) {
      return false
    }
    const source: WorkspaceInfo | undefined = this.workspaceById(sourceId)
    const target: WorkspaceInfo | undefined = this.workspaceById(targetId)
    if (source === undefined || target === undefined) {
      return false
    }
    return this.workspaceParentId(source) === this.workspaceParentId(target)
  }

  private onWorkspaceDragStart(row: SessionListRow, event: DragEvent): DragItemInfo {
    this.clearWorkspaceDragState()
    if (!this.workspaceDragEnabled() || row.kind !== 'workspace' || row.workspaceId.length === 0) {
      return {}
    }
    this.workspaceDragSourceId = row.workspaceId
    const data: unifiedDataChannel.UnifiedData = new unifiedDataChannel.UnifiedData()
    const record: unifiedDataChannel.PlainText = new unifiedDataChannel.PlainText()
    record.textContent = 'workspace:' + row.workspaceId
    data.addRecord(record)
    event.setData(data)
    return {
      builder: () => {
        this.WorkspaceDragPreview(row)
      },
      extraInfo: row.workspaceId
    }
  }

  private onWorkspaceDragEnter(row: SessionListRow): void {
    if (row.kind !== 'workspace' ||
      !this.canDropWorkspace(this.workspaceDragSourceId, row.workspaceId)) {
      return
    }
    this.workspaceDropTargetId = row.workspaceId
  }

  private onWorkspaceDragLeave(row: SessionListRow): void {
    if (this.workspaceDropTargetId === row.workspaceId) {
      this.workspaceDropTargetId = ''
    }
  }

  private onWorkspaceDrop(row: SessionListRow, event: DragEvent): void {
    const sourceId: string = this.workspaceDragSourceId
    if (this.canDropWorkspace(sourceId, row.workspaceId)) {
      this.reorderWorkspaceSibling(sourceId, row.workspaceId)
      event.setResult(DragResult.DRAG_SUCCESSFUL)
    } else {
      event.setResult(DragResult.DRAG_FAILED)
    }
    this.clearWorkspaceDragState()
  }

  private clearWorkspaceDragState(): void {
    if (this.workspaceDragSourceId.length > 0 || this.workspaceDropTargetId.length > 0) {
      this.workspaceDragEndAt = Date.now()
    }
    this.workspaceDragSourceId = ''
    this.workspaceDropTargetId = ''
  }

  private reorderWorkspaceSibling(sourceId: string, targetId: string): void {
    const source: WorkspaceInfo | undefined = this.workspaceById(sourceId)
    const target: WorkspaceInfo | undefined = this.workspaceById(targetId)
    if (source === undefined || target === undefined) {
      return
    }
    const parentId: string = this.workspaceParentId(source)
    if (parentId !== this.workspaceParentId(target)) {
      return
    }
    const ordered: WorkspaceInfo[] = this.orderedWorkspaces()
    const order: string[] = []
    for (let i: number = 0; i < ordered.length; i++) {
      order.push(ordered[i].id)
    }
    const siblings: string[] = []
    for (let i: number = 0; i < order.length; i++) {
      const workspace: WorkspaceInfo | undefined = this.workspaceById(order[i])
      if (workspace !== undefined && this.workspaceParentId(workspace) === parentId) {
        siblings.push(order[i])
      }
    }
    const fromIndex: number = siblings.indexOf(sourceId)
    const toIndex: number = siblings.indexOf(targetId)
    if (fromIndex < 0 || toIndex < 0) {
      return
    }
    const reordered: string[] = siblings.slice()
    const moved: string[] = reordered.splice(fromIndex, 1)
    let insertion: number = toIndex
    if (insertion < 0) insertion = 0
    if (insertion > reordered.length) insertion = reordered.length
    reordered.splice(insertion, 0, moved[0])
    const positions: number[] = []
    for (let i: number = 0; i < order.length; i++) {
      if (siblings.indexOf(order[i]) >= 0) {
        positions.push(i)
      }
    }
    const next: string[] = order.slice()
    for (let i: number = 0; i < positions.length; i++) {
      next[positions[i]] = reordered[i]
    }
    this.manualWorkspaceOrder = next
    this.store.setString('workspaceManualOrder', JSON.stringify(next))
  }

  private findSessionGroup(groupKey: string): SessionListGroup | undefined {
    const groups: SessionListGroup[] = this.sessionGroups(this.collapsedWorkspaceKeys)
    for (let i: number = 0; i < groups.length; i++) {
      if (groups[i].key === groupKey) {
        return groups[i]
      }
    }
    return undefined
  }

  private handleGroupDrag(groupKey: string, fromIndex: number, toIndex: number): void {
    if (!this.dragReorderEnabled()) {
      return
    }
    const group: SessionListGroup | undefined = this.findSessionGroup(groupKey)
    if (group === undefined) {
      return
    }
    const sessions: SessionListRow[] = group.sessions
    if (fromIndex < 0 || fromIndex >= sessions.length) {
      return
    }
    const source: SessionListRow = sessions[fromIndex]
    if (source.kind !== 'session' || source.archived) {
      return
    }
    let start: number = fromIndex
    while (start > 0 && !sessions[start - 1].archived &&
      sessions[start - 1].pinned === source.pinned) {
      start--
    }
    let end: number = fromIndex + 1
    while (end < sessions.length && !sessions[end].archived &&
      sessions[end].pinned === source.pinned) {
      end++
    }
    const targetIndex: number = Math.max(start, Math.min(end - 1, toIndex))
    if (fromIndex === targetIndex) {
      return
    }
    const beforeIds: string[] = []
    for (let i: number = start; i < end; i++) {
      beforeIds.push(sessions[i].sessionId)
    }
    const reordered: string[] = beforeIds.slice()
    const moved: string[] = reordered.splice(fromIndex - start, 1)
    reordered.splice(targetIndex - start, 0, moved[0])
    const order: string[] = this.manualOrderWithSessions()
    const positions: number[] = []
    for (let i: number = 0; i < beforeIds.length; i++) {
      const position: number = order.indexOf(beforeIds[i])
      if (position < 0) {
        this.draggingRowKey = ''
        this.sidebarDragNonce++
        return
      }
      positions.push(position)
    }
    positions.sort((a: number, b: number): number => a - b)
    for (let i: number = 0; i < positions.length; i++) {
      order[positions[i]] = reordered[i]
    }
    this.manualSessionOrder = order
    this.store.setString('sessionManualOrder', JSON.stringify(order))
  }

  private onGroupDragLongPress(groupKey: string, index: number): void {
    if (!this.dragReorderEnabled()) {
      return
    }
    const group: SessionListGroup | undefined = this.findSessionGroup(groupKey)
    if (group === undefined || index < 0 || index >= group.sessions.length) {
      return
    }
    const row: SessionListRow = group.sessions[index]
    if (row.kind !== 'session' || row.archived) {
      return
    }
    this.draggingRowKey = row.key
  }

  private onGroupDragStart(groupKey: string, index: number): void {
    this.onGroupDragLongPress(groupKey, index)
  }

  private onGroupDragDrop(groupKey: string, index: number): void {
    this.draggingRowKey = ''
  }

  private resetSidebarModes(): void {
    this.clearRowLongPress()
    this.closeRowMenu()
    this.searching = false
    this.searchQuery = ''
    this.editMode = false
    this.scheduleEditVisual(false)
    this.selectedSessionIds = []
    this.selectionBusy = false
    this.draggingRowKey = ''
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private beginSearch(): void {
    this.closeRowMenu()
    this.clearRowLongPress()
    this.editMode = false
    this.scheduleEditVisual(false)
    this.selectedSessionIds = []
    this.selectionBusy = false
    this.draggingRowKey = ''
    this.searching = true
    setTimeout(() => {
      if (this.searching) {
        try {
          this.getUIContext().getFocusController().requestFocus('sidebar-search')
        } catch (e) {
        }
      }
    }, 80)
  }

  private endSearch(): void {
    this.searching = false
    this.searchQuery = ''
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private beginEditMode(): void {
    this.closeRowMenu()
    this.clearRowLongPress()
    this.searchQuery = ''
    this.searching = false
    this.selectedSessionIds = []
    this.selectionBusy = false
    this.draggingRowKey = ''
    this.editMode = true
    this.scheduleEditVisual(true)
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private endEditMode(): void {
    if (this.selectionBusy) {
      return
    }
    this.editMode = false
    this.selectedSessionIds = []
    this.draggingRowKey = ''
    this.scheduleEditVisual(false)
  }

  private scheduleEditVisual(visible: boolean): void {
    if (this.editVisualTimer >= 0) {
      clearTimeout(this.editVisualTimer)
      this.editVisualTimer = -1
    }
    this.editVisualTimer = setTimeout(() => {
      this.editVisualTimer = -1
      if (this.editMode !== visible) {
        return
      }
      animateTo({ duration: visible ? 280 : 240, curve: Curve.EaseInOut }, () => {
        this.editVisual = visible
      })
    }, 24)
  }

  private sessionSelected(sessionId: string): boolean {
    return this.selectedSessionIds.indexOf(sessionId) >= 0
  }

  private toggleSessionSelected(sessionId: string): void {
    if (this.selectionBusy) {
      return
    }
    const next: string[] = this.selectedSessionIds.slice()
    const index: number = next.indexOf(sessionId)
    if (index >= 0) {
      next.splice(index, 1)
    } else {
      next.push(sessionId)
    }
    this.selectedSessionIds = next
  }

  private editHeadingText(): string {
    if (this.selectedSessionIds.length === 0) {
      return this.t('选择对话', 'Select conversations')
    }
    return this.t('已选择 {n} 个对话', '{n} selected').replace('{n}',
      this.selectedSessionIds.length.toString())
  }

  private selectionTargets(action: string): string[] {
    const targets: string[] = []
    for (let i: number = 0; i < this.selectedSessionIds.length; i++) {
      const sessionId: string = this.selectedSessionIds[i]
      if (this.sessionById(sessionId) === undefined) {
        continue
      }
      const archived: boolean = this.isSessionArchived(sessionId)
      const pinned: boolean = this.isSessionPinned(sessionId)
      if ((action === 'pin' && !archived && !pinned) ||
        (action === 'unpin' && !archived && pinned) ||
        (action === 'archive' && !archived) ||
        (action === 'unarchive' && archived)) {
        targets.push(sessionId)
      }
    }
    return targets
  }

  private canPinSelected(): boolean {
    return this.selectionTargets('pin').length > 0
  }

  private canUnpinSelected(): boolean {
    return this.selectionTargets('unpin').length > 0
  }

  private canArchiveSelected(): boolean {
    return this.selectionTargets('archive').length > 0
  }

  private canUnarchiveSelected(): boolean {
    return this.selectionTargets('unarchive').length > 0
  }

  private async applySelectionAction(action: string): Promise<void> {
    if (this.selectionBusy || this.client === null) {
      return
    }
    const targets: string[] = this.selectionTargets(action)
    if (targets.length === 0) {
      return
    }
    if (action === 'archive') {
      let runningCount: number = 0
      for (let i: number = 0; i < targets.length; i++) {
        const session: SessionInfo | undefined = this.sessionById(targets[i])
        if (session !== undefined && session.running) {
          runningCount++
        }
      }
      if (runningCount > 0) {
        promptAction.showToast({
          message: this.t('进行中的对话不能归档，请先停止生成',
            'Stop running conversations before archiving them.'),
          duration: 2200
        })
        return
      }
    }
    this.draggingRowKey = ''
    this.selectionBusy = true
    try {
      const result: SessionActionResponse = await this.client.updateSessionFlags(action, targets)
      if (result.archivedSessionIds) {
        this.archivedSessionIds = result.archivedSessionIds
      }
      if (result.pinnedSessionIds) {
        this.pinnedSessionIds = result.pinnedSessionIds
      }
      this.selectionBusy = false
      this.syncActiveSessionAfterMutation()
      this.endEditMode()
    } catch (e) {
      const message: string = this.gatewayErrorMessage(e as Error)
      this.selectionBusy = false
      await this.refreshBootstrap(false)
      promptAction.showToast({
        message: this.t('操作失败：', 'Action failed: ') + message,
        duration: 2600
      })
    }
  }

  private gatewayErrorMessage(error: Error): string {
    if (!(error instanceof GatewayError)) {
      return error.message
    }
    if (error.code === 'workspace/session-active') {
      return this.t('进行中的对话不能执行此操作，请先停止生成',
        'Stop the running conversation first.')
    }
    if (error.code === 'workspace/sessions-active') {
      return this.t('工作区中有进行中的对话，请先停止生成',
        'Stop the running conversations in this workspace first.')
    }
    if (error.code === 'sessions/archived') {
      return this.t('已归档的对话不能置顶，请先取消归档',
        'Archived conversations cannot be pinned. Unarchive them first.')
    }
    if (error.code === 'sessions/archived-readonly') {
      return this.t('已归档的对话只读，请先取消归档',
        'Archived conversations are read-only. Unarchive before continuing.')
    }
    if (error.code === 'sessions/rename-unavailable') {
      return this.t('当前 DSH 不支持重命名对话',
        'This DSH version cannot rename conversations.')
    }
    if (error.code === 'workspaces/rename-unavailable') {
      return this.t('当前 DSH 不支持重命名工作区',
        'This DSH version cannot rename workspaces.')
    }
    if (error.code === 'workspaces/archive-all-unavailable') {
      return this.t('当前 DSH 不支持归档工作区内的全部对话',
        'This DSH version cannot archive all conversations in a workspace.')
    }
    if (error.code === 'workspaces/archive-state-unavailable') {
      return this.t('无法确认工作区的归档状态，请刷新后重试',
        'The workspace archive state is unavailable. Refresh and try again.')
    }
    if (error.code === 'workspaces/path-required') {
      return this.t('请输入电脑上的目录路径', 'Enter a directory path on your computer')
    }
    if (error.code === 'workspaces/create-unavailable') {
      return this.t('当前 DSH 不支持添加工作区', 'This DSH version cannot add workspaces.')
    }
    if (error.code === 'workspaces/create-failed') {
      return this.t('无法添加工作区，请确认目录存在且可访问',
        'Could not add the workspace. Check that the directory exists and is accessible.')
    }
    if (error.code === 'workspaces/paths-required') {
      return this.t('工作区至少需要一个文件夹', 'A workspace needs at least one folder.')
    }
    if (error.code === 'workspaces/paths-limit') {
      return this.t('一个工作区最多挂载 64 个文件夹', 'A workspace can contain at most 64 folders.')
    }
    if (error.code === 'workspaces/paths-duplicate') {
      return this.t('同一个文件夹不能重复添加', 'The same folder cannot be added twice.')
    }
    if (error.code === 'workspaces/paths-invalid') {
      return this.t('文件夹路径无效，请确认目录存在且可访问',
        'The folder path is invalid. Check that the directory exists and is accessible.')
    }
    if (error.code === 'workspaces/paths-unavailable') {
      return this.t('当前 DSH 不支持编辑工作区文件夹',
        'This DSH version cannot edit workspace folders.')
    }
    if (error.code === 'workspace/default-primary-protected') {
      return this.t('默认移动对话工作区的主文件夹不能更改',
        'The main folder of the default mobile workspace cannot be changed.')
    }
    if (error.code === 'filesystem/path-invalid') {
      return this.t('请输入电脑上的绝对文件夹路径', 'Enter an absolute folder path on your computer.')
    }
    if (error.code === 'filesystem/directory-unavailable') {
      return this.t('无法打开该文件夹，请确认目录存在且可访问',
        'Could not open the folder. Check that it exists and is accessible.')
    }
    if (error.code === 'sessions/presets-unavailable' || error.code === 'sessions/models-unavailable' ||
      error.code === 'sessions/permissions-unavailable') {
      return this.t('当前 DSH 不支持此对话选项', 'This DSH version does not support this conversation option.')
    }
    if (error.code === 'sessions/preset-invalid') {
      return this.t('所选预设模式不可用', 'The selected preset mode is unavailable.')
    }
    if (error.code === 'sessions/permission-invalid') {
      return this.t('所选对话权限不可用', 'The selected conversation permission is unavailable.')
    }
    if (error.code === 'sessions/model-invalid') {
      return this.t('所选模型或思考强度不可用', 'The selected model or reasoning effort is unavailable.')
    }
    if (error.code === 'sessions/permission-not-live') {
      return this.t('请先打开该对话，再更改权限', 'Open the conversation before changing its permission.')
    }
    if (error.code === 'sessions/options-failed') {
      return this.t('无法应用新对话选项，请确认模型、权限和预设模式仍可用',
        'Could not apply the new-chat options. Check that the model, permission and preset are still available.')
    }
    if (error.code === 'workspace/name-conflict') {
      return this.t('已有同名工作区', 'A workspace with this name already exists.')
    }
    if (error.code === 'workspace/default-protected') {
      return this.t('默认移动对话工作区不能归档或删除',
        'The default mobile workspace cannot be archived or deleted.')
    }
    if (error.code === 'sessions/delete-unavailable') {
      return this.t('需要启用 DSH 归档管理插件才能永久删除对话',
        'Enable the DSH Archive Manager plugin to permanently delete conversations.')
    }
    if (error.code === 'workspaces/archive-unavailable') {
      return this.t('需要启用 DSH 归档管理插件才能归档工作区',
        'Enable the DSH Archive Manager plugin to archive workspaces.')
    }
    if (error.code === 'sessions/title-required' || error.code === 'workspaces/title-required') {
      return this.t('标题不能为空', 'The title cannot be empty.')
    }
    if (error.code === 'session/title-invalid') {
      return this.t('标题无效', 'The title is invalid.')
    }
    if (error.code === 'sessions/not-found') {
      return this.t('对话不存在', 'Conversation not found.')
    }
    if (error.code === 'workspace/not-found') {
      return this.t('工作区不存在', 'Workspace not found.')
    }
    if (error.code === 'sessions/rename-failed' || error.code === 'sessions/delete-failed' ||
      error.code === 'workspaces/rename-failed' || error.code === 'workspaces/archive-all-failed' ||
      error.code === 'workspaces/archive-failed' || error.code === 'workspaces/delete-failed') {
      return this.t('操作失败，请稍后重试', 'Operation failed. Please try again.')
    }
    return error.message
  }

  private editOptionEnabled(kind: string): boolean {
    if (this.selectionBusy) {
      return false
    }
    if (kind === 'pin') {
      return this.canPinSelected() || this.canUnpinSelected()
    }
    return this.canArchiveSelected() || this.canUnarchiveSelected()
  }

  private editPinActionKind(): string {
    if (this.canPinSelected()) {
      return 'pin'
    }
    return this.canUnpinSelected() ? 'unpin' : 'pin'
  }

  private editArchiveActionKind(): string {
    if (this.canArchiveSelected()) {
      return 'archive'
    }
    return this.canUnarchiveSelected() ? 'unarchive' : 'archive'
  }

  private applyEditOption(kind: string): void {
    if (!this.editOptionEnabled(kind)) {
      return
    }
    const action: string = kind === 'pin' ? this.editPinActionKind() : this.editArchiveActionKind()
    this.applySelectionAction(action)
  }

  private sessionTitleById(sessionId: string): string {
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === sessionId) {
        return this.sessions[i].title
      }
    }
    return ''
  }

  private clearLongPressTimerOnly(): void {
    if (this.pressTimer >= 0) {
      clearTimeout(this.pressTimer)
      this.pressTimer = -1
    }
  }

  private clearRowLongPress(): void {
    this.clearLongPressTimerOnly()
    this.pressKey = ''
    this.pressRow = null
    if (this.longPressClearTimer >= 0) {
      clearTimeout(this.longPressClearTimer)
      this.longPressClearTimer = -1
    }
    if (this.longPressOpenedKey.length > 0) {
      const openedKey: string = this.longPressOpenedKey
      this.longPressClearTimer = setTimeout(() => {
        this.longPressClearTimer = -1
        if (this.longPressOpenedKey === openedKey) {
          this.longPressOpenedKey = ''
        }
      }, 350)
    }
  }

  private beginRowLongPress(row: SessionListRow, x: number, y: number): void {
    this.clearRowLongPress()
    this.longPressOpenedKey = ''
    if (this.editMode || this.selectionBusy || this.rowActionBusy || this.showSettings ||
      this.rowMenuKey.length > 0) {
      return
    }
    if (row.kind === 'ungrouped' || (row.kind === 'workspace' && row.workspaceId.length === 0)) {
      return
    }
    this.pressKey = row.key
    this.pressRow = row
    this.pressX = x
    this.pressY = y
    this.pressTimer = setTimeout(() => {
      this.pressTimer = -1
      const pressed: SessionListRow | null = this.pressRow
      this.pressKey = ''
      this.pressRow = null
      if (pressed === null || this.editMode || this.selectionBusy) {
        return
      }
      this.longPressOpenedKey = pressed.key
      this.openRowMenu(pressed)
    }, 420)
  }

  private moveRowLongPress(row: SessionListRow, x: number, y: number): void {
    if (this.pressTimer < 0 || this.pressKey !== row.key) {
      return
    }
    if (Math.abs(x - this.pressX) > 12 || Math.abs(y - this.pressY) > 12) {
      this.clearLongPressTimerOnly()
      this.pressKey = ''
      this.pressRow = null
    }
  }

  private consumeLongPressClick(row: SessionListRow): boolean {
    if (this.longPressOpenedKey === row.key) {
      this.longPressOpenedKey = ''
      return true
    }
    return false
  }

  private sessionRowAccessibilityDescription(sessionId: string): string {
    if (this.editMode) {
      return this.sessionSelected(sessionId)
        ? this.t('已选择，双击切换', 'Selected. Double tap to toggle.')
        : this.t('未选择，双击选择', 'Not selected. Double tap to select.')
    }
    return this.t('长按可管理对话', 'Long press to manage conversations')
  }

  private areaGlobalTop(area: Area): number {
    if (area.globalPosition === undefined || area.globalPosition.y === undefined) {
      return 0
    }
    return parseFloat(area.globalPosition.y.toString())
  }

  private setSidebarVisible(visible: boolean): void {
    if (this.showSidebar === visible) {
      return
    }
    animateTo({ duration: 320, curve: Curve.EaseInOut }, () => {
      this.showSidebar = visible
    })
  }

  private openRowMenu(row: SessionListRow): void {
    if (row.kind === 'ungrouped' || (row.kind === 'workspace' && row.workspaceId.length === 0)) {
      return
    }
    let top: number = this.sidebarListTop
    const recorded: number | undefined = this.rowMenuTops.get(row.key)
    if (recorded !== undefined) {
      top = recorded
    }
    const needed: number = row.kind === 'workspace' ? 204 : 150
    const listBottom: number = this.sidebarListBottom > 0
      ? this.sidebarListBottom
      : top + 300
    this.rowMenuAbove = top + needed + 24 > listBottom && top > this.sidebarListTop + 40
    this.rowMenuKind = row.kind
    this.rowMenuTargetId = row.kind === 'workspace' ? row.workspaceId : row.sessionId
    this.rowActionBusy = false
    this.rowMenuKey = row.key
  }

  private closeRowMenu(): void {
    this.rowMenuKey = ''
    this.rowActionBusy = false
  }

  private isRowMenuTarget(rowKey: string): boolean {
    return this.rowMenuKey.length > 0 && this.rowMenuKey === rowKey
  }

  // Fully transparent form of the current sidebar background for edge fades.
  private sidebarFadeEdge(): string {
    const bg: string = this.pal().sidebarBg
    return bg.length === 7 ? '#00' + bg.substring(1) : '#00000000'
  }

  private onRowMenuAction(action: string): void {
    const kind: string = this.rowMenuKind
    const targetId: string = this.rowMenuTargetId
    this.closeRowMenu()
    if (kind === 'session') {
      if (action === 'rename') {
        this.openRenameDialog('session', targetId)
      } else if (action === 'pin' || action === 'unpin') {
        this.changeSessionPinned(targetId, action === 'pin')
      } else if (action === 'delete') {
        this.openConfirmDialog('delete-session', targetId, this.sessionTitleById(targetId))
      }
      return
    }
    if (kind === 'workspace') {
      const title: string = this.workspaceTitleById(targetId)
      if (action === 'edit') {
        this.openWorkspaceEditor(targetId)
      } else if (action === 'archive-all-sessions') {
        this.openConfirmDialog('archive-all', targetId, title)
      } else if (action === 'archive-workspace') {
        this.openConfirmDialog('archive-workspace', targetId, title)
      } else if (action === 'delete-workspace') {
        this.openConfirmDialog('delete-workspace', targetId, title)
      }
    }
  }

  private async changeSessionPinned(sessionId: string, pin: boolean): Promise<void> {
    if (this.client === null || this.rowActionBusy) {
      return
    }
    this.rowActionBusy = true
    try {
      const result: SessionActionResponse = await this.client.updateSessionFlags(pin ? 'pin' : 'unpin', [sessionId])
      if (result.archivedSessionIds) {
        this.archivedSessionIds = result.archivedSessionIds
      }
      if (result.pinnedSessionIds) {
        this.pinnedSessionIds = result.pinnedSessionIds
      }
      this.rowActionBusy = false
    } catch (e) {
      this.rowActionBusy = false
      promptAction.showToast({
        message: this.t('操作失败：', 'Action failed: ') + this.gatewayErrorMessage(e as Error),
        duration: 2600
      })
    }
  }

  private openRenameDialog(kind: string, targetId: string): void {
    this.renameKind = kind
    this.renameTargetId = targetId
    this.renameDraft = kind === 'session'
      ? this.sessionTitleById(targetId)
      : this.workspaceTitleById(targetId)
    this.renameError = ''
    this.renameBusy = false
    setTimeout(() => {
      if (this.renameKind.length > 0) {
        try {
          this.getUIContext().getFocusController().requestFocus('rename-input')
        } catch (e) {
        }
      }
    }, 120)
  }

  private openAddWorkspaceDialog(): void {
    this.closeRowMenu()
    this.clearRowLongPress()
    this.workspacePathDraft = ''
    this.workspaceTitleDraft = ''
    this.workspaceAddError = ''
    this.workspaceAddBusy = false
    this.showAddWorkspace = false
    this.openFolderBrowser('add', '')
  }

  private closeAddWorkspaceDialog(): void {
    if (this.workspaceAddBusy) {
      return
    }
    this.showAddWorkspace = false
    this.workspacePathDraft = ''
    this.workspaceTitleDraft = ''
    this.workspaceAddError = ''
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private async submitAddWorkspace(): Promise<void> {
    if (this.workspaceAddBusy || this.client === null) {
      return
    }
    const directory: string = this.workspacePathDraft.trim()
    if (directory.length === 0) {
      this.workspaceAddError = this.t('请输入电脑上的目录路径',
        'Enter a directory path on your computer')
      return
    }
    const title: string = this.workspaceTitleDraft.trim()
    this.workspaceAddBusy = true
    this.workspaceAddError = ''
    try {
      const result = await this.client.createWorkspace(directory, title)
      this.workspaceAddBusy = false
      this.showAddWorkspace = false
      this.workspacePathDraft = ''
      this.workspaceTitleDraft = ''
      try {
        this.getUIContext().getFocusController().clearFocus()
      } catch (e) {
      }
      await this.refreshBootstrap(false)
      promptAction.showToast({
        message: result.created === false
          ? this.t('该目录已经是工作区', 'This directory is already a workspace')
          : this.t('已添加工作区', 'Workspace added'),
        duration: 1800
      })
    } catch (e) {
      this.workspaceAddBusy = false
      this.workspaceAddError = this.gatewayErrorMessage(e as Error)
    }
  }

  private closeRenameDialog(): void {
    if (this.renameBusy) {
      return
    }
    this.renameKind = ''
    this.renameTargetId = ''
    this.renameDraft = ''
    this.renameError = ''
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private async saveRename(): Promise<void> {
    if (this.renameBusy || this.client === null || this.renameKind.length === 0) {
      return
    }
    const title: string = this.renameDraft.trim()
    if (title.length === 0) {
      this.renameError = this.t('标题不能为空', 'The title cannot be empty.')
      return
    }
    const kind: string = this.renameKind
    const targetId: string = this.renameTargetId
    this.renameBusy = true
    this.renameError = ''
    try {
      if (kind === 'session') {
        const result = await this.client.renameSession(targetId, title)
        const finalTitle: string = result.title && result.title.length > 0 ? result.title : title
        const next: SessionInfo[] = []
        for (let i: number = 0; i < this.sessions.length; i++) {
          const item: SessionInfo = this.sessions[i]
          if (item.id === targetId) {
            next.push({
              id: item.id,
              title: finalTitle,
              workspaceId: item.workspaceId,
              running: item.running,
              updatedAt: item.updatedAt,
              preset: item.preset
            })
          } else {
            next.push(item)
          }
        }
        this.sessions = next
        if (this.activeSessionId === targetId) {
          this.activeSessionTitle = finalTitle
        }
      } else {
        const result = await this.client.renameWorkspace(targetId, title)
        const finalTitle: string = result.title && result.title.length > 0 ? result.title : title
        const next: WorkspaceInfo[] = []
        for (let i: number = 0; i < this.workspaces.length; i++) {
          const item: WorkspaceInfo = this.workspaces[i]
          if (item.id === targetId) {
            next.push({
              id: item.id,
              title: finalTitle,
              path: item.path,
              isDefault: item.isDefault,
              sessionIds: item.sessionIds,
              parentId: item.parentId
            })
          } else {
            next.push(item)
          }
        }
        this.workspaces = next
      }
      this.renameBusy = false
      this.renameKind = ''
      this.renameDraft = ''
      try {
        this.getUIContext().getFocusController().clearFocus()
      } catch (e) {
      }
    } catch (e) {
      this.renameBusy = false
      this.renameError = this.gatewayErrorMessage(e as Error)
    }
  }

  private openConfirmDialog(kind: string, targetId: string, title: string): void {
    this.confirmKind = kind
    this.confirmTargetId = targetId
    this.confirmTargetTitle = title
    this.confirmError = ''
    this.confirmBusy = false
  }

  private closeConfirmDialog(): void {
    if (this.confirmBusy) {
      return
    }
    this.confirmKind = ''
    this.confirmTargetId = ''
    this.confirmTargetTitle = ''
    this.confirmError = ''
  }

  private confirmTitle(): string {
    if (this.confirmKind === 'delete-session') {
      return this.t('删除对话？', 'Delete conversation?')
    }
    if (this.confirmKind === 'archive-all') {
      return this.t('归档所有会话？', 'Archive all conversations?')
    }
    if (this.confirmKind === 'archive-workspace') {
      return this.t('归档工作区？', 'Archive workspace?')
    }
    return this.t('删除工作区？', 'Delete workspace?')
  }

  private confirmMessage(): string {
    let keyZh: string = ''
    let keyEn: string = ''
    if (this.confirmKind === 'delete-session') {
      keyZh = '“{title}” 将被永久删除，电脑和移动端的记录都会移除，无法恢复。'
      keyEn = '“{title}” will be permanently deleted on both the computer and this device. This cannot be undone.'
    } else if (this.confirmKind === 'archive-all') {
      keyZh = '“{title}” 中所有未归档的对话都会归档，工作区保留。进行中的对话会阻止此操作。'
      keyEn = 'All unarchived conversations in “{title}” will be archived and the workspace is kept. Running conversations must stop first.'
    } else if (this.confirmKind === 'archive-workspace') {
      keyZh = '“{title}” 会从 DSH 和 App 的工作区列表中隐藏；对话仍保留，可在 DSH 归档管理器中恢复。'
      keyEn = '“{title}” will be hidden from workspace lists in DSH and this App. Conversations are kept and can be restored from DSH Archive Manager.'
    } else {
      keyZh = '工作区 “{title}” 会从 DSH 移除，目录和对话记录保留；其中的对话会移到“未分组”。'
      keyEn = 'Workspace “{title}” will be removed from DSH. Files and transcripts are kept and its conversations move to Ungrouped.'
    }
    return this.t(keyZh, keyEn).split('{title}').join(this.confirmTargetTitle)
  }

  private confirmActionLabel(): string {
    if (this.confirmKind === 'delete-session') {
      return this.t('永久删除', 'Delete permanently')
    }
    if (this.confirmKind === 'delete-workspace') {
      return this.t('删除工作区', 'Delete workspace')
    }
    return this.t('归档', 'Archive')
  }

  private confirmIsDestructive(): boolean {
    return this.confirmKind === 'delete-session' || this.confirmKind === 'delete-workspace'
  }

  private async saveConfirmedAction(): Promise<void> {
    if (this.confirmBusy || this.client === null || this.confirmKind.length === 0) {
      return
    }
    const kind: string = this.confirmKind
    const targetId: string = this.confirmTargetId
    this.confirmBusy = true
    this.confirmError = ''
    try {
      if (kind === 'delete-session') {
        await this.client.deleteSession(targetId)
      } else if (kind === 'archive-all') {
        const result = await this.client.archiveAllWorkspaceSessions(targetId)
        if (result.archivedSessionIds) {
          this.archivedSessionIds = result.archivedSessionIds
        }
      } else if (kind === 'archive-workspace') {
        await this.client.archiveWorkspace(targetId)
      } else if (kind === 'delete-workspace') {
        await this.client.deleteWorkspace(targetId)
      }
      this.confirmBusy = false
      this.confirmKind = ''
      await this.refreshBootstrap(false)
      this.syncActiveSessionAfterMutation()
    } catch (e) {
      this.confirmBusy = false
      this.confirmError = this.gatewayErrorMessage(e as Error)
    }
  }

  private syncActiveSessionAfterMutation(): void {
    if (this.activeSessionId.length === 0) {
      return
    }
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === this.activeSessionId &&
        this.archivedSessionIds.indexOf(this.activeSessionId) < 0) {
        this.activeWorkspaceId = this.sessions[i].workspaceId
        return
      }
    }
    this.stopStream()
    this.currentPage = 'chat'
    this.activeSessionId = ''
    this.activeSessionTitle = ''
    this.activeWorkspaceId = this.preferredWorkspaceId()
    this.messages = []
    this.liveText = ''
    this.liveReasoning = ''
    this.showReasoning = false
    this.expandedTraceIds = []
    this.running = false
    this.liveAttemptId = ''
  }

  private languageLabel(): string {
    if (this.languageMode === 'system') {
      return this.t('跟随系统', 'Follow system')
    }
    if (isSupportedLocale(this.languageMode)) {
      return localeName(this.languageMode)
    }
    return this.languageMode
  }

  private languageUnsupported(): boolean {
    return this.languageMode !== 'system' && !isSupportedLocale(this.languageMode)
  }

  private appearanceLabel(): string {
    if (this.appearanceMode === 'light') {
      return this.t('浅色', 'Light')
    }
    if (this.appearanceMode === 'dark') {
      return this.t('深色', 'Dark')
    }
    return this.t('跟随系统', 'System')
  }

  private languageName(mode: string): string {
    if (mode === 'system') {
      return this.t('跟随系统', 'Follow system')
    }
    return localeName(mode)
  }

  private fontLevelLabel(): string {
    const index: number = this.followSystem ? FONT_DEFAULT_LEVEL : this.fontLevel
    const zh: string[] = ['特小', '较小', '小', '标准', '较大', '大', '特大']
    const en: string[] = ['Extra small', 'Small', 'Compact', 'Default', 'Large', 'Extra large', 'Largest']
    return this.t(zh[index], en[index])
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        if (this.hasToken && this.isWide) {
          Stack({ alignContent: Alignment.TopStart }) {
            this.Sidebar()
          }
          .width(this.showSidebar ? this.currentSidebarWidth() : 0)
          .height('100%')
          .translate({ x: this.showSidebar ? 0 : -this.currentSidebarWidth() })
          .clip(true)
          .hitTestBehavior(this.showSidebar ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.showSidebar ? 'auto' : 'no-hide-descendants')
        }
        Column() {
          if (this.booting) {
            this.BootView()
          } else if (!this.hasToken) {
            this.SetupView()
          } else {
            this.ConversationView()
          }
        }
        .layoutWeight(1)
        .height('100%')
        .backgroundColor(this.pal().chatBg)
      }
      .width('100%')
      .height('100%')
      .translate({
        x: this.hasToken && !this.isWide && this.showSidebar ? SIDEBAR_DEFAULT_WIDTH : 0
      })
      .backgroundColor(this.pal().chatBg)

      if (this.hasToken && this.isWide && this.showSidebar) {
        this.PaneResizer()
      }

      if (this.hasToken && !this.isWide) {
        Stack({ alignContent: Alignment.TopStart }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(this.pal().scrim)
            .opacity(this.showSidebar ? 1 : 0)
            .onClick(() => {
              this.resetSidebarModes()
              this.setSidebarVisible(false)
            })
          Column() {
            this.Sidebar()
          }
          .width(SIDEBAR_DEFAULT_WIDTH)
          .height('100%')
          .translate({ x: this.showSidebar ? 0 : -SIDEBAR_DEFAULT_WIDTH })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(this.showSidebar ? HitTestMode.Default : HitTestMode.None)
        .accessibilityLevel(this.showSidebar ? 'auto' : 'no-hide-descendants')
      }
      if (this.showViewOptions) {
        this.SessionViewOptionsSheet()
      }
      if (this.showSettings) {
        this.SettingsView()
      }
      if (this.showLanguagePicker) {
        this.LanguageDialog()
      }
      if (this.showRevokeConfirm) {
        this.RevokeDeviceDialog()
      }
      if (this.renameKind.length > 0) {
        this.RenameDialog()
      }
      if (this.confirmKind.length > 0) {
        this.ActionConfirmDialog()
      }
      if (this.showAddWorkspace) {
        this.AddWorkspaceDialog()
      }
      if (this.editingWorkspaceId.length > 0) {
        this.EditWorkspaceDialog()
      }
      if (this.showFolderBrowser) {
        this.FolderBrowserDialog()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().chatBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const width: number = parseInt(newValue.width.toString())
      this.viewportWidth = width
      const wide: boolean = width >= WIDE_LAYOUT_MIN_WIDTH
      if (wide !== this.isWide) {
        this.isWide = wide
        this.showSidebar = wide
      }
    })
  }

  @Builder
  BrandMark(size: number, glyph: number) {
    Stack({ alignContent: Alignment.Center }) {
      Text('✦')
        .fontSize(glyph)
        .fontColor('#FFFFFF')
        .fontWeight(FontWeight.Bold)
    }
    .width(size)
    .height(size)
    .backgroundColor(this.pal().accent)
    .borderRadius(size * 0.32)
  }

  @Builder
  BootView() {
    Column() {
      this.BrandMark(56, 26)
      LoadingProgress()
        .width(28)
        .height(28)
        .color(this.pal().accent)
        .margin({ top: 22 })
      Text(this.t('正在读取本机配对信息…', 'Loading your saved pairing…'))
        .fontSize(this.fs(13))
        .fontColor(this.pal().textSecondary)
        .margin({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.pal().chatBg)
  }

  @Builder
  SetupView() {
    Column() {
      Scroll() {
        Column() {
          this.BrandMark(58, 28)
          Text('DSH')
            .fontSize(this.fs(34))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal().text)
            .margin({ top: 14 })
          Text(this.t('连接到电脑上的 DeepSeek Harness', 'Connect to DeepSeek Harness on your computer'))
            .fontSize(this.fs(18))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().text)
            .textAlign(TextAlign.Center)
            .margin({ top: 8 })
          Text(this.t('会话、模型和工具都留在电脑上，手机和平板只是随身的入口。',
            'Sessions, models and tools stay on your computer. This device is simply the pocket entrance.'))
            .fontSize(this.fs(13))
            .lineHeight(this.fs(20))
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .margin({ top: 8 })

          Column() {
            Text(this.t('电脑地址', 'Computer address'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textSecondary)
              .alignSelf(ItemAlign.Start)
            TextInput({ text: this.serverUrl, placeholder: 'http://192.168.1.10:17890' })
              .height(44)
              .backgroundColor(this.pal().inputBg)
              .borderRadius(14)
              .fontSize(this.fs(15))
              .fontColor(this.pal().text)
              .placeholderColor(this.pal().textMuted)
              .padding({ left: 14, right: 14 })
              .margin({ top: 6 })
              .onChange((value: string) => {
                this.serverUrl = value
              })
            Text(this.t('配对码', 'Pairing code'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textSecondary)
              .alignSelf(ItemAlign.Start)
              .margin({ top: 16 })
            TextInput({
              text: this.pairCode,
              placeholder: this.t('电脑配对页上的 8 位数字', '8-digit code on your computer')
            })
              .height(44)
              .type(InputType.Number)
              .maxLength(8)
              .backgroundColor(this.pal().inputBg)
              .borderRadius(14)
              .fontSize(this.fs(18))
              .letterSpacing(2)
              .fontColor(this.pal().text)
              .placeholderColor(this.pal().textMuted)
              .padding({ left: 14, right: 14 })
              .margin({ top: 6 })
              .onChange((value: string) => {
                this.pairCode = value
              })
            if (this.setupError.length > 0) {
              Text(this.setupError)
                .fontSize(this.fs(12))
                .fontColor(this.pal().danger)
                .margin({ top: 12 })
            }
            Button(this.loading ? this.t('正在连接电脑…', 'Connecting…') : this.t('连接并配对', 'Connect & pair'))
              .width('100%')
              .height(46)
              .fontSize(this.fs(15))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().onAccent)
              .backgroundColor(this.pal().accent)
              .borderRadius(23)
              .enabled(!this.loading)
              .margin({ top: 18 })
              .onClick(() => {
                this.pairAndConnect()
              })
          }
          .width('100%')
          .padding(18)
          .backgroundColor(this.pal().card)
          .borderRadius(22)
          .border({ width: 1, color: this.pal().borderSoft })
          .margin({ top: 28 })

          Column() {
            Text(this.t('如何找到地址和配对码', 'Where to find the address and code'))
              .fontSize(this.fs(13))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().text)
              .margin({ bottom: 5 })
            Text(this.t(
              '在电脑浏览器打开 http://127.0.0.1:17890\n把页面上的局域网地址和配对码填到上面。\n手机、平板与电脑需要连接同一局域网。',
              'Open http://127.0.0.1:17890 in your computer browser.\nCopy its LAN address and pairing code above.\nKeep this device and the computer on the same network.'))
              .fontSize(this.fs(12))
              .lineHeight(this.fs(19))
              .fontColor(this.pal().textSecondary)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .margin({ top: 22, bottom: 24 })
        }
        .width('100%')
        .constraintSize({ maxWidth: 470 })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 18, right: 18, top: 24 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().chatBg)
  }

  @Builder
  TopBar() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        this.AppIcon('menu', 22, 'primary')
      }
        .width(42)
        .height(40)
        .onClick(() => {
          this.setSidebarVisible(!this.showSidebar)
        })
      Column() {
        Row() {
          Text(this.displayTitle())
            .fontSize(this.fs(16))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (this.activeSessionPresetLabel().length > 0) {
            Text(this.activeSessionPresetLabel())
              .fontSize(this.fs(10))
              .fontColor(this.pal().accent)
              .backgroundColor(this.pal().accentSoft)
              .borderRadius(8)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .margin({ left: 8 })
              .maxLines(1)
          }
        }
        .alignItems(VerticalAlign.Center)
        Text(this.running ? this.t('DSH 正在回答…', 'DSH is answering…') :
          (this.online ? this.t('DSH · 电脑在线', 'DSH · Online') : this.t('电脑离线', 'Computer offline')))
          .fontSize(this.fs(11))
          .fontColor(this.running ? this.pal().accent :
            (this.online ? this.pal().textMuted : this.pal().danger))
          .margin({ top: 1 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 4 })

      if (this.refreshing) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(this.pal().accent)
          .margin({ right: 10 })
      } else {
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('refresh', 20, 'muted')
        }
          .width(38)
          .height(40)
          .onClick(() => {
            if (!this.refreshing) {
              this.refreshBootstrap(false)
            }
          })
      }
      Stack({ alignContent: Alignment.Center }) {
        this.AppIcon('plus_circle', 23, 'primary')
      }
        .width(40)
        .height(40)
        .onClick(() => {
          this.newChat()
          if (!this.isWide) {
            this.setSidebarVisible(false)
          }
        })
    }
    .width('100%')
    .padding({ left: 6, right: 8, top: 6, bottom: 4 })
    .backgroundColor(this.pal().chatBg)
  }

  @Builder
  SidebarHeader() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        Text(this.t('工作区', 'Workspace'))
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.pal().text)
          .maxLines(1)
        Blank()
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('search', 20, 'secondary')
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .onClick(() => {
          this.beginSearch()
        })
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('view_options', 20, 'secondary')
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .onClick(() => {
          this.showViewOptions = true
        })
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('folder_plus', 18, 'secondary')
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .accessibilityText(this.t('添加工作区', 'Add workspace'))
        .onClick(() => {
          this.openAddWorkspaceDialog()
        })
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('edit', 19, 'secondary')
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .onClick(() => {
          this.beginEditMode()
        })
      }
      .width('100%')
      .height(50)
      .padding({ left: 16, right: 8 })
      .alignItems(VerticalAlign.Center)
      .opacity(this.editMode || this.searching ? 0 : 1)
      .animation({
        duration: this.editMode || this.searching ? 140 : 180,
        curve: Curve.EaseOut,
        delay: this.editMode || this.searching ? 0 : 140
      })
      .hitTestBehavior(this.editMode || this.searching ? HitTestMode.None : HitTestMode.Default)
      .enabled(!this.editMode && !this.searching)
      .accessibilityLevel(this.editMode || this.searching ? 'no-hide-descendants' : 'auto')

      Row() {
        Text(this.editHeadingText())
          .fontSize(this.fs(16))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('close', 18, 'accent')
        }
          .width(36)
          .height(36)
          .borderRadius(18)
          .accessibilityText(this.t('退出编辑', 'Done'))
          .onClick(() => {
            this.endEditMode()
          })
      }
      .width('100%')
      .height(50)
      .padding({ left: 16, right: 8 })
      .alignItems(VerticalAlign.Center)
      .opacity(this.editMode ? 1 : 0)
      .animation({
        duration: this.editMode ? 180 : 140,
        curve: Curve.EaseOut,
        delay: this.editMode ? 140 : 0
      })
      .hitTestBehavior(this.editMode ? HitTestMode.Default : HitTestMode.None)
      .enabled(this.editMode)
      .accessibilityLevel(this.editMode ? 'auto' : 'no-hide-descendants')

      if (this.searching) {
        Column() {
          Row() {
            this.AppIcon('search', 18, 'muted')
            TextInput({ text: this.searchQuery, placeholder: this.t('搜索对话…', 'Search chats…') })
              .id('sidebar-search')
              .layoutWeight(1)
              .height(40)
              .fontSize(this.fs(15))
              .fontColor(this.pal().text)
              .placeholderColor(this.pal().textMuted)
              .backgroundColor('#00000000')
              .padding({ left: 6, right: 6, top: 0, bottom: 0 })
              .defaultFocus(true)
              .onChange((value: string) => {
                this.searchQuery = value
              })
            Stack({ alignContent: Alignment.Center }) {
              this.AppIcon('close', 15, 'muted')
            }
            .width(32)
            .height(32)
            .borderRadius(16)
            .onClick(() => {
              this.endSearch()
            })
          }
          .width('100%')
          .height(42)
          .padding({ left: 10, right: 6 })
          .backgroundColor(this.pal().surfaceSoft)
          .borderRadius(21)
        }
        .width('100%')
        .height(50)
        .padding({ left: 14, right: 14, top: 4, bottom: 4 })
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height(50)
  }

  @Builder
  ThreeDots() {
    Row({ space: 2 }) {
      Circle({ width: 3, height: 3 })
        .fill(this.iconColor('selected'))
      Circle({ width: 3, height: 3 })
        .fill(this.iconColor('selected'))
      Circle({ width: 3, height: 3 })
        .fill(this.iconColor('selected'))
    }
    .height(28)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  EditFooterOption(kind: string) {
    Row() {
      Text(kind === 'pin'
        ? (this.editPinActionKind() === 'unpin'
          ? this.t('取消置顶', 'Unpin') : this.t('置顶', 'Pin'))
        : (this.editArchiveActionKind() === 'unarchive'
          ? this.t('取消归档', 'Unarchive') : this.t('归档', 'Archive')))
        .fontSize(this.fs(14))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.editOptionEnabled(kind) ? this.pal().accent : this.pal().textMuted)
        .opacity(this.editOptionEnabled(kind) ? 1 : 0.45)
    }
    .layoutWeight(1)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .enabled(this.editOptionEnabled(kind))
    .onClick(() => {
      this.applyEditOption(kind)
    })
  }

  @Builder
  RowMenuItem(action: string, labelZh: string, labelEn: string, iconName: string, danger: boolean) {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (action === 'archive-workspace') {
          this.FolderGlyph(18, danger ? 'danger' : 'secondary')
        } else {
          this.AppIcon(iconName, 18, danger ? 'danger' : 'secondary')
        }
      }
      .width(24)
      .height(24)
      Text(this.t(labelZh, labelEn))
        .fontSize(this.fs(14))
        .fontColor(danger ? this.pal().danger : this.pal().text)
        .maxLines(1)
        .margin({ left: 10 })
        .layoutWeight(1)
    }
    .width('100%')
    .height(44)
    .padding({ left: 14, right: 14 })
    .alignItems(VerticalAlign.Center)
    .enabled(!this.rowActionBusy)
    .onClick(() => {
      this.onRowMenuAction(action)
    })
  }

  // Short fade/scale transition for row menus so opening and closing do not
  // visibly flicker; the popup backdrop blur is disabled so dark-theme rounded
  // corners have no light fringe.
  private rowMenuTransition(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
        .animation({ duration: 130, curve: Curve.EaseOut }),
      TransitionEffect.OPACITY.animation({ duration: 90, curve: Curve.EaseIn })
    )
  }

  @Builder
  RowActionMenu() {
    Column() {
      if (this.rowMenuKind === 'session') {
        this.RowMenuItem('rename', '重命名', 'Rename', 'edit', false)
        if (!this.isSessionArchived(this.rowMenuTargetId)) {
          if (this.isSessionPinned(this.rowMenuTargetId)) {
            this.RowMenuItem('unpin', '取消置顶', 'Unpin', 'pin', false)
          } else {
            this.RowMenuItem('pin', '置顶', 'Pin', 'pin', false)
          }
        }
        Divider()
          .color(this.pal().borderSoft)
          .margin({ left: 14, right: 14 })
        this.RowMenuItem('delete', '删除', 'Delete', 'trash', true)
      } else {
        this.RowMenuItem('edit', '编辑工作区', 'Edit workspace', 'edit', false)
        this.RowMenuItem('archive-all-sessions', '归档所有会话', 'Archive all conversations', 'archive', false)
        this.RowMenuItem('archive-workspace', '归档工作区', 'Archive workspace', 'folder', false)
        Divider()
          .color(this.pal().borderSoft)
          .margin({ left: 14, right: 14 })
        this.RowMenuItem('delete-workspace', '删除工作区', 'Delete workspace', 'trash', true)
      }
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .backgroundColor(this.pal().card)
    .borderRadius(18)
    .shadow({ radius: 28, color: this.pal().floatingShadow, offsetY: 10 })
  }

  @Builder
  WorkspaceDragPreview(row: SessionListRow) {
    Row() {
      this.FolderGlyph(17, 'secondary')
      Text(this.workspaceTitleForRow(row))
        .fontSize(this.fs(15))
        .fontColor(this.pal().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: 6 })
    }
    .constraintSize({ maxWidth: 240 })
    .padding({ left: 12, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.pal().card)
    .borderRadius(14)
    .border({ width: 1, color: this.pal().borderSoft })
    .shadow({ radius: 16, color: this.pal().floatingShadow, offsetY: 6 })
  }

  @Builder
  SidebarGroupRow(row: SessionListRow) {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        this.FolderGlyph(17, 'secondary')
      }
      .width(20)
      .height(28)
      Text(this.workspaceTitleForRow(row))
        .fontSize(this.fs(15))
        .fontWeight(FontWeight.Regular)
        .fontColor(this.pal().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: 4 })
      if (row.kind === 'workspace') {
        Row() {
          Blank()
        }
        .width(28)
        .height(32)
        .bindPopup(this.rowMenuKey === row.key, {
          builder: this.RowActionMenu,
          placement: this.rowMenuAbove ? Placement.TopRight : Placement.BottomRight,
          enableArrow: false,
          autoCancel: true,
          mask: false,
          popupColor: this.pal().card,
          radius: 18,
          width: 224,
          backgroundBlurStyle: BlurStyle.NONE,
          transition: this.rowMenuTransition(),
          onStateChange: (event: PopupStateChangeParam) => {
            if (this.rowMenuKey === row.key && !event.isVisible) {
              this.rowMenuKey = ''
              this.rowActionBusy = false
            }
          }
        })
        .onAreaChange((oldValue: Area, newValue: Area) => {
          this.rowMenuTops.set(row.key, this.areaGlobalTop(newValue))
        })
      } else {
        Blank().width(28)
      }
    }
    .width('100%')
    .padding({ left: 10 + row.depth * 18, right: 8, top: 10, bottom: 4 })
    .borderRadius(14)
    .backgroundColor(row.kind === 'workspace' && this.workspaceDropTargetId === row.workspaceId
      ? this.pal().accentSoft
      : (this.isRowMenuTarget(row.key) ? this.pal().rowMenuTargetBg : '#00000000'))
    .opacity(row.kind === 'workspace' && this.workspaceDragSourceId === row.workspaceId ? 0.55 : 1)
    .alignItems(VerticalAlign.Center)
    .accessibilityDescription(row.kind === 'workspace'
      ? (this.workspaceDragEnabled()
        ? this.t('点击展开或收起，长按拖动排序', 'Click to expand or collapse; long press to reorder')
        : this.t('点击展开或收起，长按管理工作区', 'Click to expand or collapse; long press to manage workspace'))
      : this.t('点击展开或收起', 'Click to expand or collapse'))
    .draggable(this.workspaceDragEnabled() && row.kind === 'workspace')
    .allowDrop(this.workspaceDragEnabled() && row.kind === 'workspace'
      ? [uniformTypeDescriptor.UniformDataType.PLAIN_TEXT] : null)
    .onDragStart((event: DragEvent): DragItemInfo => {
      return this.onWorkspaceDragStart(row, event)
    })
    .onDragEnter((event: DragEvent): void => {
      this.onWorkspaceDragEnter(row)
    })
    .onDragLeave((event: DragEvent): void => {
      this.onWorkspaceDragLeave(row)
    })
    .onDrop((event: DragEvent): void => {
      this.onWorkspaceDrop(row, event)
    })
    .onDragEnd((event: DragEvent): void => {
      this.clearWorkspaceDragState()
    })
    .onTouch((event: TouchEvent) => {
      if (row.kind !== 'workspace') {
        return
      }
      if (event.type === TouchType.Down) {
        if (event.touches.length > 0) {
          this.beginRowLongPress(row, event.touches[0].windowX, event.touches[0].windowY)
        }
      } else if (event.type === TouchType.Move) {
        if (event.touches.length > 0) {
          this.moveRowLongPress(row, event.touches[0].windowX, event.touches[0].windowY)
        }
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.clearRowLongPress()
      }
    })
    .onClick(() => {
      if (row.kind === 'workspace' && this.workspaceDragEndAt > 0 &&
        Date.now() - this.workspaceDragEndAt < 350) {
        this.workspaceDragEndAt = 0
        return
      }
      if (this.consumeLongPressClick(row)) {
        return
      }
      this.toggleWorkspaceGroup(row.key)
    })
  }

  @Builder
  SidebarSessionRow(row: SessionListRow) {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (!this.editMode && this.isSessionRunning(row.sessionId)) {
          Circle({ width: 7, height: 7 })
            .fill(this.pal().accent)
        }
      }
      .width(24)
      .height(28)

      Stack({ alignContent: Alignment.Start }) {
        Row() {
          if (this.isSessionPinned(row.sessionId)) {
            Stack({ alignContent: Alignment.Center }) {
              this.AppIcon('pin_fill', 13, 'secondary')
            }
            .width(19)
            .height(28)
            .visibility(this.editVisual ? Visibility.Hidden : Visibility.Visible)
          }

          Text(this.sessionTitleForRow(row.sessionId, row.title))
        .fontSize(this.fs(15))
        .fontWeight(((this.editMode && this.sessionSelected(row.sessionId)) ||
          (!this.editMode && this.currentPage === 'chat' &&
          this.activeSessionId === row.sessionId)) ?
        FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.isSessionArchived(row.sessionId) ? this.pal().textMuted :
          (this.editMode ? this.pal().text :
            (this.currentPage === 'chat' && this.activeSessionId === row.sessionId ?
              this.pal().selectedRowText : this.pal().text)))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .animation({ duration: 240, curve: Curve.EaseOut })

      if (this.isSessionArchived(row.sessionId)) {
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('archive', 13, 'muted')
        }
        .width(16)
        .height(20)
        .margin({ left: 4 })
      }

      Row() {
        if (!this.editMode && this.currentPage === 'chat' && this.activeSessionId === row.sessionId) {
          Stack({ alignContent: Alignment.Center }) {
            this.ThreeDots()
          }
          .width(28)
          .height(32)
          .accessibilityText(this.t('对话操作', 'Conversation actions'))
          .onClick(() => {
            this.clearRowLongPress()
            this.dotClickKey = row.key
            setTimeout(() => {
              if (this.dotClickKey === row.key) {
                this.dotClickKey = ''
              }
            }, 320)
            this.openRowMenu(row)
          })
        }
      }
      .width(28)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .bindPopup(this.rowMenuKey === row.key, {
        builder: this.RowActionMenu,
        placement: this.rowMenuAbove ? Placement.TopRight : Placement.BottomRight,
        enableArrow: false,
        autoCancel: true,
        mask: false,
        popupColor: this.pal().card,
        radius: 18,
        width: 224,
        backgroundBlurStyle: BlurStyle.NONE,
        transition: this.rowMenuTransition(),
        onStateChange: (event: PopupStateChangeParam) => {
          if (this.rowMenuKey === row.key && !event.isVisible) {
            this.rowMenuKey = ''
            this.rowActionBusy = false
          }
        }
      })
      .onAreaChange((oldValue: Area, newValue: Area) => {
        this.rowMenuTops.set(row.key, this.areaGlobalTop(newValue))
      })
        }
        .width('100%')
        .height(32)
        .alignItems(VerticalAlign.Center)
        .translate({
          x: this.editVisual ? (this.isSessionPinned(row.sessionId) ? 9 : 28) : 0
        })
        .animation({ duration: 280, curve: Curve.EaseInOut })

        Stack({ alignContent: Alignment.Center }) {
          if (this.sessionSelected(row.sessionId)) {
            this.AppIcon('check_circle', 20, 'accent')
          } else {
            this.AppIcon('circle', 20, 'muted')
          }
        }
        .width(24)
        .height(28)
        .opacity(this.editVisual ? 1 : 0)
        .scale({ x: this.editVisual ? 1 : 0.8, y: this.editVisual ? 1 : 0.8 })
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
        .animation({
          duration: this.editVisual ? 160 : 140,
          curve: Curve.EaseOut,
          delay: this.editVisual ? 260 : 0
        })
      }
      .layoutWeight(1)
      .height(32)
    }
    .width('100%')
    .padding({ left: 10 + Math.max(0, row.depth - 1) * 18, right: 6, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .borderRadius(14)
    .backgroundColor(this.isRowMenuTarget(row.key) ? this.pal().rowMenuTargetBg :
      (this.editMode ? (this.sessionSelected(row.sessionId) ?
        this.pal().selectedRowBg : '#00000000') :
        (this.currentPage === 'chat' && this.activeSessionId === row.sessionId ?
          this.pal().selectedRowBg : '#00000000')))
    .accessibilityDescription(this.sessionRowAccessibilityDescription(row.sessionId))
    .scale({
      x: this.draggingRowKey === row.key ? 1.025 : 1,
      y: this.draggingRowKey === row.key ? 1.025 : 1
    })
    .shadow(this.draggingRowKey === row.key
      ? { radius: 18, color: this.pal().shadow, offsetX: 0, offsetY: 8 }
      : { radius: 0, color: '#00000000', offsetX: 0, offsetY: 0 })
    .zIndex(this.draggingRowKey === row.key ? 3 : 0)
    .animation({ duration: 160, curve: Curve.EaseOut })
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const height: number = parseFloat(newValue.height.toString())
      if (height > 0 && Math.abs(height - this.sessionRowHeight) > 0.2) {
        this.sessionRowHeight = height
      }
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        if (event.touches.length > 0) {
          this.beginRowLongPress(row, event.touches[0].windowX, event.touches[0].windowY)
        }
      } else if (event.type === TouchType.Move) {
        if (event.touches.length > 0) {
          this.moveRowLongPress(row, event.touches[0].windowX, event.touches[0].windowY)
        }
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.clearRowLongPress()
        if (this.editMode) {
          this.draggingRowKey = ''
        }
      }
    })
    .onClick(() => {
      if (this.dotClickKey === row.key) {
        this.dotClickKey = ''
        return
      }
      if (this.editMode) {
        this.toggleSessionSelected(row.sessionId)
        return
      }
      if (this.consumeLongPressClick(row)) {
        return
      }
      if (this.isSessionArchived(row.sessionId)) {
        promptAction.showToast({
          message: this.t('已归档的对话，取消归档后才能打开',
            'This conversation is archived. Unarchive it to open it.'),
          duration: 2000
        })
        return
      }
      const session: SessionInfo | undefined = this.sessionById(row.sessionId)
      if (session === undefined) {
        return
      }
      this.openSession(session)
      if (!this.isWide) {
        this.setSidebarVisible(false)
      }
    })
  }

  @Builder
  PaneResizer() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.resizingPane) {
        Column()
          .width(4)
          .height(48)
          .borderRadius(2)
          .backgroundColor(this.pal().accent)
      }
    }
    .id('pane-resizer')
    .width(PANE_RESIZER_WIDTH)
    .height('100%')
    .position({ x: this.currentSidebarWidth() - PANE_RESIZER_WIDTH / 2, y: 0 })
    .accessibilityText(this.t('调整对话列表宽度', 'Resize conversation list'))
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 1 })
        .onActionStart(() => {
          this.beginPaneResize()
        })
        .onActionUpdate((event: GestureEvent) => {
          this.updatePaneResize(event.offsetX)
        })
        .onActionEnd(() => {
          this.finishPaneResize()
        })
        .onActionCancel(() => {
          this.cancelPaneResize()
        })
    )
  }

  @Builder
  Sidebar() {
    Column() {
      this.SidebarHeader()

      if (this.errorBanner.length > 0) {
        Text(this.errorBanner)
          .fontSize(this.fs(11))
          .fontColor(this.pal().danger)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 4 })
      }

      if (!this.archiveStateAvailable && this.online) {
        Text(this.t('无法确认已归档工作区，列表可能包含已归档项。',
          'Archived workspaces could not be confirmed; the list may include them.'))
          .fontSize(this.fs(11))
          .fontColor(this.pal().warning)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 4 })
      }

      if (this.sessionRows(this.collapsedWorkspaceKeys).length > 0) {
        Stack({ alignContent: Alignment.TopStart }) {
          Scroll() {
            Column() {
            ForEach(this.sessionGroups(this.collapsedWorkspaceKeys), (group: SessionListGroup) => {
              Column() {
                if (group.header !== null) {
                  this.SidebarGroupRow(this.groupHeaderRow(group))
                }
                if (group.sessions.length > 0) {
                  if (this.dragReorderEnabled() && group.header !== null) {
                    List() {
                      ForEach(group.sessions, (row: SessionListRow) => {
                        ListItem() {
                          this.SidebarSessionRow(row)
                        }
                      }, (row: SessionListRow): string => this.sidebarDragNonce + ':' + group.key + ':' +
                        this.sessionListKey(row, this.collapsedWorkspaceKeys))
                        .onMove(
                          (from: number, to: number): void => {
                            this.handleGroupDrag(group.key, from, to)
                          },
                          {
                            onLongPress: (index: number): void => {
                              this.onGroupDragLongPress(group.key, index)
                            },
                            onDragStart: (index: number): void => {
                              this.onGroupDragStart(group.key, index)
                            },
                            onDrop: (index: number): void => {
                              this.onGroupDragDrop(group.key, index)
                            }
                          }
                        )
                    }
                    .width('100%')
                    .height(group.sessions.length * this.sessionRowHeight)
                    .enableScrollInteraction(false)
                    .scrollBar(BarState.Off)
                    .edgeEffect(EdgeEffect.None)
                  } else {
                    List() {
                      ForEach(group.sessions, (row: SessionListRow) => {
                        ListItem() {
                          this.SidebarSessionRow(row)
                        }
                      }, (row: SessionListRow): string => this.sidebarDragNonce + ':' + group.key + ':' +
                        this.sessionListKey(row, this.collapsedWorkspaceKeys))
                    }
                    .width('100%')
                    .height(group.sessions.length * this.sessionRowHeight)
                    .enableScrollInteraction(false)
                    .scrollBar(BarState.Off)
                    .edgeEffect(EdgeEffect.None)
                  }
                }
              }
              .width('100%')
            }, (group: SessionListGroup): string => this.sessionGroupRenderKey(group))
            }
            .width('100%')
            .padding({
              left: 8,
              right: 8,
              top: SIDEBAR_FADE_HEIGHT,
              bottom: SIDEBAR_FADE_HEIGHT
            })
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .onAreaChange((oldValue: Area, newValue: Area) => {
            const top: number = this.areaGlobalTop(newValue)
            this.sidebarListTop = top
            this.sidebarListBottom = top + parseFloat(newValue.height.toString())
          })

          Column() {
            Column()
              .width('100%')
              .height(SIDEBAR_FADE_HEIGHT)
              .linearGradient({
                angle: 180,
                colors: [[this.pal().sidebarBg, 0.0], [this.sidebarFadeEdge(), 1.0]]
              })
            Column()
              .width('100%')
              .height(SIDEBAR_FADE_HEIGHT)
              .linearGradient({
                angle: 180,
                colors: [[this.sidebarFadeEdge(), 0.0], [this.pal().sidebarBg, 1.0]]
              })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Column() {
          Text(this.emptySessionListLabel())
            .fontSize(this.fs(14))
            .fontColor(this.pal().textSecondary)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      Stack({ alignContent: Alignment.Center }) {
        Row() {
          this.EditFooterOption('pin')
          Divider()
            .vertical(true)
            .height(18)
            .color(this.pal().borderSoft)
          this.EditFooterOption('archive')
        }
        .width('100%')
        .height(54)
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
        .alignItems(VerticalAlign.Center)
        .opacity(this.editMode ? 1 : 0)
        .animation({
          duration: this.editMode ? 180 : 140,
          curve: Curve.EaseOut,
          delay: this.editMode ? 140 : 0
        })
        .hitTestBehavior(this.editMode ? HitTestMode.Default : HitTestMode.None)
        .enabled(this.editMode)
        Row() {
          Stack({ alignContent: Alignment.Center }) {
        this.AppIcon('user', 17, 'accent')
          }
          .width(32)
          .height(32)
          .backgroundColor(this.pal().accentSoft)
          .borderRadius(16)
          .margin({ right: 10 })
          Column() {
            Text(this.deviceDisplayName(this.deviceName.length > 0 ? this.deviceName : 'DSH'))
              .fontSize(this.fs(14))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().text)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.online ? this.t('电脑在线', 'Computer online') : this.t('电脑离线', 'Computer offline'))
              .fontSize(this.fs(11))
              .fontColor(this.online ? this.pal().success : this.pal().textMuted)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .height(54)
        .padding({ left: 16, right: 16, top: 10, bottom: 12 })
        .opacity(this.editMode ? 0 : 1)
        .animation({
          duration: this.editMode ? 140 : 180,
          curve: Curve.EaseOut,
          delay: this.editMode ? 0 : 140
        })
        .hitTestBehavior(this.editMode ? HitTestMode.None : HitTestMode.Default)
        .enabled(!this.editMode)
        .onClick(() => {
          this.openSettings()
        })
      }
      .width('100%')
      .height(54)
      .clip(true)
    }
    .width(this.isWide ? this.currentSidebarWidth() : SIDEBAR_DEFAULT_WIDTH)
    .height('100%')
    .backgroundColor(this.pal().sidebarBg)
    .border({ width: { right: 1 }, color: this.pal().borderSoft })
  }

  @Builder
  ConversationView() {
    Column() {
      this.TopBar()
      if (this.errorBanner.length > 0) {
        Text(this.errorBanner)
          .fontSize(this.fs(12))
          .fontColor(this.pal().danger)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ left: 18, right: 18, top: 6, bottom: 6 })
      }
      if (this.messages.length === 0 && !this.running && this.liveText.length === 0 && this.liveReasoning.length === 0) {
        Column() {
          Image(this.emptyChatArtwork())
            .id('chat-empty-art')
            .width(160)
            .height(168)
            .objectFit(ImageFit.Contain)
            .opacity(this.emptyChatArtworkOpacity())
            .accessibilityText('DSHA-Image')
          if (this.activeSessionId.length === 0) {
            this.NewChatSelectors()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Stack({ alignContent: Alignment.BottomEnd }) {
          List({ scroller: this.scroller, space: 18 }) {
            ForEach(this.conversationDisplayItems(), (item: ConversationDisplayItem) => {
              ListItem() {
                this.ConversationItem(item)
              }
            }, (item: ConversationDisplayItem) => item.renderKey)
            if (this.running || this.liveText.length > 0 || this.liveReasoning.length > 0) {
              ListItem() {
                this.LiveBubble()
              }
            }
            ForEach(this.activeApprovals(), (approval: ApprovalRequestInfo) => {
              ListItem() {
                this.ApprovalCard(approval)
              }
            }, (approval: ApprovalRequestInfo) => 'approval-' + this.approvalId(approval))
          }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 8 })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .onScrollIndex((start: number, end: number) => {
            const count: number = this.conversationListCount()
            this.showScrollToBottom = count > 0 && end >= 0 && end < count - 1
          })
          if (this.showScrollToBottom) {
            Stack({ alignContent: Alignment.Center }) {
              this.AppIcon('chevron_down', 18, 'secondary')
            }
            .width(36)
            .height(36)
            .backgroundColor(this.pal().card)
            .borderRadius(18)
            .border({ width: 1, color: this.pal().borderSoft })
            .shadow({ radius: 12, color: this.pal().shadow, offsetY: 2 })
            .margin({ right: 16, bottom: 14 })
            .accessibilityText(this.t('滚动到底部', 'Scroll to bottom'))
            .onClick(() => {
              this.scrollConversationToBottom()
            })
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      this.Composer()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().chatBg)
  }

  @Builder
  ToolTraceRow(message: ChatViewItem) {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('tool', 15, 'secondary')
        }
        .width(22)
        .height(26)
        Text(message.toolName.length > 0 ? message.toolName : this.t('工具', 'Tool'))
          .fontSize(this.fs(14))
          .fontWeight(FontWeight.Medium)
          .fontColor(message.toolStatus === 'error' ? this.pal().danger : this.pal().textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '55%' })
        if (this.toolSummary(message).length > 0) {
          Text(this.toolSummary(message))
            .fontSize(this.fs(12))
            .fontColor(this.pal().textMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .margin({ left: 8 })
        } else {
          Blank()
        }
        if (message.toolStatus === 'running') {
          LoadingProgress()
            .width(12)
            .height(12)
            .color(this.pal().accent)
            .margin({ left: 6 })
        }
        if (this.toolStatusLabel(message.toolStatus).length > 0) {
          Text(this.toolStatusLabel(message.toolStatus))
            .fontSize(this.fs(11))
            .fontColor(message.toolStatus === 'error' ? this.pal().danger :
              (message.toolStatus === 'running' ? this.pal().accent : this.pal().textMuted))
            .margin({ left: 6 })
        }
        if (this.toolHasDetails(message)) {
          Stack({ alignContent: Alignment.Center }) {
            this.AppIcon('chevron_down', 15, 'secondary')
          }
            .width(18)
            .height(22)
            .margin({ left: 2 })
            .rotate({ angle: this.traceExpanded(message.id) ? 180 : 0 })
        }
      }
      .width('100%')
      .padding({ top: 6, bottom: 6 })
      .onClick(() => {
        if (this.toolHasDetails(message)) {
          this.toggleTrace(message.id)
        }
      })
      if (this.traceExpanded(message.id) && this.toolHasDetails(message)) {
        Column() {
          if (message.toolArguments.length > 0) {
            Text(this.t('参数', 'Arguments'))
              .fontSize(this.fs(11))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().textMuted)
              .width('100%')
            Text(shortText(message.toolArguments, 1600))
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().textSecondary)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
              .margin({ top: 3 })
          }
          if (message.toolOutput.length > 0) {
            Text(this.t('结果', 'Result'))
              .fontSize(this.fs(11))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().textMuted)
              .width('100%')
              .margin({ top: message.toolArguments.length > 0 ? 9 : 0 })
            Text(shortText(message.toolOutput, 1600))
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().textSecondary)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
              .margin({ top: 3 })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 22, right: 8, bottom: 8 })
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ProcessGroup(item: ConversationDisplayItem) {
    Column() {
      Row({ space: 4 }) {
        Text(this.processSummaryLabel(item.startTime, item.endTime))
          .fontSize(this.fs(13))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().textSecondary)
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('chevron_down', 14, 'secondary')
        }
        .width(18)
        .height(22)
        .rotate({ angle: this.traceExpanded(item.id) ? 180 : 0 })
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.toggleTrace(item.id)
      })
      if (this.traceExpanded(item.id)) {
        Column() {
          ForEach(item.tools, (tool: ChatViewItem) => {
            this.ToolTraceRow(tool)
          }, (tool: ChatViewItem) => this.messageRenderKey(tool))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ top: 2 })
      }
      Divider()
        .strokeWidth(1)
        .color(this.pal().borderSoft)
        .margin({ top: 4 })
    }
    .width('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ConversationItem(item: ConversationDisplayItem) {
    if (item.kind === 'process') {
      Row() {
        this.ProcessGroup(item)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      this.MessageBubble(item.message)
    }
  }

  @Builder
  MarkdownInline(source: string, size: number, lineHeight: number, color: string,
    weight: FontWeight, align: TextAlign) {
    Text() {
      ForEach(parseMarkdownInline(source), (segment: MdSegment) => {
        Span(segment.text)
          .fontSize(this.fs(segment.code ? size * 0.875 : size))
          .fontColor(segment.link.length > 0 ? this.pal().accent : color)
          .fontWeight(segment.bold ? FontWeight.Bold :
            (segment.link.length > 0 && weight === FontWeight.Normal ? FontWeight.Medium : weight))
          .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontFamily(segment.code ? 'monospace' : 'HarmonyOS Sans')
          .textBackgroundStyle({
            color: segment.code ? this.markdownInlineBg() : '#00000000',
            radius: 4
          })
          .decoration({
            type: segment.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
            color: segment.link.length > 0 ? this.pal().accent : color
          })
          .onClick(() => {
            if (segment.link.length > 0) {
              this.openMarkdownLink(segment.link)
            }
          })
      }, (segment: MdSegment) => segment.id + ':' + segment.text.length)
    }
    .width('100%')
    .fontSize(this.fs(size))
    .lineHeight(this.fs(lineHeight))
    .fontColor(color)
    .fontWeight(weight)
    .textAlign(align)
    .copyOption(CopyOptions.LocalDevice)
  }

  @Builder
  MarkdownCodeBlock(block: MdBlock, scope: string) {
    Column() {
      Row() {
        Text(block.lang.length > 0 ? block.lang : 'text')
          .fontSize(this.fs(11))
          .lineHeight(this.fs(18))
          .fontFamily('monospace')
          .fontColor(this.pal().textMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.copiedCodeId === this.markdownCopyKey(scope, block.id)
          ? this.t('已复制', 'Copied') : this.t('复制', 'Copy'))
          .fontSize(this.fs(11))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textSecondary)
          .padding({ left: 10, right: 2, top: 3, bottom: 3 })
          .onClick(() => {
            this.copyMarkdownCode(block, scope)
          })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 9, bottom: 9 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.markdownBannerBg())
      Text() {
        ForEach(highlightCode(block.raw, block.lang), (token: MdCodeToken) => {
          Span(token.text)
            .fontColor(this.markdownCodeColor(token.kind))
        }, (token: MdCodeToken) => token.id + ':' + token.kind + ':' + token.text.length)
      }
      .width('100%')
      .fontSize(this.fs(11))
      .lineHeight(this.fs(19))
      .fontFamily('monospace')
      .fontColor(this.pal().text)
      .padding(16)
      .copyOption(CopyOptions.LocalDevice)
    }
    .width('100%')
    .backgroundColor(this.markdownCodeBg())
    .borderRadius(10)
    .clip(true)
    .margin({ top: block.gapTop })
  }

  @Builder
  MarkdownTable(block: MdBlock) {
    Scroll() {
      Column() {
        ForEach(block.rows, (row: MdRow) => {
          Row() {
            ForEach(row.cells, (cell: string, column: number) => {
              Column() {
                this.MarkdownInline(cell, 13, 22, this.pal().text,
                  row.header ? FontWeight.Medium : FontWeight.Normal,
                  this.markdownCellAlign(block, column))
              }
              .width(this.markdownColumnWidth(block, column))
              .padding({
                left: column === 0 ? 0 : 12,
                right: column === row.cells.length - 1 ? 0 : 12,
                top: 10,
                bottom: 10
              })
              .alignItems(this.markdownCellHorizontal(block, column))
            }, (cell: string, column: number) => row.id + ':' + column + ':' + cell.length)
          }
          .width(this.markdownTableWidth(block))
          .alignItems(VerticalAlign.Top)
          .border({ width: { bottom: 1 }, color: this.markdownBorder() })
        }, (row: MdRow) => row.id + ':' + row.cells.join('|').length)
      }
      .width(this.markdownTableWidth(block))
      .alignItems(HorizontalAlign.Start)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
    .align(Alignment.Start)
    .width('100%')
    .margin({ top: block.gapTop })
  }

  @Builder
  MarkdownList(block: MdBlock) {
    Column({ space: 6 }) {
      ForEach(block.items, (item: MdListItem) => {
        Row() {
          if (item.task) {
            if (item.ordered) {
              Text(item.marker)
                .fontSize(this.fs(14))
                .lineHeight(this.fs(24))
                .fontColor(this.pal().textSecondary)
                .width(28)
                .textAlign(TextAlign.End)
            }
            Stack({ alignContent: Alignment.Center }) {
              if (item.checked) {
                this.AppIcon('check', 11, 'onAccent')
              }
            }
            .width(16)
            .height(16)
            .borderRadius(4)
            .backgroundColor(item.checked ? this.pal().accent : '#00000000')
            .border({
              width: item.checked ? 0 : 1.5,
              color: item.checked ? this.pal().accent : this.pal().textMuted
            })
            .margin({ top: 4, right: 8 })
          } else {
            Text(item.marker)
              .fontSize(this.fs(14))
              .lineHeight(this.fs(24))
              .fontColor(this.pal().textSecondary)
              .width(item.ordered ? 28 : 18)
              .textAlign(item.ordered ? TextAlign.End : TextAlign.Center)
          }
          Column() {
            this.MarkdownInline(item.raw, 14, 24, this.pal().text, FontWeight.Normal, TextAlign.Start)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: item.indent * 18 + 2, right: 2 })
      }, (item: MdListItem) => item.id + ':' + item.raw.length + ':' + item.checked)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: block.gapTop })
  }

  @Builder
  MarkdownBlockView(block: MdBlock, scope: string) {
    if (block.kind === 'heading') {
      Column() {
        this.MarkdownInline(block.raw, this.markdownHeadingSize(block.level),
          this.markdownHeadingLine(block.level), this.pal().text,
          this.markdownHeadingWeight(block.level), TextAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ top: block.gapTop })
    } else if (block.kind === 'code') {
      this.MarkdownCodeBlock(block, scope)
    } else if (block.kind === 'rule') {
      Divider()
        .strokeWidth(1)
        .color(this.markdownRuleColor())
        .margin({ top: block.gapTop })
    } else if (block.kind === 'table') {
      this.MarkdownTable(block)
    } else if (block.kind === 'list') {
      this.MarkdownList(block)
    } else if (block.kind === 'quote') {
      Column() {
        this.MarkdownInline(block.raw, 14, 24, this.pal().text, FontWeight.Normal, TextAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 14 })
      .border({ width: { left: 2 }, color: this.pal().textMuted })
      .margin({ top: block.gapTop })
    } else {
      Column() {
        this.MarkdownInline(block.raw, 14, 24, this.pal().text, FontWeight.Normal, TextAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ top: block.gapTop })
    }
  }

  @Builder
  MarkdownView(source: string, scope: string) {
    Column() {
      ForEach(parseMarkdown(source), (block: MdBlock) => {
        this.MarkdownBlockView(block, scope)
      }, (block: MdBlock) => this.markdownBlockKey(block))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  MessageBubble(message: ChatViewItem) {
    if (message.kind === 'user') {
      Row() {
        Row() {
          Column() {
            if (message.imageUris.length > 0) {
              ForEach(message.imageUris, (uri: string) => {
                Image(uri)
                  .width(96)
                  .height(96)
                  .objectFit(ImageFit.Cover)
                  .borderRadius(12)
                  .margin({ bottom: 6 })
              }, (uri: string) => uri)
            } else if (message.imageCount > 0) {
              Text(this.t('图片 × ', 'Images × ') + message.imageCount)
                .fontSize(this.fs(12))
                .fontColor(this.pal().imagePlaceholderText)
                .backgroundColor(this.pal().imagePlaceholder)
                .borderRadius(10)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .margin({ bottom: 6 })
            }
            if (message.text.length > 0) {
              Text(message.text)
                .fontSize(this.fs(16))
                .lineHeight(this.fs(24))
                .fontColor(this.pal().bubbleUserText)
                .copyOption(CopyOptions.LocalDevice)
            }
            if (message.local && message.localDelivery.length > 0) {
              Text(message.localDelivery === 'steer' ?
                this.t('插话请求已发送', 'Steer sent') :
                this.t('排队中，等待当前回答结束', 'Queued until the current answer finishes'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().bubbleUserText)
                .opacity(0.7)
                .margin({ top: 4 })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.pal().bubbleUser)
          .borderRadius(18)
          .constraintSize({ maxWidth: '86%' })
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else if (message.kind === 'assistant') {
      Row() {
        Column() {
          this.MarkdownView(message.text, message.id)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else if (message.kind === 'tool') {
      Row() {
        this.ToolTraceRow(message)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else if (message.kind === 'notice') {
      Row() {
        Text(this.localizedNotice(message.text))
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(message.noticeLevel === 'error' ? this.pal().danger :
            (message.noticeLevel === 'warning' ? this.pal().warning : this.pal().textSecondary))
      }
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .backgroundColor(message.noticeLevel === 'error' ? this.pal().dangerSoft :
        (message.noticeLevel === 'warning' ? this.pal().warningSoft : this.pal().surfaceSoft))
      .borderRadius(12)
    }
  }

  @Builder
  LiveBubble() {
    Row() {
      Column() {
        if (this.liveReasoning.length > 0) {
          Column() {
            Row() {
              Stack({ alignContent: Alignment.Center }) {
                this.AppIcon('think', 15, 'secondary')
              }
              .width(22)
              .height(26)
              Text(this.t('思考过程', 'Thought process'))
                .fontSize(this.fs(14))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pal().textSecondary)
              if (this.reasoningSummary().length > 0) {
                Text(this.reasoningSummary())
                  .fontSize(this.fs(12))
                  .fontColor(this.pal().textMuted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                  .margin({ left: 8 })
              } else {
                Blank()
              }
              Stack({ alignContent: Alignment.Center }) {
                this.AppIcon('chevron_down', 15, 'secondary')
              }
                .width(18)
                .height(22)
                .margin({ left: 2 })
                .rotate({ angle: this.showReasoning ? 180 : 0 })
            }
            .width('100%')
            .padding({ top: 4, bottom: 6 })
            .onClick(() => {
              this.showReasoning = !this.showReasoning
            })
            if (this.showReasoning) {
              Text(this.liveReasoning)
                .fontSize(this.fs(13))
                .lineHeight(this.fs(20))
                .fontColor(this.pal().textSecondary)
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
                .padding({ left: 22, right: 8, bottom: 8 })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        if (this.liveText.length > 0) {
          this.MarkdownView(this.liveText + '▍', 'live')
        }
        if (this.running && this.liveText.length === 0 && this.liveReasoning.length === 0) {
          Row() {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(this.pal().accent)
              .margin({ right: 8 })
            Text(this.t('正在思考…', 'Thinking…'))
              .fontSize(this.fs(14))
              .fontColor(this.pal().textSecondary)
          }
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  PermissionGlyph(value: string, size: number, role: string) {
    Shape() {
      Path()
        .commands(this.scaledGlyph('permission_' + value, this.permissionGlyph(value), size))
        .width(size)
        .height(size)
        .fillOpacity(0)
        .stroke(this.iconColor(role))
        .strokeWidth(size * 1.3 / 16)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
    }
    .width(size)
    .height(size)
  }

  @Builder
  FolderGlyph(size: number, role: string) {
    Shape() {
      Path()
        .commands(this.scaledGlyph('folder_open', FOLDER_OPEN, size))
        .width(size)
        .height(size)
        .fillOpacity(0)
        .stroke(this.iconColor(role))
        .strokeWidth(size * 1.3 / 16)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
    }
    .width(size)
    .height(size)
  }

  @Builder
  PresetGlyph(size: number, role: string) {
    Shape() {
      Path()
        .commands(this.scaledGlyph('preset_swirl', PRESET_SWIRL, size))
        .width(size)
        .height(size)
        .fill(this.iconColor(role))
        .strokeOpacity(0)
      Path()
        .commands(this.scaledGlyph('preset_nodes', PRESET_NODES, size))
        .width(size)
        .height(size)
        .fillOpacity(0)
        .stroke(this.iconColor(role))
        .strokeWidth(size * 1.3 / 16)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
    }
    .width(size)
    .height(size)
  }

  @Builder
  OptionIcon(kind: string, size: number) {
    if (kind === 'permission') {
      this.PermissionGlyph(this.currentPermissionValue(), size, 'secondary')
    } else if (kind === 'workspace') {
      this.FolderGlyph(size, 'secondary')
    } else if (kind === 'preset') {
      this.PresetGlyph(size, 'secondary')
    }
  }

  @Builder
  OptionEntry(kind: string, iconSize: number) {
    Row() {
      if (this.optionEntryHasIcon(kind)) {
        this.OptionIcon(kind, iconSize)
      }
      Text(this.optionEntryLabel(kind))
        .fontSize(this.fs(13))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.pal().textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: this.optionEntryHasIcon(kind) ? 5 : 0 })
    }
    .id('composer-option-' + kind)
    .constraintSize({ maxWidth: this.optionEntryMaxWidth(kind) })
    .padding({ left: 4, right: 4, top: 6, bottom: 6 })
    .alignItems(VerticalAlign.Center)
    .enabled(!this.chatOptionBusy)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.chatOptionAnchorTapKind = this.chatOptionPopupVisible && this.chatOptionPopupKind === kind
          ? kind : ''
      }
    })
    .onClick(() => {
      this.onOptionEntryTap(kind)
    })
    .bindPopup(this.chatOptionPopupVisible && this.chatOptionPopupKind === kind, {
      builder: this.ChatOptionPopup,
      placement: kind === 'workspace' || kind === 'preset' ? Placement.Bottom : Placement.Top,
      enableArrow: false,
      autoCancel: true,
      mask: false,
      popupColor: this.pal().card,
      radius: 16,
      width: 300,
      backgroundBlurStyle: BlurStyle.NONE,
      transition: this.rowMenuTransition(),
      onStateChange: (event: PopupStateChangeParam) => {
        this.onChatOptionPopupStateChange(event, kind)
      }
    })
  }

  @Builder
  NewChatSelectors() {
    Scroll() {
      Row({ space: 12 }) {
        this.OptionEntry('workspace', 17)
        this.OptionEntry('preset', 17)
      }
      .padding({ left: 6, right: 6 })
    }
    .width('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .margin({ top: 8 })
  }

  @Builder
  QueueTray() {
    if (this.queuedSends.length > 0) {
      Scroll() {
        Column({ space: 6 }) {
          ForEach(this.queuedSends, (item: QueuedSend) => {
            Column() {
              if (this.editingQueueId === item.id) {
                Row({ space: 4 }) {
                  Column() {
                    TextInput({ text: this.queueEditText, placeholder: this.t('编辑排队消息…', 'Edit queued message…') })
                      .width('100%')
                      .height(36)
                      .fontSize(this.fs(14))
                      .fontColor(this.pal().text)
                      .placeholderColor(this.pal().textMuted)
                      .backgroundColor('#00000000')
                      .padding({ left: 0, right: 0, top: 0, bottom: 0 })
                      .onChange((value: string) => {
                        this.queueEditText = value
                      })
                    if (item.images.length > 0) {
                      Text(this.t('图片 × ', 'Images × ') + item.images.length)
                        .fontSize(this.fs(11))
                        .fontColor(this.pal().textMuted)
                        .margin({ top: 2 })
                    }
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  Stack({ alignContent: Alignment.Center }) {
                    this.AppIcon('check', 16, 'accent')
                  }
                  .width(32)
                  .height(32)
                  .accessibilityText(this.t('保存排队消息', 'Save queued message'))
                  .enabled(this.queueBusyId.length === 0)
                  .onClick(() => {
                    this.saveQueueEdit()
                  })
                  Stack({ alignContent: Alignment.Center }) {
                    this.AppIcon('close', 16, 'secondary')
                  }
                  .width(32)
                  .height(32)
                  .accessibilityText(this.t('取消编辑', 'Cancel editing'))
                  .enabled(this.queueBusyId.length === 0)
                  .onClick(() => {
                    this.cancelQueueEdit()
                  })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              } else {
                Row({ space: 2 }) {
                  Column() {
                    Text(item.text.length > 0 ? item.text : this.t('图片消息', 'Image message'))
                      .fontSize(this.fs(14))
                      .fontColor(this.pal().text)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                    if (item.images.length > 0) {
                      Text(this.t('图片 × ', 'Images × ') + item.images.length)
                        .fontSize(this.fs(11))
                        .fontColor(this.pal().textMuted)
                        .margin({ top: 2 })
                    }
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .padding({ left: 4, right: 4 })
                  if (this.queueBusyId === item.id) {
                    LoadingProgress()
                      .width(18)
                      .height(18)
                      .color(this.pal().accent)
                      .margin({ left: 8, right: 8 })
                  } else {
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('edit', 16, 'secondary')
                    }
                    .width(32)
                    .height(32)
                    .accessibilityText(this.t('编辑排队消息', 'Edit queued message'))
                    .enabled(this.editingQueueId.length === 0 && this.queueBusyId.length === 0)
                    .onClick(() => {
                      this.beginQueueEdit(item)
                    })
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('trash', 16, 'secondary')
                    }
                    .width(32)
                    .height(32)
                    .accessibilityText(this.t('删除排队消息', 'Delete queued message'))
                    .enabled(this.editingQueueId.length === 0 && this.queueBusyId.length === 0)
                    .onClick(() => {
                      this.removeQueuedSend(item.id)
                    })
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('send', 16, 'accent')
                    }
                    .width(32)
                    .height(32)
                    .accessibilityText(this.t('插话发送', 'Send now'))
                    .enabled(this.editingQueueId.length === 0 && this.queueBusyId.length === 0)
                    .onClick(() => {
                      this.steerQueuedSend(item.id)
                    })
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              }
            }
            .width('100%')
            .padding({ left: 12, right: 4, top: 6, bottom: 6 })
            .backgroundColor(this.pal().card)
            .borderRadius(16)
            .border({ width: 1, color: this.pal().borderSoft })
          }, (item: QueuedSend) => item.id + ':' + item.text + ':' + item.images.length)
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH, maxHeight: 168 })
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Off)
      .margin({ bottom: 6 })
    }
  }

  @Builder
  Composer() {
    Column() {
      this.QueueTray()
      Column() {
        if (this.pendingImages.length > 0) {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.pendingImages, (image: PendingImage, index: number) => {
                Stack({ alignContent: Alignment.TopEnd }) {
                  Image(image.uri)
                    .width(56)
                    .height(56)
                    .objectFit(ImageFit.Cover)
                    .borderRadius(10)
                  Stack({ alignContent: Alignment.Center }) {
                    this.AppIcon('close', 11, 'white')
                  }
                    .width(20)
                    .height(20)
                    .backgroundColor('#99000000')
                    .borderRadius(10)
                    .onClick(() => {
                      this.removePendingImage(index)
                    })
                }
                .margin({ right: 2 })
              }, (image: PendingImage, index: number) => image.uri + index)
            }
            .padding({ left: 2, right: 2 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .margin({ bottom: 6 })
        }

        TextInput({ text: this.inputText, placeholder: this.t('给 DSH 发消息…', 'Message DSH…') })
          .width('100%')
          .height(39)
          .fontSize(this.fs(16))
          .fontColor(this.pal().text)
          .placeholderColor(this.pal().textMuted)
          .backgroundColor('#00000000')
          .padding({ left: 2, right: 2, top: 0, bottom: 0 })
          .onChange((value: string) => {
            this.inputText = value
          })

        Row() {
          Stack({ alignContent: Alignment.Center }) {
            this.AppIcon('plus', 18, 'primary')
          }
            .width(36)
            .height(36)
            .borderRadius(18)
            .border({ width: 1, color: this.pal().border })
            .onClick(() => {
              this.pickImages()
            })
          this.OptionEntry('permission', 16)
          Blank()
          this.OptionEntry('model', 16)
          if (this.running) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.hasDraft()) {
                this.AppIcon('send', 20, 'onAccent')
              } else {
                this.AppIcon('stop', 14, 'onAccent')
              }
            }
            .width(38)
            .height(38)
            .backgroundColor(this.pal().accent)
            .borderRadius(19)
            .accessibilityText(this.hasDraft() ? this.t('加入排队', 'Add to queue') :
              this.t('停止生成', 'Stop generating'))
            .margin({ left: 2 })
            .onClick(() => {
              if (this.hasDraft()) {
                this.enqueueDraft()
              } else {
                this.stopGeneration()
              }
            })
          } else {
            Stack({ alignContent: Alignment.Center }) {
              if (this.canSend()) {
                this.AppIcon('send', 20, 'onAccent')
              } else {
                this.AppIcon('send', 20, 'secondary')
              }
            }
            .width(38)
            .height(38)
            .backgroundColor(this.canSend() ? this.pal().accent : this.pal().switchOff)
            .borderRadius(19)
            .margin({ left: 2 })
            .onClick(() => {
              if (this.canSend()) {
                this.sendMessage()
              }
            })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 4 })
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .padding({ left: 14, right: 12, top: 10, bottom: 10 })
      .backgroundColor(this.pal().composer)
      .borderRadius(24)
      .border({ width: 1, color: this.pal().composerBorder })
      .shadow({ radius: 24, color: this.pal().shadow, offsetY: 6 })

    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 16, right: 16, top: 4, bottom: 10 })
  }

  @Builder
  ViewOptionRow(kind: string, value: string, labelZh: string, labelEn: string) {
    Row() {
      Text(this.t(labelZh, labelEn))
        .fontSize(this.fs(15))
        .fontWeight(this.viewOptionSelected(kind, value) ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.pal().text)
        .layoutWeight(1)
      if (this.viewOptionSelected(kind, value)) {
        this.AppIcon('check', 18, 'accent')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor(this.viewOptionSelected(kind, value) ? this.pal().accentSoft : '#00000000')
    .borderRadius(12)
    .onClick(() => {
      this.selectSessionViewOption(kind, value)
    })
  }

  @Builder
  ChatOptionSummaryRow(page: string, label: string, value: string) {
    Row() {
      Column() {
        Text(label)
          .fontSize(this.fs(12))
          .fontColor(this.pal().textMuted)
          .width('100%')
        Text(value)
          .fontSize(this.fs(15))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      this.AppIcon('chevron_right', 16, 'muted')
    }
    .width('100%')
    .padding({ left: 10, right: 8, top: 9, bottom: 9 })
    .enabled(!this.chatOptionBusy)
    .onClick(() => {
      if (!this.chatOptionBusy) {
        this.switchChatOptionPage(page)
      }
    })
  }

  @Builder
  ChatOptionPopup() {
    Column() {
      if (this.conversationOptionsLoading && !this.conversationOptionsLoaded) {
        Row() {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(this.pal().accent)
          Text(this.t('读取对话选项…', 'Loading conversation options…'))
            .fontSize(this.fs(12))
            .fontColor(this.pal().textSecondary)
            .margin({ left: 8 })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      }
      if (this.chatOptionError.length > 0 ||
        (!this.conversationOptionsLoaded && this.conversationOptionsError.length > 0)) {
        Text(this.chatOptionError.length > 0 ? this.chatOptionError : this.conversationOptionsError)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().danger)
          .width('100%')
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      }
      if (this.chatOptionPopupKind === 'workspace') {
        this.ChatOptionWorkspaceList()
      } else if (this.chatOptionPopupKind === 'preset') {
        this.ChatOptionPresetList()
      } else if (this.chatOptionPopupKind === 'permission') {
        this.ChatOptionPermissionList()
      } else if (this.chatOptionPopupKind === 'model') {
        if (this.chatOptionPopupPage === 'models') {
          this.ChatOptionModelList()
        } else if (this.chatOptionPopupPage === 'effort') {
          this.ChatOptionEffortList()
        } else {
          this.ChatOptionModelMain()
        }
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(this.pal().card)
    .borderRadius(16)
    .shadow({ radius: 28, color: this.pal().floatingShadow, offsetY: 10 })
  }

  @Builder
  ChatOptionModelMain() {
    Column() {
      this.ChatOptionSummaryRow('models', this.t('模型', 'Model'), this.currentModelNameLabel())
      this.ChatOptionSummaryRow('effort', this.t('推理等级', 'Reasoning effort'), this.currentReasoningEffortLabel())
    }
    .width('100%')
    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
  }

  @Builder
  SettingsModelSummaryRow(page: string, label: string, value: string) {
    Row() {
      Column() {
        Text(label)
          .fontSize(this.fs(12))
          .fontColor(this.pal().textMuted)
          .width('100%')
        Text(value)
          .fontSize(this.fs(15))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      this.AppIcon('chevron_right', 16, 'muted')
    }
    .width('100%')
    .padding({ left: 10, right: 8, top: 9, bottom: 9 })
    .enabled(!this.settingsDefaultsBusy)
    .onClick(() => {
      if (!this.settingsDefaultsBusy) {
        this.settingsModelPopupPage = page
      }
    })
  }

  @Builder
  SettingsModelPopup() {
    Column() {
      if (this.settingsDefaultsError.length > 0) {
        Text(this.settingsDefaultsError)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().danger)
          .width('100%')
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      }
      if (this.settingsModelPopupPage === 'models') {
        Scroll() {
          Column() {
            ForEach(this.modelGroups(), (group: ModelProviderGroup) => {
              Text(group.name)
                .fontSize(this.fs(12))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pal().textMuted)
                .width('100%')
                .padding({ left: 4, top: 8, bottom: 4 })
              ForEach(this.modelModels(group), (model: ModelCatalogModel) => {
                this.ModelChoiceRow(group.id, model, 'defaults')
              }, (model: ModelCatalogModel): string => group.id + ':' + model.id)
            }, (group: ModelProviderGroup): string => group.id)
          }
          .width('100%')
          .padding({ left: 6, right: 6, top: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 380 })
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      } else if (this.settingsModelPopupPage === 'effort') {
        Scroll() {
          Column() {
            Text(this.settingsModelDraftName)
              .fontSize(this.fs(15))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().text)
              .width('100%')
              .padding({ left: 4, right: 4, top: 4 })
            Text(this.t('选择这个模型使用的思考强度。', 'Choose the reasoning effort for this model.'))
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 4, right: 4, top: 2, bottom: 6 })
            this.OptionsChoiceRow('effort', '', this.t('默认', 'Default'),
              this.t('使用模型的默认思考强度', "Use the model's default reasoning effort"),
              this.modelEffortSelected('', 'defaults'), true, 'defaults')
            ForEach(this.settingsModelDraftEfforts(), (effort: ModelReasoningEffort) => {
              this.OptionsChoiceRow('effort', effort.id, effort.name,
                effort.description !== undefined ? effort.description : '',
                this.modelEffortSelected(effort.id, 'defaults'), true, 'defaults')
            }, (effort: ModelReasoningEffort): string => effort.id)
          }
          .width('100%')
          .padding({ left: 6, right: 6, top: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 380 })
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      } else {
        Column() {
          this.SettingsModelSummaryRow('models', this.t('模型', 'Model'), this.defaultModelNameLabel())
          this.SettingsModelSummaryRow('effort', this.t('推理等级', 'Reasoning effort'),
            this.defaultReasoningEffortLabel())
        }
        .width('100%')
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(this.pal().card)
    .borderRadius(16)
    .shadow({ radius: 28, color: this.pal().floatingShadow, offsetY: 10 })
  }

  @Builder
  SettingsDefaultsChoiceRow(kind: string, iconName: string, labelZh: string, labelEn: string) {
    Row() {
      if (kind === 'defaultWorkspace') {
        this.FolderGlyph(20, 'primary')
      } else if (kind === 'defaultPreset') {
        this.PresetGlyph(20, 'primary')
      } else if (kind === 'defaultPermission') {
        this.PermissionGlyph(this.effectiveDefaultPermission(), 20, 'primary')
      } else {
        this.AppIcon(iconName, 20, 'primary')
      }
      Text(this.t(labelZh, labelEn))
        .fontSize(this.fs(16))
        .fontColor(this.pal().text)
        .margin({ left: 9 })
      Blank()
      Text(this.settingValue(kind))
        .fontSize(this.fs(13))
        .fontColor(this.pal().textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '55%' })
        .textAlign(TextAlign.End)
      Stack({ alignContent: Alignment.Center }) {
        this.AppIcon('chevron_right', 15, 'muted')
      }
      .margin({ left: 7 })
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 14, bottom: 14 })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.settingsChoiceAnchorTapKind = this.settingsChoicePopupVisible &&
          this.settingsChoicePopupKind === kind ? kind : ''
      }
    })
    .onClick(() => {
      const suppressReopen: boolean = this.settingsChoiceAnchorTapKind === kind
      this.settingsChoiceAnchorTapKind = ''
      this.settingsDefaultsError = ''
      this.settingsDefaultsBusy = false
      if (suppressReopen) {
        if (this.settingsChoicePopupVisible && this.settingsChoicePopupKind === kind) {
          this.settingsChoicePopupVisible = false
          this.settingsChoicePopupKind = ''
        }
        return
      }
      this.settingsChoicePopupKind = kind
      this.settingsChoicePopupVisible = true
    })
    .bindPopup(this.settingsChoicePopupVisible && this.settingsChoicePopupKind === kind, {
      builder: this.SettingsDefaultsPopup,
      placement: Placement.BottomRight,
      enableArrow: false,
      autoCancel: true,
      popupColor: this.pal().card,
      radius: 16,
      width: 300,
      backgroundBlurStyle: BlurStyle.NONE,
      transition: this.rowMenuTransition(),
      onStateChange: (event: PopupStateChangeParam) => {
        if (!event.isVisible && this.settingsChoicePopupKind === kind) {
          this.settingsChoicePopupVisible = false
          this.settingsChoicePopupKind = ''
        }
      }
    })
  }

  @Builder
  SettingsDefaultsPopup() {
    Column() {
      if (this.settingsDefaultsError.length > 0) {
        Text(this.settingsDefaultsError)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().danger)
          .width('100%')
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      }
      if (this.settingsChoicePopupKind === 'defaultWorkspace') {
        Scroll() {
          Column() {
            if (this.workspaces.length === 0) {
              Text(this.t('没有可用的工作区', 'No workspaces are available.'))
                .fontSize(this.fs(13))
                .fontColor(this.pal().textSecondary)
                .padding(16)
            }
            ForEach(this.workspaces, (workspace: WorkspaceInfo) => {
              this.OptionsChoiceRow('workspace', workspace.id, workspace.title, workspace.path,
                this.optionValueSelected('workspace', workspace.id, 'defaults'), true, 'defaults')
            }, (workspace: WorkspaceInfo): string => workspace.id)
          }
          .width('100%')
          .padding({ left: 6, right: 6, top: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 380 })
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      } else if (this.settingsChoicePopupKind === 'defaultPreset') {
        Scroll() {
          Column() {
            if (this.presetItems().length === 0) {
              Text(this.t('当前 DSH 没有可用的预设模式', 'No preset modes are available in DSH right now.'))
                .fontSize(this.fs(13))
                .fontColor(this.pal().textSecondary)
                .padding(16)
            }
            ForEach(this.presetItems(), (preset: AgentPresetOption) => {
              this.OptionsChoiceRow('preset', preset.id, preset.name, this.presetOptionDetail(preset),
                this.optionValueSelected('preset', preset.id, 'defaults'), preset.available !== false, 'defaults')
            }, (preset: AgentPresetOption): string => preset.id)
          }
          .width('100%')
          .padding({ left: 6, right: 6, top: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 380 })
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      } else if (this.settingsChoicePopupKind === 'defaultPermission') {
        Scroll() {
          Column() {
            ForEach(this.permissionOptions(), (option: PermissionOption) => {
              this.OptionsChoiceRow('permission', option.value, this.permissionDisplayName(option.value),
                option.description !== undefined ? option.description : '',
                this.optionValueSelected('permission', option.value, 'defaults'), true, 'defaults')
            }, (option: PermissionOption): string => option.value)
            Text(this.t('权限由电脑上的 DSH 执行；“完全访问”会跳过审批，请谨慎选择。',
              'Permissions are enforced by DSH on your computer. "Full access" skips approvals; choose it carefully.'))
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 6, right: 6, top: 4, bottom: 2 })
          }
          .width('100%')
          .padding({ left: 6, right: 6, top: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 380 })
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(this.pal().card)
    .borderRadius(16)
    .shadow({ radius: 28, color: this.pal().floatingShadow, offsetY: 10 })
  }

  @Builder
  DefaultModelSettingRow() {
    Row() {
      this.AppIcon('think', 20, 'primary')
      Text(this.t('默认模型', 'Default model'))
        .fontSize(this.fs(16))
        .fontColor(this.pal().text)
        .margin({ left: 9 })
      Blank()
      Text(this.defaultModelLabel())
        .fontSize(this.fs(13))
        .fontColor(this.pal().textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '55%' })
        .textAlign(TextAlign.End)
      Stack({ alignContent: Alignment.Center }) {
        this.AppIcon('chevron_right', 15, 'muted')
      }
      .margin({ left: 7 })
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 14, bottom: 14 })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.settingsChoiceAnchorTapKind = this.settingsModelPopupVisible ? 'defaultModel' : ''
      }
    })
    .onClick(() => {
      const suppressReopen: boolean = this.settingsChoiceAnchorTapKind === 'defaultModel'
      this.settingsChoiceAnchorTapKind = ''
      this.settingsDefaultsError = ''
      this.settingsModelPopupPage = 'main'
      this.settingsModelPopupVisible = suppressReopen ? false : true
    })
    .bindPopup(this.settingsModelPopupVisible, {
      builder: this.SettingsModelPopup,
      placement: Placement.BottomRight,
      enableArrow: false,
      autoCancel: true,
      popupColor: this.pal().card,
      radius: 16,
      width: 300,
      backgroundBlurStyle: BlurStyle.NONE,
      transition: this.rowMenuTransition(),
      onStateChange: (event: PopupStateChangeParam) => {
        this.settingsModelPopupVisible = event.isVisible
      }
    })
  }

  @Builder
  AuxEffortRow(effort: string, label: string) {
    Row() {
      Text(label)
        .fontSize(this.fs(14))
        .fontColor(this.pal().text)
        .layoutWeight(1)
      if (this.auxEffortIs(effort)) {
        this.AppIcon('check', 16, 'accent')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .backgroundColor(this.auxEffortIs(effort) ? this.pal().accentSoft : '#00000000')
    .enabled(!this.modelAuxSaving)
    .onClick(() => {
      this.chooseAuxiliaryEffort(effort)
    })
  }

  @Builder
  AuxModelPopup() {
    Column() {
      if (this.modelAuxPendingProvider.length > 0) {
        Scroll() {
          Column() {
            Row() {
              Row() {
                this.AppIcon('chevron_left', 16, 'secondary')
                Text(this.t('返回', 'Back'))
                  .fontSize(this.fs(13))
                  .fontColor(this.pal().textSecondary)
                  .margin({ left: 2 })
              }
              .padding({ left: 8, right: 10, top: 6, bottom: 6 })
              .onClick(() => {
                this.clearAuxPending()
              })
              Text(this.findModelName(this.modelAuxPendingProvider, this.modelAuxPendingModel))
                .fontSize(this.fs(15))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pal().text)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .padding({ left: 6, right: 10, top: 6, bottom: 4 })
            Text(this.t('选择这个辅助模型使用的思考强度。',
              'Choose the reasoning effort for this auxiliary model.'))
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, right: 14, top: 2, bottom: 6 })
            this.AuxEffortRow('', this.t('默认', 'Default'))
            ForEach(this.modelAuxPendingEfforts, (effort: ModelReasoningEffort) => {
              this.AuxEffortRow(effort.id, effort.name)
            }, (effort: ModelReasoningEffort): string => effort.id)
          }
          .width('100%')
          .padding({ top: 2, bottom: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 420 })
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      } else {
        Scroll() {
          Column() {
            Row() {
              Text(this.t('自动选择', 'Automatic'))
                .fontSize(this.fs(14))
                .fontColor(this.pal().text)
                .layoutWeight(1)
              if (typeof this.modelAuxiliary.value === 'string' || this.modelAuxiliary.value === undefined) {
                this.AppIcon('check', 16, 'accent')
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 11, bottom: 11 })
            .backgroundColor((typeof this.modelAuxiliary.value === 'string' ||
              this.modelAuxiliary.value === undefined) ? this.pal().accentSoft : '#00000000')
            .onClick(() => {
              this.saveAuxiliary('automatic')
            })
            ForEach(this.modelCatalog.groups !== undefined ? this.modelCatalog.groups as ModelProviderGroup[] : [],
              (group: ModelProviderGroup) => {
                Text(group.name)
                  .fontSize(this.fs(12))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.pal().textMuted)
                  .width('100%')
                  .padding({ left: 14, top: 8, bottom: 4 })
                ForEach(group.models !== undefined ? group.models as ModelCatalogModel[] : [],
                  (model: ModelCatalogModel) => {
                    Row() {
                      Text(model.name)
                        .fontSize(this.fs(14))
                        .fontColor(this.pal().text)
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (this.auxSelectionIs(group.id, model.id)) {
                        this.AppIcon('check', 16, 'accent')
                      }
                    }
                    .width('100%')
                    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
                    .backgroundColor(this.auxSelectionIs(group.id, model.id)
                      ? this.pal().accentSoft : '#00000000')
                    .onClick(() => {
                      this.chooseAuxiliaryModel(group.id, model.id)
                    })
                  }, (model: ModelCatalogModel): string => group.id + ':' + model.id)
              }, (group: ModelProviderGroup): string => group.id)
          }
          .width('100%')
          .padding({ top: 2, bottom: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 420 })
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(this.pal().card)
    .borderRadius(16)
    .shadow({ radius: 28, color: this.pal().floatingShadow, offsetY: 10 })
  }

  @Builder
  ChatOptionWorkspaceList() {
    Scroll() {
      Column() {
        if (this.workspaces.length === 0) {
          Text(this.t('没有可用的工作区', 'No workspaces are available.'))
            .fontSize(this.fs(13))
            .fontColor(this.pal().textSecondary)
            .padding(16)
        }
        ForEach(this.workspaces, (workspace: WorkspaceInfo) => {
          this.OptionsChoiceRow('workspace', workspace.id, workspace.title, workspace.path,
            this.optionValueSelected('workspace', workspace.id, 'chat'), true, 'chat')
        }, (workspace: WorkspaceInfo): string => workspace.id)
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 2 })
    }
    .width('100%')
    .constraintSize({ maxHeight: 380 })
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }

  @Builder
  ChatOptionPresetList() {
    Scroll() {
      Column() {
        if (this.presetItems().length === 0) {
          Text(this.t('当前 DSH 没有可用的预设模式', 'No preset modes are available in DSH right now.'))
            .fontSize(this.fs(13))
            .fontColor(this.pal().textSecondary)
            .padding(16)
        }
        ForEach(this.presetItems(), (preset: AgentPresetOption) => {
          this.OptionsChoiceRow('preset', preset.id, preset.name, this.presetOptionDetail(preset),
            this.optionValueSelected('preset', preset.id, 'chat'), preset.available !== false, 'chat')
        }, (preset: AgentPresetOption): string => preset.id)
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 2 })
    }
    .width('100%')
    .constraintSize({ maxHeight: 380 })
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }

  @Builder
  ChatOptionPermissionList() {
    Scroll() {
      Column() {
        ForEach(this.permissionOptions(), (option: PermissionOption) => {
          this.OptionsChoiceRow('permission', option.value, this.permissionDisplayName(option.value),
            option.description !== undefined ? option.description : '',
            this.optionValueSelected('permission', option.value, 'chat'), true, 'chat')
        }, (option: PermissionOption): string => option.value)
        Text(this.t('权限由电脑上的 DSH 执行；“完全访问”会跳过审批，请谨慎选择。',
          'Permissions are enforced by DSH on your computer. "Full access" skips approvals; choose it carefully.'))
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textMuted)
          .width('100%')
          .padding({ left: 6, right: 6, top: 4, bottom: 2 })
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 2 })
    }
    .width('100%')
    .constraintSize({ maxHeight: 380 })
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }

  @Builder
  ChatOptionModelList() {
    Scroll() {
      Column() {
        if (this.modelGroups().length === 0) {
          Text(this.t('当前 DSH 没有可用的模型', 'No models are available in DSH right now.'))
            .fontSize(this.fs(13))
            .fontColor(this.pal().textSecondary)
            .padding(16)
        }
        ForEach(this.modelGroups(), (group: ModelProviderGroup) => {
          Text(group.name)
            .fontSize(this.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().textMuted)
            .width('100%')
            .padding({ left: 4, top: 8, bottom: 4 })
          ForEach(this.modelModels(group), (model: ModelCatalogModel) => {
            this.ModelChoiceRow(group.id, model, 'chat')
          }, (model: ModelCatalogModel): string => group.id + ':' + model.id)
        }, (group: ModelProviderGroup): string => group.id)
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 2 })
    }
    .width('100%')
    .constraintSize({ maxHeight: 380 })
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }

  @Builder
  ChatOptionEffortList() {
    Scroll() {
      Column() {
        Text(this.currentModelNameLabel())
          .fontSize(this.fs(15))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .width('100%')
          .padding({ left: 4, right: 4, top: 4 })
        Text(this.t('选择这个模型使用的思考强度。', 'Choose the reasoning effort for this model.'))
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textMuted)
          .width('100%')
          .padding({ left: 4, right: 4, top: 2, bottom: 6 })
        this.OptionsChoiceRow('effort', '', this.t('默认', 'Default'),
          this.t('使用模型的默认思考强度', 'Use the model\'s default reasoning effort'),
          this.modelEffortSelected('', 'chat'), true, 'chat')
        ForEach(this.currentReasoningEfforts(), (effort: ModelReasoningEffort) => {
          this.OptionsChoiceRow('effort', effort.id, effort.name,
            effort.description !== undefined ? effort.description : '',
            this.modelEffortSelected(effort.id, 'chat'), true, 'chat')
        }, (effort: ModelReasoningEffort): string => effort.id)
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 2 })
    }
    .width('100%')
    .constraintSize({ maxHeight: 380 })
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }

  @Builder
  OptionsChoiceRow(kind: string, value: string, title: string, detail: string,
    selected: boolean, enabled: boolean, mode: string) {
    Column() {
      Row() {
        if (this.optionRowHasIcon(kind)) {
          Row() {
            if (kind === 'permission') {
              this.PermissionGlyph(value, 18, 'secondary')
            } else {
              this.FolderGlyph(18, 'secondary')
            }
          }
          .width(26)
          .height(24)
          .justifyContent(FlexAlign.Start)
          .alignItems(VerticalAlign.Center)
          .margin({ right: 4 })
        }
        Text(title)
          .fontSize(this.fs(15))
          .fontWeight(selected ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(enabled ? this.pal().text : this.pal().textMuted)
          .layoutWeight(1)
        if (selected) {
          this.AppIcon('check', 18, 'accent')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      if (detail.length > 0) {
        Text(detail)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textMuted)
          .width('100%')
          .padding({ left: this.optionRowHasIcon(kind) ? 30 : 0 })
          .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 11, bottom: 11 })
    .backgroundColor(selected ? this.pal().accentSoft : this.pal().card)
    .borderRadius(16)
    .margin({ bottom: 7 })
    .enabled(enabled && !this.optionPickerBusy(mode))
    .opacity(enabled ? 1 : 0.5)
    .onClick(() => {
      if (enabled && !this.optionPickerBusy(mode)) {
        if (mode === 'defaults') {
          this.onDefaultOptionsChoice(kind, value)
        } else {
          this.onOptionsChoice(kind, value)
        }
      }
    })
  }

  @Builder
  ModelChoiceRow(provider: string, model: ModelCatalogModel, mode: string) {
    Column() {
      Row() {
        Text(model.name)
          .fontSize(this.fs(15))
          .fontWeight(this.modelChoiceSelectedFor(provider, model.id, mode) ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.pal().text)
          .layoutWeight(1)
        if (model.badge !== undefined && model.badge.length > 0) {
          Text(model.badge)
            .fontSize(this.fs(10))
            .fontColor(this.pal().accent)
            .backgroundColor(this.pal().accentSoft)
            .borderRadius(8)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .margin({ left: 8 })
        }
        if (this.modelChoiceSelectedFor(provider, model.id, mode)) {
          this.AppIcon('check', 18, 'accent')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      if (model.description !== undefined && model.description.length > 0) {
        Text(model.description)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textMuted)
          .width('100%')
          .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 11, bottom: 11 })
    .backgroundColor(this.modelChoiceSelectedFor(provider, model.id, mode) ? this.pal().accentSoft : this.pal().card)
    .borderRadius(16)
    .margin({ bottom: 7 })
    .enabled(!this.optionPickerBusy(mode))
    .onClick(() => {
      if (!this.optionPickerBusy(mode)) {
        if (mode === 'defaults') {
          this.chooseDefaultModelOption(provider, model.id, model.name)
        } else {
          this.chooseModelOption(provider, model.id)
        }
      }
    })
  }

  @Builder
  OptionsWorkspacePage(mode: string) {
    Scroll() {
      Column() {
        if (this.workspaces.length === 0) {
          Text(this.t('没有可用的工作区', 'No workspaces are available.'))
            .fontSize(this.fs(13))
            .fontColor(this.pal().textSecondary)
            .padding(16)
        }
        ForEach(this.workspaces, (workspace: WorkspaceInfo) => {
          this.OptionsChoiceRow('workspace', workspace.id, workspace.title, workspace.path,
            this.optionValueSelected('workspace', workspace.id, mode), true, mode)
        }, (workspace: WorkspaceInfo): string => workspace.id)
      }
      .width('100%')
      .padding({ top: 4, bottom: 18 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  OptionsPresetPage(mode: string) {
    Scroll() {
      Column() {
        if (this.presetItems().length === 0) {
          Text(this.t('当前 DSH 没有可用的预设模式', 'No preset modes are available in DSH right now.'))
            .fontSize(this.fs(13))
            .fontColor(this.pal().textSecondary)
            .padding(16)
        }
        ForEach(this.presetItems(), (preset: AgentPresetOption) => {
          this.OptionsChoiceRow('preset', preset.id, preset.name, this.presetOptionDetail(preset),
            this.optionValueSelected('preset', preset.id, mode), preset.available !== false, mode)
        }, (preset: AgentPresetOption): string => preset.id)
      }
      .width('100%')
      .padding({ top: 4, bottom: 18 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  OptionsModelPage(mode: string) {
    Scroll() {
      Column() {
        if (this.modelGroups().length === 0) {
          Text(this.t('当前 DSH 没有可用的模型', 'No models are available in DSH right now.'))
            .fontSize(this.fs(13))
            .fontColor(this.pal().textSecondary)
            .padding(16)
        }
        ForEach(this.modelGroups(), (group: ModelProviderGroup) => {
          Text(group.name)
            .fontSize(this.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().textMuted)
            .width('100%')
          .padding({ left: 4, top: 10, bottom: 6 })
          ForEach(this.modelModels(group), (model: ModelCatalogModel) => {
            this.ModelChoiceRow(group.id, model, mode)
          }, (model: ModelCatalogModel): string => group.id + ':' + model.id)
        }, (group: ModelProviderGroup): string => group.id)
      }
      .width('100%')
      .padding({ top: 4, bottom: 18 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  OptionsEffortPage(mode: string) {
    Scroll() {
      Column() {
        if (this.settingsModelDraftName.length > 0) {
          Text(this.settingsModelDraftName)
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().text)
            .width('100%')
            .padding({ left: 4, top: 4 })
        }
        Text(this.t('选择这个模型使用的思考强度。', 'Choose the reasoning effort for this model.'))
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textMuted)
          .width('100%')
          .padding({ left: 4, top: 4, bottom: 10 })
        this.OptionsChoiceRow('effort', '', this.t('默认', 'Default'),
          this.t('使用模型的默认思考强度', 'Use the model\'s default reasoning effort'),
          this.modelEffortSelected('', mode), true, mode)
        ForEach(this.settingsModelDraftEfforts(), (effort: ModelReasoningEffort) => {
          this.OptionsChoiceRow('effort', effort.id, effort.name,
            effort.description !== undefined ? effort.description : '',
            this.modelEffortSelected(effort.id, mode), true, mode)
        }, (effort: ModelReasoningEffort): string => effort.id)
      }
      .width('100%')
      .padding({ top: 4, bottom: 18 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  OptionsPermissionPage(mode: string) {
    Scroll() {
      Column() {
        ForEach(this.permissionOptions(), (option: PermissionOption) => {
          this.OptionsChoiceRow('permission', option.value, this.permissionDisplayName(option.value),
            option.description !== undefined ? option.description : '',
            this.optionValueSelected('permission', option.value, mode), true, mode)
        }, (option: PermissionOption): string => option.value)
        Text(this.t('权限由电脑上的 DSH 执行；“完全访问”会跳过审批，请谨慎选择。',
          'Permissions are enforced by DSH on your computer. "Full access" skips approvals; choose it carefully.'))
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textMuted)
          .width('100%')
          .padding({ left: 4, right: 4, top: 8 })
      }
      .width('100%')
      .padding({ top: 4, bottom: 18 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  SessionViewOptionsSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.showViewOptions = false
        })
      Column() {
        Row() {
          Text(this.t('视图选项', 'View options'))
            .fontSize(this.fs(19))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal().text)
          Blank()
          Text(this.t('完成', 'Done'))
            .fontSize(this.fs(14))
            .fontColor(this.pal().accent)
            .padding(8)
            .onClick(() => {
              this.showViewOptions = false
            })
        }
        .width('100%')
        .margin({ bottom: 6 })
        Scroll() {
          Column() {
            Text(this.t('分组方式', 'Group by'))
              .fontSize(this.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 6, top: 4, bottom: 4 })
            this.ViewOptionRow('group', 'workspace', '工作区', 'Workspace')
            this.ViewOptionRow('group', 'tree', '工作区树', 'Workspace Tree')
            this.ViewOptionRow('group', 'flat', '单一列表', 'In one list')
            Text(this.t('排序方式', 'Order by'))
              .fontSize(this.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 6, top: 12, bottom: 4 })
            this.ViewOptionRow('sort', 'manual', '手动', 'Manual')
            this.ViewOptionRow('sort', 'updated', '最近更新', 'Last updated')
            Text(this.t('筛选对话', 'Filter sessions'))
              .fontSize(this.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 6, top: 12, bottom: 4 })
            this.ViewOptionRow('filter', 'hideArchived', '隐藏已归档', 'Hide archived')
            this.ViewOptionRow('filter', 'showArchived', '全部对话（含已归档）', 'All conversations (show archived)')
            this.ViewOptionRow('filter', 'onlyArchived', '仅已归档', 'Archived only')
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 380 })
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .padding({ left: 18, right: 18, top: 18, bottom: 24 })
      .backgroundColor(this.pal().settingsBg)
      .borderRadius({ topLeft: 26, topRight: 26 })
    }
    .width('100%')
    .height('100%')
  }

  private settingValue(kind: string): string {
    if (kind === 'devices') {
      return this.deviceCountLabel()
    }
    if (kind === 'language') {
      return this.languageLabel()
    }
    if (kind === 'appearance') {
      return this.appearanceLabel()
    }
    if (kind === 'font') {
      return this.fontLevelLabel()
    }
    if (kind === 'launcherIcon') {
      return this.launcherIconLabel()
    }
    if (kind === 'defaultWorkspace') {
      return this.defaultWorkspaceLabel()
    }
    if (kind === 'defaultPreset') {
      return this.defaultPresetLabel()
    }
    if (kind === 'defaultPermission') {
      return this.defaultPermissionLabel()
    }
    if (kind === 'defaultModel') {
      return this.defaultModelLabel()
    }
    if (kind === 'refresh') {
      return this.refreshing ? this.t('刷新中…', 'Refreshing…') :
        (this.online ? this.t('在线', 'Online') : this.t('离线', 'Offline'))
    }
    if (kind === 'version') {
    return '0.7.0-alpha.17'
    }
    if (kind === 'models') {
      if (!this.modelsLoaded) {
        return ''
      }
      const count: number = this.modelProviders.length
      return this.t(count + ' 个提供商', count + (count === 1 ? ' provider' : ' providers'))
    }
    return ''
  }

  @Builder
  SettingRow(iconName: string, labelZh: string, labelEn: string, kind: string, last: boolean, danger: boolean) {
    Row() {
      if (kind === 'appearance') {
        if (this.appearanceMode === 'light' || (this.appearanceMode === 'system' && !this.systemDark)) {
          this.AppIcon('sun', 20, 'primary')
        } else {
          this.AppIcon('moon', 20, 'primary')
        }
      } else if (kind === 'help') {
        Text('?')
          .fontSize(this.fs(20))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().icon)
          .width(20)
          .height(24)
          .textAlign(TextAlign.Center)
      } else {
        this.AppIcon(iconName, 20, danger ? 'danger' : 'primary')
      }
      Text(this.t(labelZh, labelEn))
        .fontSize(this.fs(16))
        .fontColor(danger ? this.pal().danger : this.pal().text)
        .margin({ left: 9 })
      Blank()
      if (this.settingValue(kind).length > 0) {
        Text(this.settingValue(kind))
          .fontSize(this.fs(13))
          .fontColor(this.pal().textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '55%' })
          .textAlign(TextAlign.End)
      }
      if (kind !== 'none') {
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('chevron_right', 15, 'muted')
        }
          .margin({ left: 7 })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 14, bottom: 14 })
    .border({ width: { bottom: last ? 0 : 1 }, color: this.pal().borderSoft })
    .onTouch((event: TouchEvent) => {
      if (kind === 'appearance' && event.type === TouchType.Down) {
        this.appearanceAnchorTapWhileOpen = this.showAppearanceMenu
      }
    })
    .onClick(() => {
      if (kind === 'language') {
        this.pendingLanguage = this.languageMode !== 'system' && isSupportedLocale(this.languageMode)
          ? canonicalLocale(this.languageMode) : 'system'
        this.showAppearanceMenu = false
        this.showLanguagePicker = true
      } else if (kind === 'appearance') {
        const suppressReopen: boolean = this.appearanceAnchorTapWhileOpen
        this.appearanceAnchorTapWhileOpen = false
        this.showAppearanceMenu = suppressReopen ? false : true
      } else if (kind === 'font') {
        this.showAppearanceMenu = false
        this.settingsPage = 'font'
      } else if (kind === 'launcherIcon') {
        this.showAppearanceMenu = false
        this.launcherIconError = ''
        this.settingsPage = 'icon'
      } else if (kind === 'defaults') {
        this.openSettingsDefaults()
      } else if (kind === 'defaultWorkspace') {
        this.openSettingsDefaultsPicker('workspace')
      } else if (kind === 'defaultPreset') {
        this.openSettingsDefaultsPicker('preset')
      } else if (kind === 'defaultPermission') {
        this.openSettingsDefaultsPicker('permission')
      } else if (kind === 'defaultModel') {
        this.openSettingsDefaultsPicker('model')
      } else if (kind === 'devices') {
        this.showAppearanceMenu = false
        this.settingsPage = 'devices'
        this.refreshDevices()
      } else if (kind === 'help') {
        this.showAppearanceMenu = false
        this.settingsPage = 'help'
      } else if (kind === 'plugins') {
        this.openPluginsPage()
      } else if (kind === 'models') {
        this.showAppearanceMenu = false
        this.openModelsPage()
      } else if (kind === 'refresh') {
        this.refreshBootstrap(false)
      } else if (kind === 'disconnect') {
        this.disconnect(true)
      }
    })
    .bindPopup(this.showAppearanceMenu && kind === 'appearance', {
      builder: this.AppearanceMenu,
      placement: Placement.BottomRight,
      enableArrow: false,
      autoCancel: true,
      popupColor: this.pal().card,
      radius: 16,
      backgroundBlurStyle: BlurStyle.NONE,
      transition: this.rowMenuTransition(),
      onStateChange: (event: PopupStateChangeParam) => {
        this.showAppearanceMenu = event.isVisible
      }
    })
  }

  @Builder
  AppearanceMenu() {
    Column() {
      this.AppearanceOption('system', '系统', 'System')
      this.AppearanceOption('light', '浅色', 'Light')
      this.AppearanceOption('dark', '深色', 'Dark')
    }
    .width(154)
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(this.pal().card)
    .borderRadius(16)
    .shadow({ radius: 28, color: this.pal().floatingShadow, offsetY: 10 })
  }

  @Builder
  AppearanceOption(mode: string, labelZh: string, labelEn: string) {
    Row() {
      if (this.appearanceMode === mode) {
        this.AppIcon('check', 16, 'accent')
      } else {
        Blank()
          .width(16)
      }
      Text(this.t(labelZh, labelEn))
        .fontSize(this.fs(15))
        .fontColor(this.pal().text)
        .margin({ left: 8 })
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 10, bottom: 10 })
    .onClick(() => {
      this.selectAppearance(mode)
    })
  }

  @Builder
  ApprovalCard(approval: ApprovalRequestInfo) {
    Row() {
      Column() {
        Row({ space: 8 }) {
          Circle({ width: 7, height: 7 })
            .fill(this.pal().warning)
          Text(this.t('等待审批', 'Waiting for approval'))
            .fontSize(this.fs(13))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal().warning)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 10 })
        .backgroundColor(this.pal().warningSoft)
        .alignItems(VerticalAlign.Center)
        Column() {
          Text(this.approvalTool(approval))
            .fontSize(this.fs(16))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().text)
            .width('100%')
          if (this.approvalReason(approval).length > 0) {
            Text(this.approvalReason(approval))
              .fontSize(this.fs(14))
              .lineHeight(this.fs(22))
              .fontColor(this.pal().textSecondary)
              .width('100%')
              .maxLines(6)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 6 })
          }
          Text(this.t('“允许一次”仅对本次调用生效；“拒绝”后不会执行。',
            'Allow once applies to this call only; Reject prevents it.'))
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().textMuted)
            .width('100%')
            .margin({ top: 10 })
          if (this.approvalError.length > 0 && this.approvalErrorId === this.approvalId(approval)) {
            Text(this.approvalError)
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().danger)
              .width('100%')
              .margin({ top: 8 })
          }
          Row({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              Text(this.t('拒绝', 'Reject'))
                .fontSize(this.fs(14))
                .fontColor(this.pal().text)
            }
            .height(40)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(this.pal().surfaceSoft)
            .border({ width: 1, color: this.pal().borderSoft })
            .enabled(this.approvalBusyId.length === 0)
            .onClick(() => {
              this.decideApproval(this.approvalId(approval), 'rejected')
            })
            Stack({ alignContent: Alignment.Center }) {
              Text(this.approvalBusyId === this.approvalId(approval) ?
                this.t('提交中…', 'Submitting…') : this.t('允许一次', 'Allow once'))
                .fontSize(this.fs(14))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pal().chatBg)
            }
            .height(40)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(this.approvalBusyId.length > 0 ? this.pal().textMuted : this.pal().text)
            .enabled(this.approvalBusyId.length === 0)
            .onClick(() => {
              this.decideApproval(this.approvalId(approval), 'allowed-once')
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .margin({ top: 14 })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .backgroundColor(this.pal().card)
      .borderRadius(18)
      .clip(true)
      .border({ width: 1, color: this.pal().borderSoft })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  SettingsView() {
    Column() {
      if (this.settingsPage === 'font') {
        this.FontSizePage()
      } else if (this.settingsPage === 'icon') {
        this.IconPage()
      } else if (this.settingsPage === 'defaults') {
        this.SettingsDefaultsPage()
      } else if (this.settingsPage === 'devices') {
        this.DevicesPage()
      } else if (this.settingsPage === 'help') {
        this.HelpPage()
      } else if (this.settingsPage === 'plugins') {
        this.PluginsPage()
      } else if (this.settingsPage === 'models' || this.settingsPage === 'modelProvider' ||
        this.settingsPage === 'modelsAdd' || this.settingsPage === 'modelsAux' ||
        this.settingsPage === 'modelForm') {
        this.SettingsModelsPage()
      } else {
        this.SettingsMain()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  SettingsHeader(titleZh: string, titleEn: string, backKind: string) {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        this.AppIcon('chevron_left', 22, 'primary')
      }
      .width(36)
      .height(36)
      .borderRadius(18)
      .backgroundColor(this.pal().surfaceSoft)
      .onClick(() => {
        if (backKind === 'close') {
          this.closeSettings()
        } else if (backKind === 'defaults') {
          this.settingsDefaultsBack()
        } else if (backKind === 'models') {
          this.settingsPage = 'models'
          this.modelEditError = ''
          this.modelActionError = ''
        } else if (backKind === 'provider') {
          this.settingsPage = 'modelProvider'
        } else if (backKind === 'add') {
          this.settingsPage = 'modelsAdd'
        } else {
          this.settingsPage = 'main'
          this.showAppearanceMenu = false
        }
      })
      Text(this.t(titleZh, titleEn))
        .fontSize(this.fs(18))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.pal().text)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
      Blank()
        .width(36)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 10 })
  }

  @Builder
  SettingsDefaultsPage() {
    Column() {
      if (this.settingsDefaultsPage === 'main') {
        this.SettingsHeader('新对话默认', 'New chat defaults', 'back')
      } else if (this.settingsDefaultsPage === 'workspace') {
        this.SettingsHeader('默认工作区', 'Default workspace', 'defaults')
      } else if (this.settingsDefaultsPage === 'preset') {
        this.SettingsHeader('默认预设模式', 'Default preset mode', 'defaults')
      } else if (this.settingsDefaultsPage === 'permission') {
        this.SettingsHeader('默认权限', 'Default permission', 'defaults')
      } else {
        this.SettingsHeader('默认模型', 'Default model', 'defaults')
      }
      if (this.conversationOptionsLoading) {
        Row() {
          LoadingProgress()
            .width(20)
            .height(20)
            .color(this.pal().accent)
          Text(this.t('读取对话选项…', 'Loading conversation options…'))
            .fontSize(this.fs(12))
            .fontColor(this.pal().textSecondary)
            .margin({ left: 8 })
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .padding({ left: 24, right: 24, top: 4, bottom: 4 })
      }
      if (this.conversationOptionsError.length > 0) {
        Text(this.conversationOptionsError)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().danger)
          .width('100%')
          .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
          .padding({ left: 24, right: 24, top: 4, bottom: 4 })
      }
      if (this.settingsDefaultsError.length > 0) {
        Text(this.settingsDefaultsError)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().danger)
          .width('100%')
          .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
          .padding({ left: 24, right: 24, top: 4, bottom: 4 })
      }
      if (this.settingsDefaultsPage === 'main') {
        this.SettingsDefaultsMainPage()
      } else {
        Column() {
          if (this.settingsDefaultsPage === 'workspace') {
            this.OptionsWorkspacePage('defaults')
          } else if (this.settingsDefaultsPage === 'preset') {
            this.OptionsPresetPage('defaults')
          } else if (this.settingsDefaultsPage === 'model') {
            this.OptionsModelPage('defaults')
          } else if (this.settingsDefaultsPage === 'effort') {
            this.OptionsEffortPage('defaults')
          } else if (this.settingsDefaultsPage === 'permission') {
            this.OptionsPermissionPage('defaults')
          }
        }
        .width('100%')
        .layoutWeight(1)
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .padding({ left: 16, right: 16 })
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  SettingsDefaultsMainPage() {
    Scroll() {
      Column() {
        Column() {
          this.SettingsDefaultsChoiceRow('defaultWorkspace', 'folder', '默认工作区', 'Default workspace')
          this.SettingsDefaultsChoiceRow('defaultPreset', 'workspace', '默认预设模式', 'Default preset mode')
          this.SettingsDefaultsChoiceRow('defaultPermission', 'lock', '默认权限', 'Default permission')
          this.DefaultModelSettingRow()
        }
        .width('100%')
        .backgroundColor(this.pal().card)
        .borderRadius(20)
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 16, right: 16, top: 4, bottom: 28 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  ModelSectionTitle(titleZh: string, titleEn: string, top: number) {
    Text(this.t(titleZh, titleEn))
      .fontSize(this.fs(12))
      .fontColor(this.pal().textMuted)
      .width('100%')
      .padding({ left: 14, top: top, bottom: 8 })
  }

  @Builder
  ModelHint(textZh: string, textEn: string, tone: string) {
    Text(this.t(textZh, textEn))
      .fontSize(this.fs(11))
      .lineHeight(this.fs(17))
      .fontColor(tone === 'danger' ? this.pal().danger :
        (tone === 'warning' ? this.pal().warning : this.pal().textMuted))
      .width('100%')
      .padding({ left: 14, right: 14, top: 6 })
  }

  @Builder
  ModelPickRow(label: string, selected: boolean, kind: string) {
    Row() {
      Text(label)
        .fontSize(this.fs(14))
        .fontColor(this.pal().text)
        .layoutWeight(1)
      if (selected) {
        this.AppIcon('check', 16, 'accent')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .backgroundColor(selected ? this.pal().accentSoft : '#00000000')
    .onClick(() => {
      if (kind.indexOf('reasoning:') === 0) {
        this.toggleReasoningLevel(kind.substring(10))
      } else if (kind.indexOf('retryCode:') === 0) {
        this.toggleRetryCode(kind.substring(10))
      } else if (kind.indexOf('discovery:') === 0) {
        this.toggleDiscoveryModel(kind.substring(10))
      } else if (kind.indexOf('protocol:') === 0) {
        this.modelEditApi = kind.substring(9)
      } else if (kind.indexOf('protocolAdd:') === 0) {
        this.modelAddApi = kind.substring(12)
      } else if (kind === 'aux:automatic') {
        this.saveAuxiliary('automatic')
      } else if (kind.indexOf('retry:') === 0) {
        this.modelRetryMode = kind.substring(6)
        this.modelRetryDirty = true
        this.modelRetryError = ''
      }
    })
  }

  private toggleRetryCode(code: string): void {
    const codes: string[] = this.modelRetryCodes.slice()
    const index: number = codes.indexOf(code)
    if (index >= 0) {
      if (codes.length > 1) {
        codes.splice(index, 1)
      }
    } else {
      codes.push(code)
    }
    this.modelRetryCodes = codes
    this.modelRetryDirty = true
  }

  private auxiliaryValueLabel(): string {
    const value: string | ModelSelection | undefined = this.modelAuxiliary.value
    if (value === undefined || typeof value === 'string') {
      return this.t('自动选择', 'Automatic')
    }
    const selection: ModelSelection = value as ModelSelection
    const name: string = this.findModelName(selection.provider, selection.model)
    let label: string = selection.provider + ' · ' + (name.length > 0 ? name : selection.model)
    const effort: string = selection.reasoningEffort !== undefined ? selection.reasoningEffort : ''
    if (effort.length > 0) {
      const effortName: string = this.modelEffortName(selection.provider, selection.model, effort)
      if (effortName.length > 0) {
        label = label + ' · ' + effortName
      }
    }
    return label
  }

  private findModelName(provider: string, model: string): string {
    const groups: ModelProviderGroup[] = this.modelCatalog.groups !== undefined ? this.modelCatalog.groups : []
    for (let i: number = 0; i < groups.length; i++) {
      if (groups[i].id !== provider) {
        continue
      }
      const group: ModelProviderGroup = groups[i]
      const listed: ModelCatalogModel[] | undefined = group.models
      const models: ModelCatalogModel[] = listed !== undefined ? listed : []
      for (let j: number = 0; j < models.length; j++) {
        if (models[j].id === model) {
          return models[j].name
        }
      }
    }
    return ''
  }

  @Builder
  PluginBundleSection(official: boolean, labelZh: string, labelEn: string) {
    if (this.pluginBundlesByOfficial(official).length > 0) {
      Column() {
        Text(this.t(labelZh, labelEn) + ' · ' + this.pluginBundlesByOfficial(official).length)
          .fontSize(this.fs(12))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .padding({ left: 4, top: 6, bottom: 8 })
        ForEach(this.pluginBundlesByOfficial(official), (bundle: PluginBundleInfo) => {
          this.PluginBundleRow(bundle)
        }, (bundle: PluginBundleInfo): string => bundle.name)
      }
      .width('100%')
    }
  }

  @Builder
  PluginBundleRow(bundle: PluginBundleInfo) {
    Row() {
      Column() {
        Text(this.pluginBundleTitle(bundle))
          .fontSize(this.fs(15))
          .fontColor(this.pal().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.pluginBundleSubtitle(bundle))
          .fontSize(this.fs(11))
          .lineHeight(this.fs(16))
          .fontColor(this.pal().textMuted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: bundle.enabled === true })
        .selectedColor(this.pal().accent)
        .enabled(this.pluginToggleBusy.length === 0)
        .margin({ left: 10 })
        .onChange((isOn: boolean) => {
          if (isOn !== (bundle.enabled === true)) {
            this.onPluginBundleToggle(bundle, isOn)
          }
        })
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(this.pal().card)
    .borderRadius(16)
    .margin({ bottom: 8 })
  }

  @Builder
  PluginBuiltinSection() {
    if (this.pluginBuiltins.length > 0) {
      Column() {
        Text(this.t('内置', 'Built-in') + ' · ' + this.pluginBuiltins.length)
          .fontSize(this.fs(12))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .padding({ left: 4, top: 6, bottom: 8 })
        ForEach(this.pluginBuiltins, (item: PluginBuiltinInfo) => {
          Row() {
            Column() {
              Text(this.pluginBuiltinTitle(item))
                .fontSize(this.fs(15))
                .fontColor(this.pal().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              Text(this.t('DSH 内置组件，在电脑端配置', 'Built into DSH; configure on your computer'))
                .fontSize(this.fs(11))
                .lineHeight(this.fs(16))
                .fontColor(this.pal().textMuted)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 14, right: 12, top: 12, bottom: 12 })
          .backgroundColor(this.pal().card)
          .borderRadius(16)
          .margin({ bottom: 8 })
        }, (item: PluginBuiltinInfo): string => item.id)
      }
      .width('100%')
    }
  }

  @Builder
  PluginsPage() {
    Column() {
      this.SettingsHeader('插件管理', 'Plugin manager', 'back')
      if (this.pluginsLoading && !this.pluginsLoaded) {
        Row() {
          LoadingProgress()
            .width(20)
            .height(20)
            .color(this.pal().accent)
          Text(this.t('读取插件列表…', 'Loading plugins…'))
            .fontSize(this.fs(12))
            .fontColor(this.pal().textSecondary)
            .margin({ left: 8 })
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .padding({ left: 24, right: 24, top: 8, bottom: 8 })
      }
      if (this.pluginsError.length > 0) {
        Text(this.pluginsError)
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().danger)
          .width('100%')
          .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
          .padding({ left: 24, right: 24, top: 4, bottom: 6 })
      }
      Scroll() {
        Column() {
          Text(this.t('已安装与实验性按 DSH 插件包分组；内置为电脑端 DSH 的内置组件，移动端只读展示。安装、移除与更新请在桌面 DSH 完成。',
            'Installed and Experimental follow DSH plugin bundles. Built-in lists DSH built-in components read-only on mobile. Install, remove and update plugins from DSH Desktop.'))
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().textMuted)
            .width('100%')
            .padding({ left: 4, right: 4, top: 2, bottom: 10 })
          if (this.pluginsLoaded && this.pluginBundles.length === 0 && this.pluginBuiltins.length === 0) {
            Text(this.t('没有可读取的插件', 'No plugins are available.'))
              .fontSize(this.fs(13))
              .fontColor(this.pal().textSecondary)
              .padding(16)
          }
          this.PluginBundleSection(false, '已安装', 'Installed')
          this.PluginBuiltinSection()
          this.PluginBundleSection(true, '实验性', 'Experimental')
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .padding({ left: 16, right: 16, top: 4, bottom: 28 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  SettingsModelsPage() {
    Column() {
      if (this.settingsPage === 'modelProvider') {
        this.ModelProviderPage()
      } else if (this.settingsPage === 'modelsAdd') {
        this.ModelsAddPage()
      } else if (this.settingsPage === 'modelsAux') {
        this.ModelsAuxPage()
      } else if (this.settingsPage === 'modelForm') {
        this.ModelFormPage()
      } else {
        this.ModelsListPage()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  ModelsListPage() {
    Column() {
      this.SettingsHeader('模型', 'Models', 'back')
      if (this.modelsLoading) {
        Row() {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.pal().accent)
          Text(this.t('读取模型设置…', 'Loading model settings…'))
            .fontSize(this.fs(12))
            .fontColor(this.pal().textSecondary)
            .margin({ left: 8 })
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .padding({ left: 24, right: 24, top: 4, bottom: 4 })
      }
      if (this.modelsError.length > 0) {
        this.ModelHint(this.modelsError, this.modelsError, 'danger')
      }
      if (this.modelActionError.length > 0) {
        this.ModelHint(this.modelActionError, this.modelActionError, 'danger')
      }
      if (this.modelSecurityError.length > 0) {
        this.ModelHint(this.modelSecurityError, this.modelSecurityError, 'warning')
      }
      if (this.modelActionMessage.length > 0) {
        Text(this.modelActionMessage)
          .fontSize(this.fs(12))
          .fontColor(this.pal().success)
          .width('100%')
          .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
          .padding({ left: 24, right: 24, top: 6, bottom: 4 })
      }
      Scroll() {
        Column() {
          this.ModelSectionTitle('提供商', 'Providers', 8)
          Column() {
            ForEach(this.modelProviders, (row: ModelSettingProvider, index: number) => {
              this.ModelProviderRow(row,
                index === this.modelProviders.length - 1 && !this.canAddModelProvider())
            }, (row: ModelSettingProvider): string => (row.provider !== undefined ? row.provider : '') +
              ':' + (row.revision !== undefined ? row.revision : 0) +
              ':' + (row.displayName !== undefined ? row.displayName : ''))
            if (this.canAddModelProvider()) {
              Row() {
                this.AppIcon('plus', 18, 'accent')
                Text(this.t('添加模型提供商', 'Add a model provider'))
                  .fontSize(this.fs(15))
                  .fontColor(this.pal().accent)
                  .margin({ left: 9 })
                Blank()
              }
              .width('100%')
              .padding({ left: 16, right: 12, top: 14, bottom: 14 })
              .onClick(() => {
                this.openAddProvider()
              })
            }
          }
          .width('100%')
          .backgroundColor(this.pal().card)
          .borderRadius(20)

          if (this.modelProviders.length === 0 && !this.modelsLoading) {
            this.ModelHint('当前 DSH 还没有配置任何模型提供商。',
              'No model provider is configured in DSH yet.', 'muted')
          }

          if (this.modelAuxiliary.available === true) {
            this.ModelSectionTitle('辅助模型', 'Auxiliary model', 22)
            Column() {
              Row() {
                this.AppIcon('think', 18, 'primary')
                Column() {
                  Text(this.t('标题与后台任务使用', 'Used for titles and background tasks'))
                    .fontSize(this.fs(14))
                    .fontColor(this.pal().text)
                  Text(this.auxiliaryValueLabel())
                    .fontSize(this.fs(12))
                    .fontColor(this.pal().textSecondary)
                    .margin({ top: 3 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .margin({ left: 9 })
                this.AppIcon('chevron_right', 15, 'muted')
              }
              .width('100%')
              .padding({ left: 16, right: 12, top: 13, bottom: 13 })
              .onClick(() => {
                if (!this.auxModelPopupVisible) {
                  this.clearAuxPending()
                }
                this.auxModelPopupVisible = !this.auxModelPopupVisible
              })
              .bindPopup(this.auxModelPopupVisible, {
                builder: this.AuxModelPopup,
                placement: Placement.BottomRight,
                enableArrow: false,
                autoCancel: true,
                popupColor: this.pal().card,
                radius: 16,
                width: 340,
                backgroundBlurStyle: BlurStyle.NONE,
                transition: this.rowMenuTransition(),
                onStateChange: (event: PopupStateChangeParam) => {
                  this.auxModelPopupVisible = event.isVisible
                  if (!event.isVisible) {
                    this.clearAuxPending()
                  }
                }
              })
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
          }
          if (!this.modelsWritable && this.modelsLoaded) {
            this.ModelHint('当前 DSH 的模型设置为只读。',
              'The model settings are read-only in this DSH.', 'warning')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16, top: 4, bottom: 28 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ModelProviderRow(row: ModelSettingProvider, last: boolean) {
    Row() {
      this.AppIcon(row.adapter === 'account' ? 'user' : 'think', 18, 'primary')
      Column() {
        Text(row.displayName !== undefined && row.displayName.length > 0
          ? row.displayName : (row.provider !== undefined ? row.provider : ''))
          .fontSize(this.fs(15))
          .fontColor(this.pal().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.modelProviderSubtitle(row))
          .fontSize(this.fs(11))
          .lineHeight(this.fs(16))
          .fontColor(row.error !== undefined && row.error.length > 0
            ? this.pal().warning : this.pal().textMuted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 3 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 9 })
      this.AppIcon('chevron_right', 15, 'muted')
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 13, bottom: 13 })
    .border({ width: { bottom: last ? 0 : 1 }, color: this.pal().borderSoft })
    .onClick(() => {
      this.openProviderEditor(row.provider !== undefined ? row.provider : '')
    })
  }

  private modelProviderSubtitle(row: ModelSettingProvider): string {
    const bits: string[] = []
    const models: ModelSettingModel[] = row.models !== undefined ? row.models : []
    bits.push(this.t(models.length + ' 个模型', models.length + (models.length === 1 ? ' model' : ' models')))
    if (row.adapter === 'account') {
      bits.push(this.t('账号登录', 'Account sign-in'))
    } else if (row.keySupported === true) {
      const credential: ModelCredentialStatus | null | undefined = row.credential
      bits.push(credential !== null && credential !== undefined && credential.configured === true
        ? this.t('密钥已配置', 'Key configured')
        : this.t('需要密钥', 'Key required'))
    }
    if (row.isCustom === true) {
      bits.push(this.t('自定义', 'Custom'))
    }
    if (row.error !== undefined && row.error.length > 0) {
      bits.push(this.t('配置有错误', 'Configuration error'))
    }
    return bits.join(' · ')
  }

  private canAddModelProvider(): boolean {
    return this.modelAvailableProviders.length > 0 && this.modelsWritable &&
      this.modelSecurityError.length === 0
  }

  @Builder
  ModelProviderPage() {
    Column() {
      this.SettingsHeader(this.modelEditHeaderTitleZh(), this.modelEditHeaderTitleEn(), 'models')
      Scroll() {
        Column() {
          if (this.modelActionError.length > 0) {
            this.ModelHint(this.modelActionError, this.modelActionError, 'danger')
          }
          if (this.modelEditError.length > 0) {
            this.ModelHint(this.modelEditError, this.modelEditError, 'danger')
          }
          if (this.modelSecurityError.length > 0) {
            this.ModelHint(this.modelSecurityError, this.modelSecurityError, 'warning')
          }
          Column() {
            this.ModelInfoRow('提供商 ID', 'Provider ID', this.modelEditingProvider)
            this.ModelInfoRow('类型', 'Kind', this.modelProviderKindLabel())
            this.ModelInfoRow('状态', 'Status', this.modelProviderStatusLabel())
          }
          .width('100%')
          .backgroundColor(this.pal().card)
          .borderRadius(20)
          .margin({ top: 4 })

          if (this.modelProviderKeyVisible()) {
            this.ModelSectionTitle('API 密钥', 'API key', 22)
            Column() {
              if (this.modelKeyEditing) {
                TextInput({ text: this.modelKeyDraft, placeholder: this.t('粘贴新的 API 密钥', 'Paste the new API key') })
                  .id('model-key-input')
                  .type(this.modelKeyVisible ? InputType.Normal : InputType.Password)
                  .width('100%')
                  .height(42)
                  .fontSize(this.fs(14))
                  .fontColor(this.pal().text)
                  .placeholderColor(this.pal().textMuted)
                  .backgroundColor(this.pal().surfaceSoft)
                  .borderRadius(12)
                  .padding({ left: 10, right: 10 })
                  .onChange((next: string) => {
                    this.modelKeyDraft = next
                  })
                Row() {
                  Text(this.modelKeyVisible ? this.t('隐藏', 'Hide') : this.t('显示', 'Show'))
                    .fontSize(this.fs(13))
                    .fontColor(this.pal().textSecondary)
                    .padding({ left: 4, right: 10, top: 9, bottom: 9 })
                    .onClick(() => {
                      this.modelKeyVisible = !this.modelKeyVisible
                    })
                  Blank()
                  Text(this.t('取消', 'Cancel'))
                    .fontSize(this.fs(13))
                    .fontColor(this.pal().textSecondary)
                    .padding({ left: 8, right: 10, top: 9, bottom: 9 })
                    .onClick(() => {
                      this.modelKeyEditing = false
                      this.modelKeyDraft = ''
                      this.modelKeyVisible = false
                    })
                  Text(this.modelsBusy ? this.t('保存中…', 'Saving…') : this.t('保存密钥', 'Save key'))
                    .fontSize(this.fs(13))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.modelsBusy ? this.pal().textMuted : this.pal().accent)
                    .padding({ left: 8, right: 4, top: 9, bottom: 9 })
                    .onClick(() => {
                      this.saveProviderKey(this.modelEditingProvider, this.modelKeyDraft)
                    })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                .margin({ top: 2 })
                this.ModelHint('密钥只会写入电脑上的 DSH 凭据库，不会显示或保存在手机上。',
                  'The key is written only to DSH credentials on the computer; it is never shown or stored on this device.', 'muted')
              } else {
                Row() {
                  Text(this.keyStateLabel(this.currentModelProvider()))
                    .fontSize(this.fs(13))
                    .fontColor(this.pal().textSecondary)
                    .layoutWeight(1)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.t('更换', 'Replace'))
                    .fontSize(this.fs(13))
                    .fontColor(this.pal().accent)
                    .padding({ left: 8, right: 8, top: 8, bottom: 8 })
                    .onClick(() => {
                      this.modelKeyEditing = true
                      this.modelKeyDraft = ''
                      this.modelKeyVisible = false
                    })
                  if (this.modelCredentialConfigured()) {
                    Text(this.t('清除', 'Clear'))
                      .fontSize(this.fs(13))
                      .fontColor(this.modelConfirmClearKey ? this.pal().danger : this.pal().textSecondary)
                      .padding({ left: 8, right: 4, top: 8, bottom: 8 })
                      .onClick(() => {
                        if (this.modelConfirmClearKey) {
                          this.clearProviderKey(this.modelEditingProvider)
                        } else {
                          this.modelConfirmClearKey = true
                        }
                      })
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                if (this.modelConfirmClearKey) {
                  this.ModelHint('再次点击“清除”即删除电脑上的这把密钥。',
                    'Tap Clear again to delete this key from the computer.', 'warning')
                }
              }
              if (this.currentModelProvider().nativeAuthEnv !== undefined &&
                (this.currentModelProvider().nativeAuthEnv as string[]).length > 0) {
                this.ModelHint('也支持环境变量：' + (this.currentModelProvider().nativeAuthEnv as string[]).join(', '),
                  'Environment fallback: ' + (this.currentModelProvider().nativeAuthEnv as string[]).join(', '), 'muted')
              }
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .padding({ top: 10, bottom: 10 })
          }

          if (this.currentModelProvider().adapter !== 'account') {
            this.ModelSectionTitle('端点', 'Endpoint', 22)
            Column() {
              Text(this.t('基础地址', 'Base URL'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .width('100%')
              TextInput({
                text: this.modelEditBaseURL,
                placeholder: this.currentModelProvider().defaultBaseURL !== undefined &&
                  (this.currentModelProvider().defaultBaseURL as string).length > 0
                  ? this.currentModelProvider().defaultBaseURL as string
                  : this.t('留空使用默认端点', 'Leave empty to use the default endpoint')
              })
                .id('model-base-url')
                .width('100%')
                .height(42)
                .margin({ top: 6 })
                .fontSize(this.fs(14))
                .fontColor(this.pal().text)
                .placeholderColor(this.pal().textMuted)
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(12)
                .padding({ left: 10, right: 10 })
                .onChange((next: string) => {
                  this.modelEditBaseURL = next
                })
              if (this.currentModelProvider().isCustom === true) {
                Text(this.t('显示名称', 'Display name'))
                  .fontSize(this.fs(12))
                  .fontColor(this.pal().textSecondary)
                  .width('100%')
                  .margin({ top: 12 })
                TextInput({ text: this.modelEditDisplayName, placeholder: this.modelEditingProvider })
                  .width('100%')
                  .height(42)
                  .margin({ top: 6 })
                  .fontSize(this.fs(14))
                  .fontColor(this.pal().text)
                  .placeholderColor(this.pal().textMuted)
                  .backgroundColor(this.pal().surfaceSoft)
                  .borderRadius(12)
                  .padding({ left: 10, right: 10 })
                  .onChange((next: string) => {
                    this.modelEditDisplayName = next
                  })
                Text(this.t('API 协议', 'API protocol'))
                  .fontSize(this.fs(12))
                  .fontColor(this.pal().textSecondary)
                  .width('100%')
                  .margin({ top: 12 })
                Column() {
                  ForEach(this.modelProtocols, (protocol: string) => {
                    this.ModelPickRow(protocol, this.modelEditApi === protocol,
                      'protocol:' + protocol)
                  }, (protocol: string): string => protocol)
                }
                .width('100%')
                .margin({ top: 6 })
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(12)
              }
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .padding({ left: 14, right: 14, top: 12, bottom: 14 })
          }

          this.ModelSectionTitle('模型', 'Models', 22)
          Column() {
            ForEach(this.modelEditModels, (model: ModelEditDraft, index: number) => {
              this.ModelDraftRow(model, index, 'provider')
            }, (model: ModelEditDraft, index: number): string =>
              (model.originalId.length > 0 ? model.originalId : model.id) + ':' + index.toString())
            Row() {
              this.AppIcon('plus_circle', 16, 'accent')
              Text(this.t('添加模型', 'Add model'))
                .fontSize(this.fs(13))
                .fontColor(this.pal().accent)
                .margin({ left: 6 })
              Blank()
              if (this.currentModelProvider().modelsExplicit === true && !this.modelModelsReset) {
                Text(this.t('恢复默认', 'Reset to default'))
                  .fontSize(this.fs(12))
                  .fontColor(this.pal().textSecondary)
                  .padding({ left: 8, right: 4, top: 6, bottom: 6 })
                  .onClick(() => {
                    this.modelModelsReset = true
                    this.modelModelsDirty = true
                    this.modelEditError = ''
                  })
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .onClick(() => {
              this.openModelForm('provider', -1)
            })
          }
          .width('100%')
          .backgroundColor(this.pal().card)
          .borderRadius(20)
          if (this.modelModelsReset) {
            this.ModelHint('保存后会恢复为安装目录提供的默认模型列表。',
              'Saving restores the default model list from the installed catalog.', 'warning')
          }

          if (this.modelRetryModeShown()) {
            this.ModelSectionTitle('重试策略', 'Retry policy', 22)
            Column() {
              this.ModelPickRow(this.t('继承默认', 'Inherit'), this.modelRetryMode === 'inherit', 'retry:inherit')
              this.ModelPickRow(this.t('仅临时错误', 'Transient errors only'),
                this.modelRetryMode === 'normal', 'retry:normal')
              this.ModelPickRow(this.t('所有错误', 'All errors'), this.modelRetryMode === 'always', 'retry:always')
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
          }
          if (this.modelRetryMode !== 'inherit') {
            Column() {
              if (this.modelRetryMode === 'normal') {
                this.ModelNumberField('最大重试次数', 'Max retries', this.modelRetryMaxRetries, 'retryMaxRetries')
              }
              this.ModelNumberField('初始延迟（毫秒）', 'Initial delay (ms)', this.modelRetryInitialDelay, 'retryInitialDelay')
              this.ModelNumberField('最大延迟（毫秒）', 'Max delay (ms)', this.modelRetryMaxDelay, 'retryMaxDelay')
              this.ModelNumberField('抖动比例（0–1）', 'Jitter (0–1)', this.modelRetryJitter, 'retryJitter')
              if (this.modelRetryMode === 'normal') {
                this.ModelSectionTitle('可重试错误码', 'Retryable codes', 14)
                Column() {
                  ForEach(this.modelRetryableCodes, (code: string) => {
                    this.ModelPickRow(code, this.modelRetryCodes.indexOf(code) >= 0, 'retryCode:' + code)
                  }, (code: string): string => code)
                }
                .width('100%')
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(12)
                Text(this.t('自定义错误码（逗号分隔）', 'Custom codes (comma separated)'))
                  .fontSize(this.fs(12))
                  .fontColor(this.pal().textSecondary)
                  .width('100%')
                  .margin({ top: 12 })
                TextInput({ text: this.modelRetryCustomCodes, placeholder: 'MY_CODE, OTHER_CODE' })
                  .width('100%')
                  .height(40)
                  .margin({ top: 6 })
                  .fontSize(this.fs(13))
                  .fontColor(this.pal().text)
                  .placeholderColor(this.pal().textMuted)
                  .backgroundColor(this.pal().surfaceSoft)
                  .borderRadius(12)
                  .padding({ left: 10, right: 10 })
                  .onChange((next: string) => {
                    this.modelRetryCustomCodes = next
                    this.modelRetryDirty = true
                  })
              }
              if (this.modelRetryError.length > 0) {
                this.ModelHint(this.modelRetryError, this.modelRetryError, 'danger')
              }
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .padding({ left: 14, right: 14, top: 10, bottom: 14 })
          }

          if (this.currentModelProvider().removable === true) {
            this.ModelSectionTitle('危险操作', 'Danger zone', 22)
            Column() {
              Row() {
                Text(this.modelConfirmRemoveProvider ? this.t('再次点击确认移除', 'Tap again to confirm removal')
                  : this.t('移除这个提供商', 'Remove this provider'))
                  .fontSize(this.fs(14))
                  .fontColor(this.pal().danger)
                Blank()
              }
              .width('100%')
              .padding({ left: 16, right: 12, top: 14, bottom: 14 })
              .onClick(() => {
                if (this.modelConfirmRemoveProvider) {
                  this.removeProvider(this.modelEditingProvider)
                } else {
                  this.modelConfirmRemoveProvider = true
                }
              })
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            this.ModelHint('只会移除 DSH 中的这个提供商配置，不会删除安装目录或历史会话。',
              'Only this provider configuration is removed; the installed catalog and history stay.', 'muted')
          }
          if (this.modelEditError.length > 0) {
            this.ModelHint(this.modelEditError, this.modelEditError, 'danger')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16, top: 4, bottom: 24 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      if (this.currentModelProvider().editable === true && this.modelSecurityError.length === 0) {
        Row() {
          Text(this.modelsBusy ? this.t('保存中…', 'Saving…') : this.t('保存', 'Save'))
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.modelsBusy ? this.pal().textMuted : this.pal().onAccent)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(44)
            .backgroundColor(this.modelsBusy ? this.pal().switchOff : this.pal().accent)
            .borderRadius(14)
            .onClick(() => {
              if (!this.modelsBusy) {
                this.saveProviderDraft(this.currentModelProvider(), this.modelEditingProvider)
              }
            })
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .padding({ left: 16, right: 16, top: 8, bottom: 14 })
      }
    }
    .width('100%')
    .height('100%')
  }

  private currentModelProvider(): ModelSettingProvider {
    const row: ModelSettingProvider | undefined = this.providerFor(this.modelEditingProvider)
    if (row !== undefined) {
      return row
    }
    return {}
  }

  private modelEditHeaderTitleZh(): string {
    const row: ModelSettingProvider = this.currentModelProvider()
    return row.displayName !== undefined && row.displayName.length > 0 ? row.displayName : this.modelEditingProvider
  }

  private modelEditHeaderTitleEn(): string {
    return this.modelEditHeaderTitleZh()
  }

  private modelProviderKindLabel(): string {
    const row: ModelSettingProvider = this.currentModelProvider()
    if (row.adapter === 'account') {
      return this.t('DSH 账号', 'DSH account')
    }
    if (row.adapter === 'deepseek') {
      return this.t('内置 DeepSeek API', 'Built-in DeepSeek API')
    }
    if (row.isCustom === true) {
      return this.t('自定义 API', 'Custom API')
    }
    return this.t('内置提供商', 'Built-in provider')
  }

  private modelProviderStatusLabel(): string {
    const row: ModelSettingProvider = this.currentModelProvider()
    if (row.error !== undefined && row.error.length > 0) {
      return this.t('配置有错误', 'Configuration error')
    }
    return row.active === true ? this.t('已启用', 'Active') : this.t('已配置', 'Configured')
  }

  private modelProviderKeyVisible(): boolean {
    const row: ModelSettingProvider = this.currentModelProvider()
    return row.adapter !== 'account' && row.keySupported === true
  }

  private modelCredentialConfigured(): boolean {
    const row: ModelSettingProvider = this.currentModelProvider()
    return row.credential !== undefined && row.credential !== null && row.credential.configured === true
  }

  private modelRetryModeShown(): boolean {
    const row: ModelSettingProvider = this.currentModelProvider()
    return row.adapter === 'pi-ai' || row.adapter === 'deepseek'
  }

  @Builder
  ModelInfoRow(labelZh: string, labelEn: string, value: string) {
    Row() {
      Text(this.t(labelZh, labelEn))
        .fontSize(this.fs(14))
        .fontColor(this.pal().text)
      Blank()
      Text(value)
        .fontSize(this.fs(13))
        .fontColor(this.pal().textSecondary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '60%' })
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .border({ width: { bottom: 1 }, color: this.pal().borderSoft })
  }

  @Builder
  ModelNumberField(labelZh: string, labelEn: string, value: string, kind: string) {
    Column() {
      Text(this.t(labelZh, labelEn))
        .fontSize(this.fs(12))
        .fontColor(this.pal().textSecondary)
        .width('100%')
      TextInput({ text: value, placeholder: '' })
        .type(kind === 'retryJitter' ? InputType.Normal : InputType.Number)
        .width('100%')
        .height(40)
        .margin({ top: 6 })
        .fontSize(this.fs(13))
        .fontColor(this.pal().text)
        .backgroundColor(this.pal().surfaceSoft)
        .borderRadius(12)
        .padding({ left: 10, right: 10 })
        .onChange((next: string) => {
          if (kind === 'retryMaxRetries') {
            this.modelRetryMaxRetries = next
          } else if (kind === 'retryInitialDelay') {
            this.modelRetryInitialDelay = next
          } else if (kind === 'retryMaxDelay') {
            this.modelRetryMaxDelay = next
          } else if (kind === 'retryJitter') {
            this.modelRetryJitter = next
          }
          this.modelRetryDirty = true
        })
    }
    .width('100%')
    .margin({ top: 10 })
  }

  @Builder
  ModelDraftRow(model: ModelEditDraft, index: number, context: string) {
    Row() {
      Column() {
        Text(model.name.length > 0 ? model.name : model.id)
          .fontSize(this.fs(14))
          .fontColor(this.pal().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.modelDraftSubtitle(model))
          .fontSize(this.fs(11))
          .fontColor(this.pal().textMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 3 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      this.AppIcon('chevron_right', 15, 'muted')
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 11, bottom: 11 })
    .border({ width: { bottom: 1 }, color: this.pal().borderSoft })
    .onClick(() => {
      this.openModelForm(context, index)
    })
  }

  private modelDraftSubtitle(model: ModelEditDraft): string {
    const bits: string[] = [model.id]
    if (model.contextWindow.length > 0) {
      bits.push('Ctx ' + model.contextWindow)
    }
    if (model.maxTokens.length > 0) {
      bits.push('Max ' + model.maxTokens)
    }
    if (model.inputImage) {
      bits.push(this.t('图片', 'Image'))
    }
    if (model.reasoningEnabled) {
      bits.push(this.t('推理', 'Reasoning'))
    }
    return bits.join(' · ')
  }

  @Builder
  ModelFormPage() {
    Column() {
      this.SettingsHeader('模型选项', 'Model options', this.modelFormContext === 'add' ? 'add' : 'provider')
      Scroll() {
        Column() {
          Column() {
            this.ModelLabeledInput('模型 ID', 'Model ID', this.modelFormId, 'modelId', true)
            this.ModelLabeledInput('显示名称', 'Display name', this.modelFormName, 'modelName', false)
            this.ModelLabeledInput('上下文窗口', 'Context window', this.modelFormContextWindow, 'contextWindow', false)
            this.ModelLabeledInput('最大输出 token', 'Max output tokens', this.modelFormMaxTokens, 'maxTokens', false)
            Row() {
              Text(this.t('输入类型', 'Input types'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .layoutWeight(1)
              Text('text')
                .fontSize(this.fs(13))
                .fontColor(this.modelFormInputText ? this.pal().accent : this.pal().textMuted)
                .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                .onClick(() => {
                  this.modelFormInputText = !this.modelFormInputText
                })
              Text('image')
                .fontSize(this.fs(13))
                .fontColor(this.modelFormInputImage ? this.pal().accent : this.pal().textMuted)
                .padding({ left: 8, right: 4, top: 6, bottom: 6 })
                .onClick(() => {
                  this.modelFormInputImage = !this.modelFormInputImage
                })
            }
            .width('100%')
            .margin({ top: 12 })
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .backgroundColor(this.pal().card)
          .borderRadius(20)
          .padding({ left: 14, right: 14, top: 6, bottom: 14 })

          if (this.currentModelProvider().adapter === 'pi-ai') {
            this.ModelSectionTitle('推理等级', 'Reasoning levels', 22)
            Column() {
              Row() {
                Text(this.t('为该模型启用推理等级', 'Enable reasoning levels for this model'))
                  .fontSize(this.fs(14))
                  .fontColor(this.pal().text)
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.modelFormReasoningEnabled })
                  .onChange((on: boolean) => {
                    this.modelFormReasoningEnabled = on
                    this.modelFormReasoningTouched = true
                  })
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .alignItems(VerticalAlign.Center)
              if (this.modelFormReasoningEnabled) {
                ForEach(this.modelReasoningLevels, (level: string) => {
                  this.ModelPickRow(level, this.modelFormHasReasoningLevel(level), 'reasoning:' + level)
                }, (level: string): string => level)
                Text(this.t('参数值', 'Parameter values'))
                  .fontSize(this.fs(12))
                  .fontColor(this.pal().textSecondary)
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 10, bottom: 4 })
                ForEach(this.modelFormReasoningRows, (rowModel: ModelReasoningEditRow) => {
                  Row() {
                    Text(rowModel.level)
                      .fontSize(this.fs(13))
                      .fontColor(this.pal().text)
                      .width(80)
                    TextInput({ text: rowModel.value, placeholder: this.t('留空则不发送', 'Leave empty to omit') })
                      .layoutWeight(1)
                      .height(36)
                      .fontSize(this.fs(13))
                      .fontColor(this.pal().text)
                      .placeholderColor(this.pal().textMuted)
                      .backgroundColor(this.pal().surfaceSoft)
                      .borderRadius(10)
                      .padding({ left: 8, right: 8 })
                      .onChange((next: string) => {
                        this.updateReasoningValue(rowModel.level, next)
                      })
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 4, bottom: 4 })
                  .alignItems(VerticalAlign.Center)
                }, (rowModel: ModelReasoningEditRow): string => rowModel.level)
              }
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .padding({ bottom: 10 })
          }
          if (this.modelFormError.length > 0) {
            this.ModelHint(this.modelFormError, this.modelFormError, 'danger')
          }
          if (this.modelFormContext === 'provider' && this.modelEditModels.length > 1 &&
            this.modelFormIndex >= 0) {
            Column() {
              Row() {
                Text(this.t('删除这个模型', 'Delete this model'))
                  .fontSize(this.fs(14))
                  .fontColor(this.pal().danger)
                Blank()
              }
              .width('100%')
              .padding({ left: 16, right: 12, top: 13, bottom: 13 })
              .onClick(() => {
                this.deleteModelDraft(this.modelFormIndex)
                this.settingsPage = 'modelProvider'
              })
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .margin({ top: 12 })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16, top: 4, bottom: 24 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      Row() {
        Text(this.t('保存', 'Save'))
          .fontSize(this.fs(15))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().onAccent)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.pal().accent)
          .borderRadius(14)
          .onClick(() => {
            this.saveModelForm()
          })
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .padding({ left: 16, right: 16, top: 8, bottom: 14 })
    }
    .width('100%')
    .height('100%')
  }

  private modelFormHasReasoningLevel(level: string): boolean {
    for (let i: number = 0; i < this.modelFormReasoningRows.length; i++) {
      if (this.modelFormReasoningRows[i].level === level) {
        return true
      }
    }
    return false
  }

  private updateReasoningValue(level: string, value: string): void {
    const rows: ModelReasoningEditRow[] = []
    for (let i: number = 0; i < this.modelFormReasoningRows.length; i++) {
      const current: ModelReasoningEditRow = this.modelFormReasoningRows[i]
      rows.push({ level: current.level, value: current.level === level ? value : current.value })
    }
    this.modelFormReasoningRows = rows
    this.modelFormReasoningTouched = true
  }

  @Builder
  ModelLabeledInput(labelZh: string, labelEn: string, value: string, kind: string, required: boolean) {
    Column() {
      Row() {
        Text(this.t(labelZh, labelEn))
          .fontSize(this.fs(12))
          .fontColor(this.pal().textSecondary)
        if (required) {
          Text(' *')
            .fontSize(this.fs(12))
            .fontColor(this.pal().danger)
        }
      }
      .width('100%')
      TextInput({ text: value, placeholder: '' })
        .width('100%')
        .height(40)
        .margin({ top: 5 })
        .fontSize(this.fs(13))
        .fontColor(this.pal().text)
        .backgroundColor(this.pal().surfaceSoft)
        .borderRadius(12)
        .padding({ left: 10, right: 10 })
        .onChange((next: string) => {
          if (kind === 'modelId') {
            this.modelFormId = next
          } else if (kind === 'modelName') {
            this.modelFormName = next
          } else if (kind === 'contextWindow') {
            this.modelFormContextWindow = next
          } else if (kind === 'maxTokens') {
            this.modelFormMaxTokens = next
          }
        })
    }
    .width('100%')
    .margin({ top: 8 })
  }

  @Builder
  ModelsAddPage() {
    Column() {
      this.SettingsHeader('添加提供商', 'Add provider', 'models')
      Scroll() {
        Column() {
          Row() {
            Text(this.t('第三方模型提供商', 'Third-party provider'))
              .fontSize(this.fs(13))
              .fontWeight(this.modelAddMode === 'third-party' ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.modelAddMode === 'third-party' ? this.pal().onAccent : this.pal().text)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .height(36)
              .backgroundColor(this.modelAddMode === 'third-party' ? this.pal().accent : '#00000000')
              .borderRadius(10)
              .onClick(() => {
                this.modelAddMode = 'third-party'
                this.modelAddError = ''
              })
            Text(this.t('自定义模型 API', 'Custom model API'))
              .fontSize(this.fs(13))
              .fontWeight(this.modelAddMode === 'custom' ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.modelAddMode === 'custom' ? this.pal().onAccent : this.pal().text)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .height(36)
              .backgroundColor(this.modelAddMode === 'custom' ? this.pal().accent : '#00000000')
              .borderRadius(10)
              .onClick(() => {
                this.modelAddMode = 'custom'
                this.modelAddError = ''
              })
          }
          .width('100%')
          .padding(4)
          .backgroundColor(this.pal().surfaceSoft)
          .borderRadius(12)
          .margin({ top: 4 })

          if (this.modelAddMode === 'third-party') {
            TextInput({ text: this.modelAddSearch, placeholder: this.t('搜索提供商', 'Search providers') })
              .id('model-add-search')
              .width('100%')
              .height(38)
              .margin({ top: 12 })
              .fontSize(this.fs(13))
              .fontColor(this.pal().text)
              .placeholderColor(this.pal().textMuted)
              .backgroundColor(this.pal().surfaceSoft)
              .borderRadius(12)
              .padding({ left: 10, right: 10 })
              .onChange((next: string) => {
                this.modelAddSearch = next
              })
            Column() {
              ForEach(this.filteredAvailableProviders(), (option: ModelProviderOption) => {
                Row() {
                  Text(option.displayName !== undefined && option.displayName.length > 0
                    ? option.displayName : (option.provider !== undefined ? option.provider : ''))
                    .fontSize(this.fs(14))
                    .fontColor(this.pal().text)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (this.modelAddSelectedProvider === option.provider) {
                    this.AppIcon('check', 16, 'accent')
                  }
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 11, bottom: 11 })
                .backgroundColor(this.modelAddSelectedProvider === option.provider
                  ? this.pal().accentSoft : '#00000000')
                .onClick(() => {
                  this.selectAvailableProvider(option.provider !== undefined ? option.provider : '')
                })
              }, (option: ModelProviderOption): string => option.provider !== undefined ? option.provider : '')
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .margin({ top: 12 })
            .constraintSize({ maxHeight: 300 })
            .clip(true)
            Row() {
              Text(this.t('读取可用模型', 'Fetch available models'))
                .fontSize(this.fs(13))
                .fontColor(this.modelDiscoveryLoading ? this.pal().textMuted : this.pal().accent)
                .layoutWeight(1)
              if (this.modelDiscoveryLoading) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(this.pal().accent)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .margin({ top: 12 })
            .onClick(() => {
              if (!this.modelDiscoveryLoading) {
                this.discoverModelCandidates()
              }
            })
          } else {
            Column() {
              Text(this.t('提供商 ID', 'Provider ID'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .width('100%')
              TextInput({ text: this.modelAddSelectedProvider, placeholder: 'my-gateway' })
                .id('model-add-provider')
                .width('100%')
                .height(40)
                .margin({ top: 5 })
                .fontSize(this.fs(13))
                .fontColor(this.pal().text)
                .placeholderColor(this.pal().textMuted)
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(12)
                .padding({ left: 10, right: 10 })
                .onChange((next: string) => {
                  this.modelAddSelectedProvider = next
                })
              Text(this.t('显示名称', 'Display name'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .width('100%')
                .margin({ top: 12 })
              TextInput({ text: this.modelAddDisplayName, placeholder: '' })
                .width('100%')
                .height(40)
                .margin({ top: 5 })
                .fontSize(this.fs(13))
                .fontColor(this.pal().text)
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(12)
                .padding({ left: 10, right: 10 })
                .onChange((next: string) => {
                  this.modelAddDisplayName = next
                })
              Text(this.t('基础地址', 'Base URL'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .width('100%')
                .margin({ top: 12 })
              TextInput({ text: this.modelAddBaseURL, placeholder: 'https://gateway.example/v1' })
                .id('model-add-base-url')
                .width('100%')
                .height(40)
                .margin({ top: 5 })
                .fontSize(this.fs(13))
                .fontColor(this.pal().text)
                .placeholderColor(this.pal().textMuted)
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(12)
                .padding({ left: 10, right: 10 })
                .onChange((next: string) => {
                  this.modelAddBaseURL = next
                })
              Text(this.t('API 协议', 'API protocol'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .width('100%')
                .margin({ top: 12 })
              Column() {
                ForEach(this.modelProtocols, (protocol: string) => {
                  this.ModelPickRow(protocol, this.modelAddApi === protocol, 'protocolAdd:' + protocol)
                }, (protocol: string): string => protocol)
              }
              .width('100%')
              .margin({ top: 6 })
              .backgroundColor(this.pal().surfaceSoft)
              .borderRadius(12)
              Text(this.t('API 密钥', 'API key'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .width('100%')
                .margin({ top: 12 })
              TextInput({ text: this.modelAddKey, placeholder: this.t('可留空稍后再填', 'Can be left empty for now') })
                .id('model-add-key')
                .type(this.modelAddKeyVisible ? InputType.Normal : InputType.Password)
                .width('100%')
                .height(40)
                .margin({ top: 5 })
                .fontSize(this.fs(13))
                .fontColor(this.pal().text)
                .placeholderColor(this.pal().textMuted)
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(12)
                .padding({ left: 10, right: 10 })
                .onChange((next: string) => {
                  this.modelAddKey = next
                })
              Text(this.modelAddKeyVisible ? this.t('隐藏密钥', 'Hide key') : this.t('显示密钥', 'Show key'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .padding({ top: 6, bottom: 2 })
                .onClick(() => {
                  this.modelAddKeyVisible = !this.modelAddKeyVisible
                })
              this.ModelHint('密钥只在加密通道中发送到电脑，不会保存在手机上。',
                'The key travels only over the encrypted channel and is never stored on this device.', 'muted')
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .padding({ left: 14, right: 14, top: 12, bottom: 14 })
            .margin({ top: 12 })
            Row() {
              Text(this.t('读取可用模型', 'Fetch available models'))
                .fontSize(this.fs(13))
                .fontColor(this.modelDiscoveryLoading ? this.pal().textMuted : this.pal().accent)
                .layoutWeight(1)
              if (this.modelDiscoveryLoading) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(this.pal().accent)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .margin({ top: 12 })
            .onClick(() => {
              if (!this.modelDiscoveryLoading) {
                this.discoverModelCandidates()
              }
            })
          }

          if (this.modelDiscoveryModels.length > 0) {
            this.ModelSectionTitle('可用模型', 'Available models', 22)
            Column() {
              ForEach(this.modelDiscoveryModels, (model: ModelDiscoveredModel) => {
                Row() {
                  Text(model.id !== undefined ? model.id : '')
                    .fontSize(this.fs(13))
                    .fontColor(this.pal().text)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (model.id !== undefined && this.modelDiscoverySelected.indexOf(model.id) >= 0) {
                    this.AppIcon('check', 16, 'accent')
                  }
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 9, bottom: 9 })
                .onClick(() => {
                  if (model.id !== undefined) {
                    this.toggleDiscoveryModel(model.id)
                  }
                })
              }, (model: ModelDiscoveredModel): string => model.id !== undefined ? model.id : '')
              Row() {
                Text(this.t('使用所选模型', 'Use selected models'))
                  .fontSize(this.fs(13))
                  .fontColor(this.pal().accent)
                Blank()
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .border({ width: { top: 1 }, color: this.pal().borderSoft })
              .onClick(() => {
                this.adoptDiscoveredModels()
              })
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
            .constraintSize({ maxHeight: 320 })
            .clip(true)
          }

          if (this.modelAddModels.length > 0) {
            this.ModelSectionTitle('已选模型', 'Selected models', 22)
            Column() {
              ForEach(this.modelAddModels, (model: ModelEditDraft, index: number) => {
                this.ModelDraftRow(model, index, 'add')
              }, (model: ModelEditDraft, index: number): string =>
                (model.originalId.length > 0 ? model.originalId : model.id) + ':add:' + index.toString())
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)
          }
          if (this.modelAddError.length > 0) {
            this.ModelHint(this.modelAddError, this.modelAddError, 'danger')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16, top: 4, bottom: 24 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      Row() {
        Text(this.modelsBusy ? this.t('保存中…', 'Saving…') : this.t('创建提供商', 'Create provider'))
          .fontSize(this.fs(15))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.modelsBusy ? this.pal().textMuted : this.pal().onAccent)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.modelsBusy ? this.pal().switchOff : this.pal().accent)
          .borderRadius(14)
          .onClick(() => {
            if (!this.modelsBusy) {
              this.saveNewProvider()
            }
          })
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .padding({ left: 16, right: 16, top: 8, bottom: 14 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ModelsAuxPage() {
    Column() {
      this.SettingsHeader('辅助模型', 'Auxiliary model', 'models')
      Scroll() {
        Column() {
          Column() {
            this.ModelPickRow(this.t('自动选择', 'Automatic'),
              typeof this.modelAuxiliary.value === 'string' || this.modelAuxiliary.value === undefined,
              'aux:automatic')
          }
          .width('100%')
          .backgroundColor(this.pal().card)
          .borderRadius(20)
          .margin({ top: 4 })
          this.ModelHint('自动会跟随主模型，并在不可用时选择可用模型。',
            'Automatic follows the primary model and falls back when it is unavailable.', 'muted')

          ForEach(this.modelCatalog.groups !== undefined ? this.modelCatalog.groups as ModelProviderGroup[] : [],
            (group: ModelProviderGroup) => {
              this.ModelSectionTitle(group.name, group.name, 22)
              Column() {
                ForEach(group.models !== undefined ? group.models as ModelCatalogModel[] : [],
                  (model: ModelCatalogModel) => {
                    Row() {
                      Text(model.name)
                        .fontSize(this.fs(14))
                        .fontColor(this.pal().text)
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (this.auxSelectionIs(group.id, model.id)) {
                        this.AppIcon('check', 16, 'accent')
                      }
                    }
                    .width('100%')
                    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
                    .backgroundColor(this.auxSelectionIs(group.id, model.id)
                      ? this.pal().accentSoft : '#00000000')
                    .onClick(() => {
                      this.saveAuxiliary({ provider: group.id, model: model.id })
                    })
                  }, (model: ModelCatalogModel): string => group.id + ':' + model.id)
              }
              .width('100%')
              .backgroundColor(this.pal().card)
              .borderRadius(20)
            }, (group: ModelProviderGroup): string => group.id)
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16, top: 4, bottom: 24 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
  }

  private auxSelectionIs(provider: string, model: string): boolean {
    const value: string | ModelSelection | undefined = this.modelAuxiliary.value
    if (value === undefined || typeof value === 'string') {
      return false
    }
    const selection: ModelSelection = value as ModelSelection
    return selection.provider === provider && selection.model === model
  }

  private deviceCountLabel(): string {
    if (this.devicesLoading) {
      return this.t('读取中…', 'Loading…')
    }
    const count: number = this.devices.length
    const language: string = this.resolvedLanguage()
    if (language === 'en') {
      return count + (count === 1 ? ' device' : ' devices')
    }
    if (language === 'ja') {
      return count + ' 台のデバイス'
    }
    if (language === 'es' || language === 'pt') {
      return count + (count === 1 ? ' dispositivo' : ' dispositivos')
    }
    if (language === 'fr') {
      return count + (count === 1 ? ' appareil' : ' appareils')
    }
    if (language === 'de') {
      return count + (count === 1 ? ' Gerät' : ' Geräte')
    }
    if (language === 'ru') {
      const lastTwo: number = count % 100
      const last: number = count % 10
      if (last === 1 && lastTwo !== 11) {
        return count + ' устройство'
      }
      if (last >= 2 && last <= 4 && (lastTwo < 12 || lastTwo > 14)) {
        return count + ' устройства'
      }
      return count + ' устройств'
    }
    return count + ' 台设备'
  }

  private deviceMeta(device: DeviceInfo): string {
    const bits: string[] = []
    if (device.platform && device.platform.length > 0) {
      bits.push(device.platformVersion ? device.platform + ' ' + device.platformVersion : device.platform)
    }
    if (device.lastSeenAt && device.lastSeenAt > 0) {
      bits.push(this.t('最近在线：', 'Last seen: ') + this.relativeTime(device.lastSeenAt))
    }
    return bits.join(' · ')
  }

  private deviceDisplayName(name: string): string {
    if (name === 'HarmonyOS 设备' || name === 'HarmonyOS device') {
      return this.t('HarmonyOS 设备', 'HarmonyOS device')
    }
    return name
  }

  @Builder
  SettingsMain() {
    Column() {
      this.SettingsHeader('设置', 'Settings', 'close')
      Scroll() {
        Column() {
          Column() {
            Text(this.t('多设备管理', 'Devices'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 8, bottom: 8 })
            Column() {
              this.SettingRow('devices', '已配对设备', 'Paired devices', 'devices', true, false)
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            Text(this.t('对话', 'Conversation'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
              this.SettingRow('view_options', '新对话默认', 'New chat defaults', 'defaults', true, false)
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            Text(this.t('模型', 'Models'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
            this.SettingRow('think', '模型', 'Models', 'models', true, false)
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            Text(this.t('应用', 'App'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
              this.SettingRow('language', '语言', 'Language', 'language', false, false)
              this.SettingRow('sun', '外观', 'Appearance', 'appearance', false, false)
              this.SettingRow('workspace', '应用图标', 'App icon', 'launcherIcon', false, false)
              this.SettingRow('font', '字体大小', 'Font size', 'font', true, false)
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            if (this.languageUnsupported()) {
              Text(this.t('DSH 选择的语言在鸿蒙端暂未翻译，当前界面回退 English。',
                'The DSH language is not translated in this App yet; showing English.'))
                .width('100%')
                .fontSize(this.fs(12))
                .lineHeight(this.fs(18))
                .fontColor(this.pal().warning)
                .padding({ left: 14, right: 14, top: 6 })
            }
            if (this.preferencesError.length > 0) {
              Text(this.preferencesError)
                .width('100%')
                .fontSize(this.fs(12))
                .lineHeight(this.fs(18))
                .fontColor(this.pal().danger)
                .padding({ left: 14, right: 14, top: 6 })
            }

            Text(this.t('插件', 'Plugins'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
              this.SettingRow('tool', '插件管理', 'Plugin manager', 'plugins', true, false)
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            Text(this.t('关于', 'About'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
              this.SettingRow('help', '帮助与引导', 'Help & guide', 'help', false, false)
              this.SettingRow('info', '版本', 'Version', 'version', true, false)
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            Text('DSH Harmony Assistant')
              .fontSize(this.fs(11))
              .fontColor(this.pal().textMuted)
              .margin({ top: 18, bottom: 28 })
          }
          .width('100%')
          .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 16, right: 16, top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  IconChoice(style: string, icon: Resource, prefix: string, titleZh: string, titleEn: string,
    descZh: string, descEn: string) {
    Row() {
      Image(icon)
        .width(84)
        .height(84)
        .borderRadius(20)
        .objectFit(ImageFit.Contain)
      Column() {
        Text(prefix + ' · ' + this.t(titleZh, titleEn))
          .fontSize(this.fs(16))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .width('100%')
        Text(this.t(descZh, descEn))
          .fontSize(this.fs(12))
          .lineHeight(this.fs(18))
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .margin({ top: 5 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 14 })
      if (style === this.launcherIconStyle) {
        this.AppIcon('check_circle', 21, 'accent')
      } else {
        this.AppIcon('circle', 21, 'muted')
      }
    }
    .id('icon-choice-' + style)
    .width('100%')
    .padding(14)
    .backgroundColor(this.pal().card)
    .borderRadius(20)
    .border({
      width: style === this.launcherIconStyle ? 2 : 1,
      color: style === this.launcherIconStyle ? this.pal().accent : this.pal().borderSoft
    })
    .margin({ bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .enabled(!this.launcherIconBusy)
    .opacity(this.launcherIconBusy ? 0.65 : 1)
    .onClick(() => {
      this.selectLauncherIcon(style)
    })
  }

  @Builder
  IconPage() {
    Column() {
      this.SettingsHeader('应用图标', 'App icon', 'back')
      Scroll() {
        Column() {
          Text(this.t('应用图标由 DSHA-Image 提供，可选择 Light 或 Dark。',
            'The app icon comes from DSHA-Image. Choose Light or Dark.'))
            .fontSize(this.fs(13))
            .lineHeight(this.fs(20))
            .fontColor(this.pal().textSecondary)
            .width('100%')
            .margin({ top: 4, bottom: 14 })
          this.IconChoice('light', $r('app.media.app_icon_light'), 'Light', '雾蓝柔光', 'Mist blue',
            '明亮柔和的浅蓝鲸鱼。', 'A bright, soft light-blue whale.')
          this.IconChoice('dark', $r('app.media.app_icon_dark'), 'Dark', '深海夜光', 'Deep sea',
            '深海底色中亮起的冰蓝鲸鱼。', 'An icy-blue whale glowing against the deep sea.')
          if (this.launcherIconBusy) {
            Row() {
              LoadingProgress()
                .width(20)
                .height(20)
                .color(this.pal().accent)
              Text(this.t('正在更换图标…', 'Changing the icon…'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .margin({ left: 8 })
            }
            .width('100%')
            .padding({ top: 4, bottom: 8 })
          }
          if (this.launcherIconError.length > 0) {
            Text(this.launcherIconError)
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().danger)
              .width('100%')
              .padding({ top: 4, bottom: 8 })
          }
          Text(this.t('选择后，桌面和应用列表中的图标会随之切换；如果系统不支持备用图标，会保留当前图标。',
            'The launcher and app-list icon will switch after you choose. If alternate icons are not supported, the current icon is kept.'))
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().textMuted)
            .width('100%')
            .padding({ left: 2, right: 2, top: 4 })
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 20, right: 20, top: 6, bottom: 28 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  DevicesPage() {
    Column() {
      this.SettingsHeader('多设备管理', 'Devices', 'back')
      Scroll() {
        Column() {
          Column() {
            Row() {
              Text(this.t('已配对设备', 'Paired devices'))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textMuted)
              Blank()
              if (this.devicesLoading) {
                LoadingProgress()
                  .width(18)
                  .height(18)
                  .color(this.pal().accent)
              } else {
                Row() {
                  this.AppIcon('refresh', 15, 'accent')
                  Text(this.t('刷新', 'Refresh'))
                    .fontSize(this.fs(12))
                    .fontColor(this.pal().accent)
                    .margin({ left: 4 })
                }
                .padding({ left: 8, top: 4, bottom: 4 })
                .onClick(() => {
                  this.refreshDevices()
                })
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 2, bottom: 7 })

            if (this.devicesError.length > 0) {
              Text(this.devicesError)
                .fontSize(this.fs(12))
                .fontColor(this.pal().danger)
                .width('100%')
                .padding({ left: 16, right: 16, top: 4, bottom: 8 })
            }

            Column() {
              if (this.devices.length === 0) {
                Text(this.t('暂时没有设备信息', 'No device information yet'))
                  .fontSize(this.fs(13))
                  .fontColor(this.pal().textSecondary)
                  .padding(18)
              } else {
                ForEach(this.devices, (device: DeviceInfo, index: number) => {
                  Row() {
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('devices', 19, 'accent')
                    }
                    .width(38)
                    .height(38)
                    .backgroundColor(this.pal().accentSoft)
                    .borderRadius(19)
                    .margin({ right: 11 })

                    Column() {
                      Row() {
                        Text(this.deviceDisplayName(device.name && device.name.length > 0 ? device.name : 'DSH'))
                          .fontSize(this.fs(15))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.pal().text)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .layoutWeight(1)
                        if (device.id === this.currentDeviceId) {
                          Text(this.t('此设备', 'This device'))
                            .fontSize(this.fs(10))
                            .fontColor(this.pal().accent)
                            .backgroundColor(this.pal().accentSoft)
                            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                            .borderRadius(7)
                            .margin({ left: 8 })
                        }
                      }
                      .width('100%')
                      Text(this.deviceMeta(device))
                        .fontSize(this.fs(11))
                        .fontColor(this.pal().textMuted)
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .margin({ top: 3 })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    if (device.id !== this.currentDeviceId) {
                      Stack({ alignContent: Alignment.Center }) {
                        this.AppIcon('close', 15, 'danger')
                      }
                      .width(34)
                      .height(34)
                      .borderRadius(17)
                      .backgroundColor(this.pal().surfaceSoft)
                      .margin({ left: 8 })
                      .onClick(() => {
                        this.askRevokeDevice(device)
                      })
                    }
                  }
                  .width('100%')
                  .padding({ left: 16, right: 14, top: 12, bottom: 12 })
                  .border({ width: { bottom: index === this.devices.length - 1 ? 0 : 1 }, color: this.pal().borderSoft })
                }, (device: DeviceInfo) => device.id ? device.id : device.name)
              }
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            Text(this.t('连接', 'Connection'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
              this.SettingRow('refresh', '刷新连接', 'Refresh connection', 'refresh', false, false)
              this.SettingRow('power', '断开并重新配对', 'Disconnect & pair again', 'disconnect', true, true)
            }
            .width('100%')
            .backgroundColor(this.pal().card)
            .borderRadius(20)

            Text('DSH Harmony Assistant')
              .fontSize(this.fs(11))
              .fontColor(this.pal().textMuted)
              .margin({ top: 18, bottom: 28 })
          }
          .width('100%')
          .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 16, right: 16, top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  HelpSection(titleZh: string, titleEn: string, bodyZh: string, bodyEn: string) {
    Column() {
      Text(this.t(titleZh, titleEn))
        .fontSize(this.fs(15))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.pal().text)
        .width('100%')
      Text(this.t(bodyZh, bodyEn))
        .fontSize(this.fs(13))
        .lineHeight(this.fs(21))
        .fontColor(this.pal().textSecondary)
        .width('100%')
        .margin({ top: 6 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.pal().card)
    .borderRadius(20)
    .margin({ bottom: 12 })
  }

  @Builder
  HelpPage() {
    Column() {
      this.SettingsHeader('帮助与引导', 'Help & guide', 'back')
      Scroll() {
        Column() {
          this.HelpSection(
            '对话与视图',
            'Conversations & views',
            '用视图选项选择分组、排序或筛选。点击搜索图标查找会话；手动排序时，长按对话并拖动；多选后可置顶或归档。已归档对话在此只读，取消归档后才能重新打开。',
            'Use View options to group, sort, or filter. Tap Search to find conversations. In Manual order, touch and hold a conversation and drag to move it. Multi-select lets you pin or archive conversations. Archived conversations are read-only here until unarchived.')
          this.HelpSection(
            'DSH 与本机',
            'DSH & this device',
            '语言和外观跟随 DSH；字体大小仅保存在本机。回答由电脑上的 DSH 生成，请核对重要信息。',
            'Language and appearance follow DSH. Font size stays on this device. Answers are generated by DSH on your computer — verify important information.')
          this.HelpSection(
            '添加设备',
            'Add a device',
            '在电脑上打开网关页面，再在另一台设备输入页面上的地址和配对码。每台设备使用独立令牌，可在此单独移除。',
            'Open the gateway page on your computer, then enter its address and pairing code on the other device. Each device gets its own token and can be removed here independently.')
        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16, top: 8, bottom: 28 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().settingsBg)
  }

  @Builder
  RevokeDeviceDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.showRevokeConfirm = false
        })
      Column() {
        Text(this.t('移除这台设备？', 'Remove this device?'))
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .margin({ top: 22 })
        Text(this.t('“', '“') + this.pendingRevokeName + this.t('” 将立即失去对这台电脑的访问，需要重新配对才能使用。',
          '” will immediately lose access to this computer and must be paired again.'))
          .fontSize(this.fs(13))
          .lineHeight(this.fs(20))
          .fontColor(this.pal().textSecondary)
          .textAlign(TextAlign.Center)
          .padding({ left: 20, right: 20, top: 10, bottom: 18 })
        Row() {
          Text(this.t('取消', 'Cancel'))
            .fontSize(this.fs(15))
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .onClick(() => {
              this.showRevokeConfirm = false
            })
          Column()
            .width(1)
            .height(42)
            .backgroundColor(this.pal().borderSoft)
          Text(this.t('移除', 'Remove'))
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().danger)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .onClick(() => {
              this.confirmRevokeDevice()
            })
        }
        .width('100%')
        .height(52)
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
      }
      .width('86%')
      .constraintSize({ maxWidth: 360 })
      .backgroundColor(this.pal().card)
      .borderRadius(24)
      .shadow({ radius: 30, color: this.pal().shadow, offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  RenameDialog() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.closeRenameDialog()
        })
      Column() {
        Text(this.renameKind === 'session'
          ? this.t('重命名对话', 'Rename conversation')
          : this.t('重命名工作区', 'Rename workspace'))
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .margin({ top: 22 })
        TextInput({ text: this.renameDraft, placeholder: this.t('输入标题', 'Enter a title') })
          .id('rename-input')
          .width('100%')
          .height(46)
          .margin({ top: 14 })
          .fontSize(this.fs(15))
          .fontColor(this.pal().text)
          .placeholderColor(this.pal().textMuted)
          .backgroundColor(this.pal().surfaceSoft)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .enterKeyType(EnterKeyType.Done)
          .onChange((value: string) => {
            this.renameDraft = value
            this.renameError = ''
          })
          .onSubmit(() => {
            this.saveRename()
          })
        if (this.renameError.length > 0) {
          Text(this.renameError)
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().danger)
            .width('100%')
            .margin({ top: 8 })
        }
        Row() {
          Text(this.t('取消', 'Cancel'))
            .fontSize(this.fs(15))
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.closeRenameDialog()
            })
          Column()
            .width(1)
            .height(42)
            .backgroundColor(this.pal().borderSoft)
          Text(this.renameBusy ? this.t('保存中…', 'Saving…') : this.t('保存', 'Save'))
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.renameBusy ? this.pal().textMuted : this.pal().accent)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.saveRename()
            })
        }
        .width('100%')
        .height(52)
        .margin({ top: 16 })
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
      }
      .width('88%')
      .constraintSize({ maxWidth: 400 })
      .margin({ top: 72 })
      .padding({ left: 20, right: 20, top: 0, bottom: 0 })
      .backgroundColor(this.pal().card)
      .borderRadius(24)
      .shadow({ radius: 30, color: this.pal().shadow, offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ActionConfirmDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.closeConfirmDialog()
        })
      Column() {
        Text(this.confirmTitle())
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .margin({ top: 22 })
        Text(this.confirmMessage())
          .fontSize(this.fs(13))
          .lineHeight(this.fs(20))
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .textAlign(TextAlign.Start)
          .margin({ top: 10 })
        if (this.confirmError.length > 0) {
          Text(this.confirmError)
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().danger)
            .width('100%')
            .margin({ top: 8 })
        }
        Row() {
          Text(this.t('取消', 'Cancel'))
            .fontSize(this.fs(15))
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.closeConfirmDialog()
            })
          Column()
            .width(1)
            .height(42)
            .backgroundColor(this.pal().borderSoft)
          Text(this.confirmBusy ? this.t('处理中…', 'Working…') : this.confirmActionLabel())
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.confirmIsDestructive() ? this.pal().danger : this.pal().accent)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.saveConfirmedAction()
            })
        }
        .width('100%')
        .height(52)
        .margin({ top: 18 })
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
      }
      .width('86%')
      .constraintSize({ maxWidth: 380 })
      .padding({ left: 22, right: 22, top: 0, bottom: 0 })
      .backgroundColor(this.pal().card)
      .borderRadius(24)
      .shadow({ radius: 30, color: this.pal().shadow, offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  AddWorkspaceDialog() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.closeAddWorkspaceDialog()
        })
      Column() {
        Text(this.t('添加工作区', 'Add workspace'))
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .margin({ top: 20 })
        Row() {
          TextInput({
            text: this.workspacePathDraft,
            placeholder: this.t('电脑上的目录路径', 'Directory path on your computer')
          })
            .id('workspace-path-input')
            .layoutWeight(1)
            .height(46)
            .fontSize(this.fs(15))
            .fontColor(this.pal().text)
            .placeholderColor(this.pal().textMuted)
            .backgroundColor(this.pal().surfaceSoft)
            .borderRadius(12)
            .padding({ left: 12, right: 12 })
            .enterKeyType(EnterKeyType.Next)
            .onChange((value: string) => {
              this.workspacePathDraft = value
              this.workspaceAddError = ''
            })
            .onSubmit(() => {
              try {
                this.getUIContext().getFocusController().requestFocus('workspace-title-input')
              } catch (e) {
              }
            })
          Text(this.t('浏览', 'Browse'))
            .fontSize(this.fs(14))
            .fontColor(this.pal().accent)
            .padding({ left: 12, right: 4, top: 10, bottom: 10 })
            .onClick(() => {
              this.openFolderBrowser('add', this.workspacePathDraft)
            })
        }
        .width('100%')
        .margin({ top: 14 })
        .alignItems(VerticalAlign.Center)
        TextInput({
          text: this.workspaceTitleDraft,
          placeholder: this.t('标题（可选）', 'Title (optional)')
        })
          .id('workspace-title-input')
          .width('100%')
          .height(46)
          .margin({ top: 8 })
          .fontSize(this.fs(15))
          .fontColor(this.pal().text)
          .placeholderColor(this.pal().textMuted)
          .backgroundColor(this.pal().surfaceSoft)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .enterKeyType(EnterKeyType.Done)
          .onChange((value: string) => {
            this.workspaceTitleDraft = value
            this.workspaceAddError = ''
          })
          .onSubmit(() => {
            this.submitAddWorkspace()
          })
        Text(this.t('目录需要先在电脑上存在；标题留空时使用文件夹名。',
          'The directory must already exist on your computer. Leave the title blank to use the folder name.'))
          .fontSize(this.fs(11))
          .lineHeight(this.fs(17))
          .fontColor(this.pal().textMuted)
          .width('100%')
          .margin({ top: 8 })
        if (this.workspaceAddError.length > 0) {
          Text(this.workspaceAddError)
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().danger)
            .width('100%')
            .margin({ top: 8 })
        }
        Row() {
          Text(this.t('取消', 'Cancel'))
            .fontSize(this.fs(15))
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.closeAddWorkspaceDialog()
            })
          Column()
            .width(1)
            .height(42)
            .backgroundColor(this.pal().borderSoft)
          Text(this.workspaceAddBusy ? this.t('添加中…', 'Adding…') : this.t('添加', 'Add'))
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.workspaceAddBusy ? this.pal().textMuted : this.pal().accent)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.submitAddWorkspace()
            })
        }
        .width('100%')
        .height(52)
        .margin({ top: 14 })
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
      }
      .width('90%')
      .constraintSize({ maxWidth: 430 })
      .margin({ top: 30 })
      .padding({ left: 20, right: 20, top: 0, bottom: 0 })
      .backgroundColor(this.pal().card)
      .borderRadius(24)
      .shadow({ radius: 30, color: this.pal().shadow, offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  EditWorkspaceDialog() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.closeWorkspaceEditor()
        })
      Column() {
        Text(this.t('编辑工作区', 'Edit workspace'))
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .margin({ top: 20 })
        TextInput({
          text: this.editingWorkspaceTitleDraft,
          placeholder: this.t('输入工作区名称', 'Enter a workspace name')
        })
          .id('workspace-edit-title')
          .width('100%')
          .height(46)
          .fontSize(this.fs(15))
          .fontColor(this.pal().text)
          .placeholderColor(this.pal().textMuted)
          .backgroundColor('#00000000')
          .border({ width: 1, color: this.pal().borderSoft })
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .margin({ top: 14 })
          .onChange((value: string) => {
            this.editingWorkspaceTitleDraft = value
            this.editingWorkspaceError = ''
          })
        Row() {
          Text(this.t('文件夹', 'Folders'))
            .fontSize(this.fs(12))
            .fontColor(this.pal().textMuted)
          Blank()
          Text(this.t('第一个文件夹是主文件夹', 'The first folder is the main folder'))
            .fontSize(this.fs(10))
            .fontColor(this.pal().textMuted)
        }
        .width('100%')
        .margin({ top: 14, bottom: 6 })
        Column() {
          List() {
            ForEach(this.editingWorkspacePaths, (pathValue: string, index: number) => {
              ListItem() {
                Row() {
                  this.AppIcon('folder', 18, 'primary')
                  Text(pathValue)
                    .fontSize(this.fs(13))
                    .fontColor(this.pal().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                    .margin({ left: 8 })
                  if (index === 0) {
                    Text(this.t('主文件夹', 'Main'))
                      .fontSize(this.fs(10))
                      .fontColor(this.pal().accent)
                      .backgroundColor(this.pal().accentSoft)
                      .borderRadius(8)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .margin({ left: 6 })
                  }
                  if (!(this.editingWorkspaceIsDefault && index === 0)) {
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('close', 14, 'muted')
                    }
                    .width(30)
                    .height(30)
                    .margin({ left: 4 })
                    .accessibilityText(this.t('移除', 'Remove'))
                    .onClick(() => {
                      this.removeEditingWorkspacePath(index)
                    })
                  }
                }
                .width('100%')
                .height(46)
                .padding({ left: 12, right: 8 })
                .alignItems(VerticalAlign.Center)
                .border({ width: { bottom: 1 }, color: this.pal().borderSoft })
              }
            }, (pathValue: string, index: number): string => pathValue + ':' + index)
              .onMove((from: number, to: number): void => {
                this.moveEditingWorkspacePath(from, to)
              })
            ListItem() {
              Row() {
                this.AppIcon('plus', 16, 'accent')
                Text(this.t('添加文件夹', 'Add folder'))
                  .fontSize(this.fs(13))
                  .fontColor(this.pal().accent)
                  .margin({ left: 8 })
              }
              .width('100%')
              .height(46)
              .padding({ left: 12, right: 8 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.openFolderBrowser('edit', '')
              })
            }
          }
          .width('100%')
          .constraintSize({ maxHeight: 240 })
          .scrollBar(BarState.Off)
        }
        .width('100%')
        .border({ width: 1, color: this.pal().borderSoft })
        .borderRadius(14)
        .clip(true)
        .margin({ top: 2 })
        if (this.editingWorkspaceIsDefault) {
          Text(this.t('默认移动对话工作区的主文件夹固定，不能设为其他文件夹。',
            'The main folder of the default mobile workspace is fixed and cannot be changed.'))
            .fontSize(this.fs(11))
            .lineHeight(this.fs(17))
            .fontColor(this.pal().textMuted)
            .width('100%')
            .margin({ top: 8 })
        }
        if (this.editingWorkspaceError.length > 0) {
          Text(this.editingWorkspaceError)
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().danger)
            .width('100%')
            .margin({ top: 8 })
        }
        Row() {
          Text(this.t('取消', 'Cancel'))
            .fontSize(this.fs(15))
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.closeWorkspaceEditor()
            })
          Column()
            .width(1)
            .height(42)
            .backgroundColor(this.pal().borderSoft)
          Text(this.editingWorkspaceBusy ? this.t('保存中…', 'Saving…') : this.t('保存', 'Save'))
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.editingWorkspaceBusy ? this.pal().textMuted : this.pal().accent)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.submitWorkspaceEdit()
            })
        }
        .width('100%')
        .height(52)
        .margin({ top: 14 })
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
      }
      .width('90%')
      .constraintSize({ maxWidth: 540 })
      .margin({ top: 24 })
      .padding({ left: 20, right: 20, top: 0, bottom: 0 })
      .backgroundColor(this.pal().card)
      .borderRadius(24)
      .shadow({ radius: 30, color: this.pal().shadow, offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  FolderBrowserDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.closeFolderBrowser()
        })
      Column() {
        Row() {
          Text(this.t('选择文件夹', 'Choose folder'))
            .fontSize(this.fs(18))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal().text)
            .layoutWeight(1)
          Stack({ alignContent: Alignment.Center }) {
            this.AppIcon('close', 17, 'secondary')
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .accessibilityText(this.t('关闭', 'Close'))
          .onClick(() => {
            this.closeFolderBrowser()
          })
        }
        .width('100%')
        .height(54)
        .alignItems(VerticalAlign.Center)
        if (this.folderBrowserEditingPath) {
          Row() {
            TextInput({
              text: this.folderBrowserPathDraft,
              placeholder: this.t('电脑上的目录路径', 'Directory path on your computer')
            })
              .id('folder-browser-path-input')
              .layoutWeight(1)
              .height(40)
              .fontSize(this.fs(13))
              .fontColor(this.pal().text)
              .placeholderColor(this.pal().textMuted)
              .backgroundColor(this.pal().surfaceSoft)
              .borderRadius(10)
              .padding({ left: 10, right: 10 })
              .enterKeyType(EnterKeyType.Go)
              .onChange((value: string) => {
                this.folderBrowserPathDraft = value
                this.folderBrowserError = ''
              })
              .onSubmit(() => {
                this.submitFolderBrowserPath()
              })
            Text(this.t('前往', 'Go'))
              .fontSize(this.fs(13))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal().accent)
              .padding({ left: 10, right: 6, top: 8, bottom: 8 })
              .onClick(() => {
                this.submitFolderBrowserPath()
              })
            Stack({ alignContent: Alignment.Center }) {
              this.AppIcon('close', 14, 'muted')
            }
            .width(32)
            .height(32)
            .onClick(() => {
              this.cancelFolderBrowserPathEdit()
            })
          }
          .width('100%')
          .padding({ left: 2, right: 2, top: 4, bottom: 8 })
          .alignItems(VerticalAlign.Center)
        } else {
          Row() {
            this.AppIcon('folder', 15, 'muted')
            Text(this.folderBrowserPath.length > 0 ? this.folderBrowserPath :
              this.t('主目录', 'Home'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textSecondary)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .margin({ left: 6 })
            this.AppIcon('edit', 14, 'muted')
          }
          .width('100%')
          .padding({ left: 2, right: 2, top: 6, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .enabled(!this.folderBrowserLoading)
          .id('folder-browser-path-display')
          .onClick(() => {
            this.beginFolderBrowserPathEdit()
          })
        }
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.folderBrowserRoots, (root: DirectoryRoot) => {
              Text(this.folderBrowserRootLabel(root))
                .fontSize(this.fs(12))
                .fontColor(this.pal().textSecondary)
                .padding({ left: 11, right: 11, top: 6, bottom: 6 })
                .backgroundColor(this.pal().surfaceSoft)
                .borderRadius(14)
                .onClick(() => {
                  this.loadFolderDirectory(root.path)
                })
            }, (root: DirectoryRoot): string => root.kind + ':' + root.path)
          }
          .padding({ left: 1, right: 1 })
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .margin({ bottom: 4 })
        Row() {
          Row() {
            this.AppIcon('chevron_left', 15, 'primary')
            Text(this.t('上一级', 'Up'))
              .fontSize(this.fs(13))
              .fontColor(this.pal().text)
              .margin({ left: 2 })
          }
          .padding({ left: 4, right: 10, top: 6, bottom: 6 })
          .enabled(this.folderBrowserParent.length > 0 && !this.folderBrowserLoading)
          .opacity(this.folderBrowserParent.length > 0 && !this.folderBrowserLoading ? 1 : 0.4)
          .onClick(() => {
            if (this.folderBrowserParent.length > 0 && !this.folderBrowserLoading) {
              this.loadFolderDirectory(this.folderBrowserParent)
            }
          })
          Blank()
          Text(this.t('仅显示文件夹', 'Folders only'))
            .fontSize(this.fs(11))
            .fontColor(this.pal().textMuted)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 2, bottom: 2 })
        if (this.folderBrowserError.length > 0) {
          Row() {
            Text(this.folderBrowserError)
              .fontSize(this.fs(12))
              .lineHeight(this.fs(18))
              .fontColor(this.pal().danger)
              .layoutWeight(1)
            if (this.folderBrowserEntries.length === 0) {
              Text(this.t('主目录', 'Home'))
                .fontSize(this.fs(13))
                .fontColor(this.pal().accent)
                .padding({ left: 10, right: 4, top: 6, bottom: 6 })
                .onClick(() => {
                  this.loadFolderDirectory('')
                })
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
        }
        if (this.folderBrowserLoading) {
          Column() {
            LoadingProgress()
              .width(28)
              .height(28)
              .color(this.pal().accent)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else if (this.folderBrowserEntries.length === 0) {
          Column() {
            Text(this.t('这里没有子文件夹', 'No subfolders here'))
              .fontSize(this.fs(13))
              .fontColor(this.pal().textSecondary)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
          List() {
            ForEach(this.folderBrowserEntries, (entry: DirectoryEntry) => {
              ListItem() {
                Row() {
                  this.AppIcon('folder', 19, 'secondary')
                  Text(entry.name)
                    .fontSize(this.fs(15))
                    .fontColor(this.pal().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                    .margin({ left: 10 })
                  this.AppIcon('chevron_right', 14, 'muted')
                }
                .width('100%')
                .height(48)
                .padding({ left: 12, right: 10 })
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.loadFolderDirectory(entry.path)
                })
              }
            }, (entry: DirectoryEntry): string => entry.path)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        if (this.folderBrowserTruncated) {
          Text(this.t('文件夹过多，仅显示前 500 个', 'Too many folders; showing the first 500.'))
            .fontSize(this.fs(11))
            .fontColor(this.pal().textMuted)
            .width('100%')
            .padding({ top: 4, bottom: 2 })
        }
        Row() {
          Text(this.t('取消', 'Cancel'))
            .fontSize(this.fs(15))
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .onClick(() => {
              this.closeFolderBrowser()
            })
          Column()
            .width(1)
            .height(42)
            .backgroundColor(this.pal().borderSoft)
          Text(this.t('选择此文件夹', 'Choose this folder'))
            .id('folder-browser-select')
            .fontSize(this.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.folderBrowserLoading || this.folderBrowserPath.length === 0 ?
              this.pal().textMuted : this.pal().accent)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(52)
            .enabled(!this.folderBrowserLoading && this.folderBrowserPath.length > 0)
            .onClick(() => {
              this.chooseFolderBrowserCurrent()
            })
        }
        .width('100%')
        .height(52)
        .margin({ top: 8 })
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
      }
      .width('88%')
      .height('78%')
      .constraintSize({ maxWidth: 560 })
      .padding({ left: 18, right: 18, top: 4, bottom: 0 })
      .backgroundColor(this.pal().card)
      .borderRadius(24)
      .shadow({ radius: 30, color: this.pal().shadow, offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  LanguageDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.showLanguagePicker = false
        })
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('language', 26, 'primary')
        }
          .margin({ top: 16 })
        Text(this.t('语言', 'Language'))
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .margin({ top: 4, bottom: 10 })
        if (this.languageUnsupported()) {
          Text(this.t('DSH 选择的语言在鸿蒙端暂未翻译，当前界面回退 English。',
            'The DSH language is not translated in this App yet; showing English.'))
            .width('100%')
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().warning)
            .padding({ left: 18, right: 18, bottom: 6 })
        }
        Scroll() {
          Column() {
            this.LanguageOption('system')
            this.LanguageOption('zh')
            this.LanguageOption('en')
            this.LanguageOption('ja')
            this.LanguageOption('es')
            this.LanguageOption('fr')
            this.LanguageOption('de')
            this.LanguageOption('ru')
            this.LanguageOption('pt')
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 420 })
        .scrollBar(BarState.Off)
        .border({ width: { top: 1, bottom: 1 }, color: this.pal().borderSoft })
        if (this.preferencesError.length > 0) {
          Text(this.preferencesError)
            .width('100%')
            .fontSize(this.fs(12))
            .lineHeight(this.fs(18))
            .fontColor(this.pal().danger)
            .padding({ left: 18, right: 18, top: 8 })
        }
        Row() {
          Text(this.t('确认', 'Confirm'))
            .fontSize(this.fs(16))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.preferencesSaving ? this.pal().textMuted : this.pal().accent)
        }
        .width('100%')
        .height(50)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.selectLanguage(this.pendingLanguage)
        })
      }
      .width('86%')
      .constraintSize({ maxWidth: 330 })
      .backgroundColor(this.pal().card)
      .borderRadius(24)
      .shadow({ radius: 30, color: this.pal().shadow, offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  LanguageOption(mode: string) {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (this.pendingLanguage === mode) {
          this.AppIcon('check_circle', 20, 'accent')
        } else {
          this.AppIcon('circle', 20, 'muted')
        }
      }
        .width(28)
      Text(this.languageName(mode))
        .fontSize(this.fs(16))
        .fontColor(this.pal().text)
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 12, bottom: 12 })
    .onClick(() => {
      if (!this.preferencesSaving) {
        this.pendingLanguage = mode
      }
    })
  }

  @Builder
  FontSizePage() {
    Column() {
      this.SettingsHeader('字体大小', 'Font size', 'back')

      Scroll() {
        Column() {
          Row() {
            Text(this.t('预览文字大小', 'Preview font size'))
              .fontSize(this.fs(16))
              .fontColor(this.pal().text)
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .backgroundColor(this.pal().accentSoft)
              .borderRadius(14)
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .margin({ top: 14 })

        }
        .width('100%')
        .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
        .padding({ left: 20, right: 20, top: 4 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      Column() {
        Row() {
          Text(this.t('跟随系统', 'Follow system'))
            .fontSize(this.fs(16))
            .fontColor(this.pal().text)
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.followSystem })
            .selectedColor(this.pal().accent)
            .switchPointColor('#FFFFFF')
            .onChange((isOn: boolean) => {
              if (isOn !== this.followSystem) {
                this.updateFollowSystem(isOn)
              }
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row() {
          Text('A')
            .fontSize(this.fs(14))
            .fontColor(this.pal().textSecondary)
          Blank()
          Text(this.fontLevelLabel())
            .fontSize(this.fs(13))
            .fontColor(this.pal().textSecondary)
          Blank()
          Text('A')
            .fontSize(this.fs(25))
            .fontColor(this.pal().text)
        }
        .width('100%')
        .padding({ left: 8, right: 8 })
        .margin({ top: 24, bottom: 2 })

        Slider({
          value: this.followSystem ? FONT_DEFAULT_LEVEL : this.fontLevel,
          min: 0,
          max: FONT_SCALES.length - 1,
          step: 1,
          style: SliderStyle.OutSet
        })
          .width('100%')
          .trackColor(this.pal().sliderTrack)
          .selectedColor(this.followSystem ? this.pal().sliderTrack : this.pal().accent)
          .blockColor(this.pal().thumb)
          .enabled(!this.followSystem)
          .onChange((value: number) => {
            if (!this.followSystem) {
              this.updateFontLevel(value)
            }
          })
      }
      .width('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .padding({ left: 20, right: 20, top: 20, bottom: 22 })
      .backgroundColor(this.pal().card)
      .borderRadius({ topLeft: 24, topRight: 24 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.pal().settingsBg)
  }
}
