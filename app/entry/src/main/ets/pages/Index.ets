import { common } from '@kit.AbilityKit'
import { promptAction, window } from '@kit.ArkUI'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { i18n } from '@kit.LocalizationKit'
import { util } from '@kit.ArkTS'
import { http } from '@kit.NetworkKit'
import {
  BootstrapResponse,
  ChatViewItem,
  DeviceInfo,
  PairResponse,
  PendingImage,
  PreferenceEntry,
  PreferenceUpdateRequest,
  PreferencesResponse,
  PreferencesSettings,
  PromptImage,
  SessionActionResponse,
  SessionCreateResponse,
  SessionInfo,
  SessionListRow,
  StreamFrame,
  StreamItem,
  WorkspaceInfo,
  shortText,
  toChatViewItem
} from '../model/Models'
import { GatewayClient, GatewayError, normalizeBaseUrl } from '../service/GatewayClient'
import { LocalStore } from '../service/LocalStore'
import {
  FONT_DEFAULT_LEVEL,
  FONT_SCALES,
  Palette,
  isPaletteDark,
  resolvePalette
} from '../ui/DesignSystem'
import {
  MdBlock,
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

@Entry
@Component
struct Index {
  @State booting: boolean = true
  @State serverUrl: string = ''
  @State pairCode: string = ''
  @State hasToken: boolean = false
  @State online: boolean = false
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
  @State multiSelect: boolean = false
  @State selectedSessionIds: string[] = []
  @State selectionBusy: boolean = false
  @State sessionGroupMode: string = 'workspace'
  @State sessionSortMode: string = 'updated'
  @State sessionFilterMode: string = 'hideArchived'
  @State manualSessionOrder: string[] = []
  @State archivedSessionIds: string[] = []
  @State pinnedSessionIds: string[] = []
  @State expandedTraceIds: string[] = []
  @State showViewOptions: boolean = false
  @State isWide: boolean = false
  @State showSidebar: boolean = true
  @State devices: DeviceInfo[] = []
  @State currentDeviceId: string = ''
  @State devicesLoading: boolean = false
  @State devicesError: string = ''
  @State pendingRevokeDeviceId: string = ''
  @State pendingRevokeName: string = ''
  @State showRevokeConfirm: boolean = false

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
  private languageRevision: number = 0
  private appearanceRevision: number = 0
  private legacyLanguage: string = 'system'
  private legacyAppearance: string = 'system'

  aboutToAppear(): void {
    this.refreshSystemPreferences()
    this.initialize()
  }

  onPageShow(): void {
    this.refreshSystemPreferences()
    if (this.client !== null && this.hasToken && !this.booting) {
      this.refreshPreferences()
    }
  }

  aboutToDisappear(): void {
    this.stopStream()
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
    if (text.startsWith('等待电脑端确认：')) {
      return this.noticeTemplate('Waiting for approval on your computer: {value}').replace('{value}', text.substring(8))
    }
    if (text.startsWith('电脑端已处理审批：')) {
      return this.noticeTemplate('Approval handled on your computer: {value}').replace('{value}', text.substring(9))
    }
    return text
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

  private fs(size: number): string {
    const scale: number = this.followSystem ? 1 : FONT_SCALES[this.fontLevel]
    const value: string = (size * scale).toFixed(1)
    return this.followSystem ? value + 'fp' : value + 'vp'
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
    if (this.searching || this.multiSelect) {
      this.resetSidebarModes()
    }
    this.showSettings = true
    this.settingsPage = 'main'
    this.showAppearanceMenu = false
    this.showLanguagePicker = false
    this.refreshDevices()
    this.refreshPreferences()
  }

  private closeSettings(): void {
    this.showSettings = false
    this.settingsPage = 'main'
    this.showAppearanceMenu = false
    this.showLanguagePicker = false
    this.showRevokeConfirm = false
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
      this.followSystem = (await this.store.getString('followSystem', '1')) !== '0'
      const savedFontLevel: number = parseInt(await this.store.getString('fontLevel', '3'))
      if (!isNaN(savedFontLevel) && savedFontLevel >= 0 && savedFontLevel < FONT_SCALES.length) {
        this.fontLevel = savedFontLevel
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
      this.serverUrl = savedUrl
      this.deviceName = savedName.length > 0 ? savedName : 'HarmonyOS 设备'
      if (savedUrl.length > 0 && savedToken.length > 0) {
        this.client = new GatewayClient(savedUrl, savedToken)
        this.hasToken = true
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
      this.defaultWorkspaceId = data.defaultWorkspaceId ? data.defaultWorkspaceId : ''
      if (data.device && data.device.name) {
        this.deviceName = data.device.name
      }
    } catch (e) {
      const message: string = (e as Error).message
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
    this.multiSelect = false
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
          preset: item.preset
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
    this.localRequestImages.clear()
  }

  private openSession(session: SessionInfo): void {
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

  private scrollToBottom(): void {
    // With only the first user bubble and a live assistant bubble, the list is
    // shorter than the viewport. Calling scrollEdge(Bottom) while the soft
    // keyboard resizes the window can overscroll such a short list and leave
    // the new chat looking blank until the keyboard is dismissed.
    if (this.messages.length < 3) {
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
    if ((text.length === 0 && this.pendingImages.length === 0) || this.running || this.loading) {
      return
    }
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
    if (this.currentPage !== 'chat') {
      this.newChat()
    }
    this.errorBanner = ''
    this.loading = true
    try {
      if (this.activeSessionId.length === 0) {
        let workspaceId: string = this.activeWorkspaceId
        if (workspaceId.length === 0) {
          workspaceId = this.preferredWorkspaceId()
        }
        const created: SessionCreateResponse = await client.createSession(workspaceId)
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
    this.running = true
    this.scrollToBottom()

    const payloadImages: PromptImage[] = []
    for (let i: number = 0; i < images.length; i++) {
      payloadImages.push({
        mediaType: images[i].mediaType,
        data: images[i].data,
        name: images[i].name
      })
    }
    try {
      await client.sendPrompt(this.activeSessionId, requestId, text, payloadImages)
    } catch (e) {
      this.running = false
      this.errorBanner = this.t('发送失败：', 'Send failed: ') + (e as Error).message
      let restored: ChatViewItem[] = []
      for (let i: number = 0; i < this.messages.length; i++) {
        if (this.messages[i].id !== localMessage.id) {
          restored.push(this.messages[i])
        }
      }
      this.messages = restored
      this.inputText = text
      this.pendingImages = images
      this.localRequestImages.delete(requestId)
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
      return 23
    }
    if (level === 2) {
      return 20
    }
    if (level === 3) {
      return 18
    }
    return 16
  }

  private markdownTableWidth(row: MdRow): number {
    return Math.max(1, row.cells.length) * 150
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

  private canSend(): boolean {
    return !this.running && (this.inputText.trim().length > 0 || this.pendingImages.length > 0)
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
    sorted: SessionInfo[], visited: string[]): void {
    for (let i: number = 0; i < this.workspaces.length; i++) {
      const workspace: WorkspaceInfo = this.workspaces[i]
      if (visited.indexOf(workspace.id) >= 0 || this.workspaceParentId(workspace) !== parentId) {
        continue
      }
      visited.push(workspace.id)
      const start: number = rows.length
      rows.push(this.workspaceListRow(workspace, depth))
      this.appendTreeRows(rows, workspace.id, depth + 1, sorted, visited)
      for (let j: number = 0; j < sorted.length; j++) {
        if (sorted[j].workspaceId === workspace.id) {
          rows.push(this.sessionListRow(sorted[j], depth))
        }
      }
      if (rows.length === start + 1) {
        rows.pop()
      }
    }
  }

  private sessionRows(): SessionListRow[] {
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
        searchRows.push(this.sessionListRow(sortedMatches[i], 0))
      }
      return searchRows
    }
    const sorted: SessionInfo[] = this.sortSessions(filtered, this.sessionSortMode)
    const rows: SessionListRow[] = []
    if (this.sessionGroupMode === 'flat') {
      for (let i: number = 0; i < sorted.length; i++) {
        rows.push(this.sessionListRow(sorted[i], 0))
      }
      return rows
    }
    if (this.sessionGroupMode === 'tree') {
      this.appendTreeRows(rows, '', 0, sorted, [])
      return rows
    }
    const groupedWorkspaceIds: string[] = []
    for (let i: number = 0; i < this.workspaces.length; i++) {
      const workspace: WorkspaceInfo = this.workspaces[i]
      const own: SessionInfo[] = []
      for (let j: number = 0; j < sorted.length; j++) {
        if (sorted[j].workspaceId === workspace.id) {
          own.push(sorted[j])
        }
      }
      if (own.length === 0) {
        continue
      }
      groupedWorkspaceIds.push(workspace.id)
      rows.push(this.workspaceListRow(workspace, 0))
      for (let j: number = 0; j < own.length; j++) {
        rows.push(this.sessionListRow(own[j], 0))
      }
    }
    for (let i: number = 0; i < sorted.length; i++) {
      if (groupedWorkspaceIds.indexOf(sorted[i].workspaceId) < 0) {
        rows.push(this.sessionListRow(sorted[i], 0))
      }
    }
    return rows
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
      await this.store.setString('sessionSortMode', 'updated')
      await this.store.deleteKey('sessionManualOrder')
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
    return this.sessionSortMode === 'manual' && !this.searching && !this.multiSelect &&
      !this.selectionBusy && this.searchQuery.trim().length === 0
  }

  private sameDragRun(anchor: SessionListRow, candidate: SessionListRow): boolean {
    if (candidate.kind !== 'session' || candidate.archived ||
      candidate.pinned !== anchor.pinned) {
      return false
    }
    return this.sessionGroupMode === 'flat' || candidate.workspaceId === anchor.workspaceId
  }

  private handleManualDrag(fromIndex: number, toIndex: number): void {
    if (!this.dragReorderEnabled()) {
      return
    }
    const rows: SessionListRow[] = this.sessionRows()
    if (fromIndex < 0 || fromIndex >= rows.length || toIndex < 0 || toIndex >= rows.length ||
      fromIndex === toIndex) {
      return
    }
    const source: SessionListRow = rows[fromIndex]
    if (source.kind !== 'session' || source.archived) {
      return
    }
    let start: number = fromIndex
    while (start > 0 && this.sameDragRun(source, rows[start - 1])) {
      start--
    }
    let end: number = fromIndex + 1
    while (end < rows.length && this.sameDragRun(source, rows[end])) {
      end++
    }
    if (toIndex < start || toIndex >= end) {
      return
    }
    const beforeIds: string[] = []
    for (let i: number = start; i < end; i++) {
      beforeIds.push(rows[i].sessionId)
    }
    const reordered: string[] = beforeIds.slice()
    const moved: string[] = reordered.splice(fromIndex - start, 1)
    reordered.splice(toIndex - start, 0, moved[0])
    const order: string[] = this.manualOrderWithSessions()
    const positions: number[] = []
    for (let i: number = 0; i < beforeIds.length; i++) {
      const position: number = order.indexOf(beforeIds[i])
      if (position < 0) {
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

  private resetSidebarModes(): void {
    this.searching = false
    this.searchQuery = ''
    this.multiSelect = false
    this.selectedSessionIds = []
    this.selectionBusy = false
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private beginSearch(): void {
    this.multiSelect = false
    this.selectedSessionIds = []
    this.selectionBusy = false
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

  private beginMultiSelect(): void {
    this.searchQuery = ''
    this.searching = false
    this.selectedSessionIds = []
    this.selectionBusy = false
    this.multiSelect = true
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (e) {
    }
  }

  private endMultiSelect(): void {
    if (this.selectionBusy) {
      return
    }
    this.multiSelect = false
    this.selectedSessionIds = []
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

  private visibleSessionIds(): string[] {
    const ids: string[] = []
    const rows: SessionListRow[] = this.sessionRows()
    for (let i: number = 0; i < rows.length; i++) {
      if (rows[i].kind === 'session' && rows[i].sessionId.length > 0) {
        ids.push(rows[i].sessionId)
      }
    }
    return ids
  }

  private allVisibleSelected(): boolean {
    const ids: string[] = this.visibleSessionIds()
    if (ids.length === 0) {
      return false
    }
    for (let i: number = 0; i < ids.length; i++) {
      if (!this.sessionSelected(ids[i])) {
        return false
      }
    }
    return true
  }

  private toggleSelectAllVisible(): void {
    if (this.selectionBusy) {
      return
    }
    if (this.allVisibleSelected()) {
      this.selectedSessionIds = []
      return
    }
    this.selectedSessionIds = this.visibleSessionIds()
  }

  private selectionHeading(): string {
    if (this.selectedSessionIds.length === 0) {
      return this.t('选择对话', 'Select conversations')
    }
    return this.t('已选择', 'Selected') + ' ' + this.selectedSessionIds.length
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
      this.endMultiSelect()
    } catch (e) {
      let message: string = (e as Error).message
      if (e instanceof GatewayError && e.code === 'workspace/session-active') {
        message = this.t('进行中的对话不能归档，请先停止生成',
          'Stop running conversations before archiving them.')
      }
      this.selectionBusy = false
      await this.refreshBootstrap(false)
      promptAction.showToast({
        message: this.t('操作失败：', 'Action failed: ') + message,
        duration: 2600
      })
    }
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
        if (this.hasToken && this.isWide && this.showSidebar) {
          this.Sidebar()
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
      .backgroundColor(this.pal().chatBg)

      if (this.hasToken && !this.isWide && this.showSidebar) {
        Stack({ alignContent: Alignment.TopStart }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(this.pal().scrim)
            .onClick(() => {
              this.resetSidebarModes()
              this.showSidebar = false
            })
          this.Sidebar()
        }
        .width('100%')
        .height('100%')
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().chatBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const width: number = parseInt(newValue.width.toString())
      const wide: boolean = width >= 840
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
          this.showSidebar = !this.showSidebar
        })
      Column() {
        Text(this.displayTitle())
          .fontSize(this.fs(16))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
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
            this.showSidebar = false
          }
        })
    }
    .width('100%')
    .padding({ left: 6, right: 8, top: 6, bottom: 4 })
    .backgroundColor(this.pal().chatBg)
  }

  @Builder
  SidebarHeader() {
    if (this.multiSelect) {
      Row() {
        Text(this.t('取消', 'Cancel'))
          .fontSize(this.fs(14))
          .fontColor(this.pal().accent)
          .padding({ left: 8, right: 6, top: 8, bottom: 8 })
          .onClick(() => {
            this.endMultiSelect()
          })
        Blank()
        Text(this.selectionHeading())
          .fontSize(this.fs(13))
          .fontColor(this.pal().textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 140 })
        Blank()
        Text(this.allVisibleSelected() ? this.t('清除', 'Clear') : this.t('全选', 'Select all'))
          .fontSize(this.fs(14))
          .fontColor(this.pal().accent)
          .padding({ left: 6, right: 8, top: 8, bottom: 8 })
          .onClick(() => {
            this.toggleSelectAllVisible()
          })
      }
      .width('100%')
      .height(50)
      .padding({ left: 8, right: 10 })
      .alignItems(VerticalAlign.Center)
    } else if (this.searching) {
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
      .padding({ left: 14, right: 14, top: 8, bottom: 4 })
    } else {
      Row() {
        Text(this.t('工作区', 'Workspace'))
          .fontSize(this.fs(18))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.pal().text)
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
          this.AppIcon('multi_select', 20, 'secondary')
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .onClick(() => {
          this.beginMultiSelect()
        })
      }
      .width('100%')
      .height(50)
      .padding({ left: 16, right: 10 })
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  SelectionAction(action: string, labelZh: string, labelEn: string) {
    Text(this.t(labelZh, labelEn))
      .fontSize(this.fs(13))
      .fontColor(this.pal().accent)
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .backgroundColor(this.pal().accentSoft)
      .borderRadius(16)
      .opacity(this.selectionBusy ? 0.45 : 1)
      .onClick(() => {
        if (!this.selectionBusy) {
          this.applySelectionAction(action)
        }
      })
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

      if (this.sessionRows().length > 0) {
        List() {
          ForEach(this.sessionRows(), (row: SessionListRow) => {
            ListItem() {
              if (row.kind === 'workspace') {
                Row() {
                  this.AppIcon('workspace', 13, 'muted')
                  Text(row.title)
                    .fontSize(this.fs(12))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.pal().textMuted)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                    .margin({ left: 6 })
                }
                .width('100%')
                .padding({ left: 10 + row.depth * 14, right: 12, top: 10, bottom: 4 })
              } else {
                Row() {
                  if (this.multiSelect) {
                    Stack({ alignContent: Alignment.Center }) {
                      if (this.sessionSelected(row.sessionId)) {
                        this.AppIcon('check_circle', 20, 'accent')
                      } else {
                        this.AppIcon('circle', 20, 'muted')
                      }
                    }
                    .width(24)
                    .height(28)
                    .margin({ right: 4 })
                  } else {
                    if (this.isSessionPinned(row.sessionId)) {
                      this.AppIcon('pin_fill', 13, 'secondary')
                    }
                    if (this.isSessionRunning(row.sessionId)) {
                      Circle({ width: 7, height: 7 })
                        .fill(this.pal().accent)
                        .margin({ left: this.isSessionPinned(row.sessionId) ? 6 : 0, right: 6 })
                    } else if (this.isSessionPinned(row.sessionId)) {
                      Blank().width(6)
                    }
                  }
                  Text(this.sessionTitleForRow(row.sessionId, row.title))
                    .fontSize(this.fs(15))
                    .fontWeight(((this.multiSelect && this.sessionSelected(row.sessionId)) ||
                      (!this.multiSelect && this.currentPage === 'chat' &&
                      this.activeSessionId === row.sessionId)) ?
                    FontWeight.Medium : FontWeight.Regular)
                    .fontColor(this.multiSelect ? (this.isSessionArchived(row.sessionId) ? this.pal().textMuted : this.pal().text) :
                      (this.currentPage === 'chat' && this.activeSessionId === row.sessionId ?
                      this.pal().selectedRowText : (this.isSessionArchived(row.sessionId) ? this.pal().textMuted : this.pal().text)))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  if (this.isSessionArchived(row.sessionId)) {
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('archive', 13, 'muted')
                    }
                      .width(16)
                      .height(20)
                      .margin({ left: 6 })
                  } else if (!this.multiSelect && this.dragReorderEnabled()) {
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('drag_handle', 17, 'muted')
                    }
                    .width(24)
                    .height(32)
                    .margin({ left: 4 })
                  } else if (!this.multiSelect && this.currentPage === 'chat' &&
                    this.activeSessionId === row.sessionId) {
                    Stack({ alignContent: Alignment.Center }) {
                      this.AppIcon('more', 19, 'selected')
                    }
                      .margin({ left: 8 })
                  }
                }
                .width('100%')
                .padding({ left: 12 + row.depth * 14, right: 8, top: 10, bottom: 10 })
                .backgroundColor(this.multiSelect ? (this.sessionSelected(row.sessionId) ?
                  this.pal().selectedRowBg : '#00000000') :
                  (this.currentPage === 'chat' && this.activeSessionId === row.sessionId ?
                  this.pal().selectedRowBg : '#00000000'))
                .borderRadius(14)
                .onClick(() => {
                  if (this.multiSelect) {
                    this.toggleSessionSelected(row.sessionId)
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
                    this.showSidebar = false
                  }
                })
              }
            }
          }, (row: SessionListRow): string => row.key + ':' + this.sessionGroupMode)
            .onMove(this.dragReorderEnabled() ? (from: number, to: number): void => {
              this.handleManualDrag(from, to)
            } : undefined)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 8, right: 8 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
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

      if (this.multiSelect && this.selectedSessionIds.length > 0) {
        Scroll() {
          Row({ space: 8 }) {
            if (this.canPinSelected()) {
              this.SelectionAction('pin', '置顶', 'Pin')
            }
            if (this.canUnpinSelected()) {
              this.SelectionAction('unpin', '取消置顶', 'Unpin')
            }
            if (this.canArchiveSelected()) {
              this.SelectionAction('archive', '归档', 'Archive')
            }
            if (this.canUnarchiveSelected()) {
              this.SelectionAction('unarchive', '取消归档', 'Unarchive')
            }
          }
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .border({ width: { top: 1 }, color: this.pal().borderSoft })
      }

      Row() {
        Stack({ alignContent: Alignment.Center }) {
          this.AppIcon('person', 17, 'accent')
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
        this.AppIcon('settings', 18, 'secondary')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 12 })
      .border({ width: { top: 1 }, color: this.pal().borderSoft })
      .onClick(() => {
        this.openSettings()
      })
    }
    .width(270)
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
          this.BrandMark(56, 26)
          Text(this.t('想从哪里开始？', 'Where would you like to begin?'))
            .fontSize(this.fs(24))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal().text)
            .textAlign(TextAlign.Center)
            .margin({ top: 18 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        List({ scroller: this.scroller, space: 18 }) {
          ForEach(this.messages, (message: ChatViewItem) => {
            ListItem() {
              this.MessageBubble(message)
            }
          }, (message: ChatViewItem) => this.messageRenderKey(message))
          if (this.running || this.liveText.length > 0 || this.liveReasoning.length > 0) {
            ListItem() {
              this.LiveBubble()
            }
          }
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 10, bottom: 8 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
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
    .constraintSize({ maxWidth: 620 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  MarkdownInline(source: string, size: number, lineHeight: number, color: string) {
    Text() {
      ForEach(parseMarkdownInline(source), (segment: MdSegment) => {
        Span(segment.text)
          .fontSize(this.fs(size))
          .fontColor(segment.link.length > 0 ? this.pal().accent : color)
          .fontWeight(segment.bold ? FontWeight.Bold : FontWeight.Normal)
          .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontFamily(segment.code ? 'monospace' : 'HarmonyOS Sans')
          .textBackgroundStyle({
            color: segment.code ? this.pal().surfaceSoft : '#00000000',
            radius: 4
          })
          .decoration({
            type: segment.strike ? TextDecorationType.LineThrough :
              (segment.link.length > 0 ? TextDecorationType.Underline : TextDecorationType.None),
            color: segment.link.length > 0 ? this.pal().accent : color
          })
          .onClick(() => {
            if (segment.link.length > 0) {
              this.openMarkdownLink(segment.link)
            }
          })
      }, (segment: MdSegment) => segment.id)
    }
    .width('100%')
    .fontSize(this.fs(size))
    .lineHeight(this.fs(lineHeight))
    .fontColor(color)
    .copyOption(CopyOptions.LocalDevice)
  }

  @Builder
  MarkdownBlockView(block: MdBlock) {
    if (block.kind === 'heading') {
      Column() {
        this.MarkdownInline(block.raw, this.markdownHeadingSize(block.level),
          this.markdownHeadingSize(block.level) + 8, this.pal().text)
      }
      .width('100%')
      .margin({ top: block.level <= 2 ? 10 : 6, bottom: 2 })
    } else if (block.kind === 'code') {
      Column() {
        if (block.lang.length > 0) {
          Text(block.lang)
            .fontSize(this.fs(11))
            .fontFamily('monospace')
            .fontColor(this.pal().textMuted)
            .margin({ bottom: 6 })
        }
        Text(block.raw.length > 0 ? block.raw : ' ')
          .width('100%')
          .fontSize(this.fs(13))
          .lineHeight(this.fs(20))
          .fontFamily('monospace')
          .fontColor(this.pal().text)
          .copyOption(CopyOptions.LocalDevice)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .backgroundColor(this.pal().surfaceSoft)
      .borderRadius(12)
      .border({ width: 1, color: this.pal().borderSoft })
      .margin({ top: 6, bottom: 6 })
    } else if (block.kind === 'rule') {
      Divider()
        .color(this.pal().borderSoft)
        .strokeWidth(1)
        .margin({ top: 10, bottom: 10 })
    } else if (block.kind === 'table') {
      Scroll() {
        Column() {
          ForEach(block.rows, (row: MdRow) => {
            Row() {
              ForEach(row.cells, (cell: string, cellIndex: number) => {
                Column() {
                  this.MarkdownInline(cell, 13, 20, this.pal().text)
                }
                .width(150)
                .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                .alignItems(HorizontalAlign.Start)
              }, (cell: string, cellIndex: number) => row.id + ':' + cellIndex)
            }
            .width(this.markdownTableWidth(row))
            .backgroundColor(row.header ? this.pal().surfaceSoft : '#00000000')
            .border({ width: { bottom: 1 }, color: this.pal().borderSoft })
            .alignItems(VerticalAlign.Top)
          }, (row: MdRow) => row.id)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ top: 6, bottom: 6 })
      .border({ width: 1, color: this.pal().borderSoft })
      .borderRadius(12)
    } else if (block.kind === 'list') {
      Row() {
        Text(block.marker)
          .fontSize(this.fs(15))
          .lineHeight(this.fs(26))
          .fontColor(this.pal().textSecondary)
          .width(block.ordered ? 30 : 16)
        Column() {
          this.MarkdownInline(block.raw, 16, 26, this.pal().text)
        }
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ left: 8 + block.indent * 14, right: 2, top: 2, bottom: 2 })
    } else if (block.kind === 'quote') {
      Column() {
        this.MarkdownInline(block.raw, 15, 24, this.pal().textSecondary)
      }
      .width('100%')
      .padding({ left: 12, right: 4, top: 4, bottom: 4 })
      .margin({ top: 4, bottom: 4 })
      .border({ width: { left: 3 }, color: this.pal().accentBorder })
    } else {
      Column() {
        this.MarkdownInline(block.raw, 16, 26, this.pal().text)
      }
      .width('100%')
      .margin({ top: 2, bottom: 2 })
    }
  }

  @Builder
  MarkdownView(source: string) {
    Column() {
      ForEach(parseMarkdown(source), (block: MdBlock) => {
        this.MarkdownBlockView(block)
      }, (block: MdBlock) => block.id + ':' + block.kind)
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
          }
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.pal().bubbleUser)
          .borderRadius(18)
          .constraintSize({ maxWidth: '86%' })
        }
        .width('100%')
        .constraintSize({ maxWidth: 620 })
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else if (message.kind === 'assistant') {
      Row() {
        Column() {
          this.MarkdownView(message.text)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .constraintSize({ maxWidth: 620 })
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
      .constraintSize({ maxWidth: 620 })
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
          this.MarkdownView(this.liveText + '▍')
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
      .constraintSize({ maxWidth: 620 })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  Composer() {
    Column() {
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

        Row() {
          TextInput({ text: this.inputText, placeholder: this.t('给 DSH 发消息…', 'Message DSH…') })
            .layoutWeight(1)
            .height(39)
            .fontSize(this.fs(16))
            .fontColor(this.pal().text)
            .placeholderColor(this.pal().textMuted)
            .backgroundColor('#00000000')
            .padding({ left: 2, right: 2, top: 0, bottom: 0 })
            .onChange((value: string) => {
              this.inputText = value
            })
          if (this.running) {
            Stack({ alignContent: Alignment.Center }) {
              this.AppIcon('stop', 14, 'onAccent')
            }
            .width(38)
            .height(38)
            .backgroundColor(this.pal().accent)
            .borderRadius(19)
            .margin({ left: 8 })
            .onClick(() => {
              this.stopGeneration()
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
            .margin({ left: 8 })
            .onClick(() => {
              if (this.canSend()) {
                this.sendMessage()
              }
            })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row() {
          Stack({ alignContent: Alignment.Center }) {
            this.AppIcon('plus', 18, 'primary')
          }
            .width(36)
            .height(36)
            .borderRadius(18)
            .border({ width: 1, color: this.pal().border })
            .onClick(() => {
              if (!this.running) {
                this.pickImages()
              }
            })
          Blank()
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 4 })
      }
      .width('100%')
      .constraintSize({ maxWidth: 620 })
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
      .constraintSize({ maxWidth: 620 })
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
    if (kind === 'refresh') {
      return this.refreshing ? this.t('刷新中…', 'Refreshing…') :
        (this.online ? this.t('在线', 'Online') : this.t('离线', 'Offline'))
    }
    if (kind === 'version') {
      return '0.2.0-alpha.3'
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
    .onClick(() => {
      if (kind === 'language') {
        this.pendingLanguage = this.languageMode !== 'system' && isSupportedLocale(this.languageMode)
          ? canonicalLocale(this.languageMode) : 'system'
        this.showAppearanceMenu = false
        this.showLanguagePicker = true
      } else if (kind === 'appearance') {
        this.showAppearanceMenu = !this.showAppearanceMenu
      } else if (kind === 'font') {
        this.showAppearanceMenu = false
        this.settingsPage = 'font'
      } else if (kind === 'devices') {
        this.showAppearanceMenu = false
        this.settingsPage = 'devices'
        this.refreshDevices()
      } else if (kind === 'help') {
        this.showAppearanceMenu = false
        this.settingsPage = 'help'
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
    .shadow({ radius: 24, color: this.pal().shadow, offsetY: 8 })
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
  SettingsView() {
    Column() {
      if (this.settingsPage === 'font') {
        this.FontSizePage()
      } else if (this.settingsPage === 'devices') {
        this.DevicesPage()
      } else if (this.settingsPage === 'help') {
        this.HelpPage()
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

            Text(this.t('应用', 'App'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
              this.SettingRow('language', '语言', 'Language', 'language', false, false)
              this.SettingRow('sun', '外观', 'Appearance', 'appearance', false, false)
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

            Text(this.t('关于', 'About'))
              .fontSize(this.fs(12))
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 14, top: 22, bottom: 8 })
            Column() {
              this.SettingRow('info', '帮助与引导', 'Help & guide', 'help', false, false)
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
          .constraintSize({ maxWidth: 620 })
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
          .constraintSize({ maxWidth: 620 })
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
        .constraintSize({ maxWidth: 620 })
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
        .constraintSize({ maxWidth: 620 })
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
      .constraintSize({ maxWidth: 620 })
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
