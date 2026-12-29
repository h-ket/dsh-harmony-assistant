export interface Palette {
  chatBg: string
  sidebarBg: string
  settingsBg: string
  card: string
  surface: string
  surfaceSoft: string
  inputBg: string
  composer: string
  composerBorder: string
  text: string
  textSecondary: string
  textMuted: string
  icon: string
  iconMuted: string
  accent: string
  accentSoft: string
  accentBorder: string
  onAccent: string
  bubbleUser: string
  bubbleUserText: string
  border: string
  borderSoft: string
  shadow: string
  floatingShadow: string
  scrim: string
  danger: string
  dangerSoft: string
  success: string
  successSoft: string
  warning: string
  warningSoft: string
  selectedRowBg: string
  rowMenuTargetBg: string
  selectedRowText: string
  switchOff: string
  sliderTrack: string
  thumb: string
  footer: string
  imagePlaceholder: string
  imagePlaceholderText: string
}

export const LIGHT_PALETTE: Palette = {
  chatBg: '#FFFFFF',
  sidebarBg: '#FFFFFF',
  settingsBg: '#F8F8F8',
  card: '#FFFFFF',
  surface: '#FFFFFF',
  surfaceSoft: '#F5F5F5',
  inputBg: '#F5F6F8',
  composer: '#FFFFFF',
  composerBorder: '#EAECF1',
  text: '#17171A',
  textSecondary: '#666B7A',
  textMuted: '#8D919B',
  icon: '#1C1C1E',
  iconMuted: '#898E99',
  accent: '#416CFF',
  accentSoft: '#ECF2FE',
  accentBorder: '#CBD9FF',
  onAccent: '#FFFFFF',
  bubbleUser: '#ECF2FE',
  bubbleUserText: '#172033',
  border: '#E4E7EC',
  borderSoft: '#EEF0F3',
  shadow: '#140F172A',
  floatingShadow: '#260F172A',
  scrim: '#99000000',
  danger: '#D14343',
  dangerSoft: '#FDECEC',
  success: '#23845A',
  successSoft: '#E7F6EE',
  warning: '#966100',
  warningSoft: '#FFF5DA',
  selectedRowBg: '#ECF2FE',
  rowMenuTargetBg: '#ECECEF',
  selectedRowText: '#2B59D9',
  switchOff: '#D8DCE6',
  sliderTrack: '#D9DCE3',
  thumb: '#FFFFFF',
  footer: '#A4A8B1',
  imagePlaceholder: '#33FFFFFF',
  imagePlaceholderText: '#FFFFFF'
}

export const DARK_PALETTE: Palette = {
  chatBg: '#0F0F0F',
  sidebarBg: '#0F0F0F',
  settingsBg: '#1E1E1E',
  card: '#292929',
  surface: '#242424',
  surfaceSoft: '#1A1A1A',
  inputBg: '#2D2D2D',
  composer: '#242424',
  composerBorder: '#383838',
  text: '#F4F4F5',
  textSecondary: '#A3A6AF',
  textMuted: '#7D818C',
  icon: '#F4F4F5',
  iconMuted: '#858994',
  accent: '#5C84FF',
  accentSoft: '#25324B',
  accentBorder: '#3E517E',
  onAccent: '#FFFFFF',
  bubbleUser: '#333333',
  bubbleUserText: '#F5F5F5',
  border: '#3A3A3C',
  borderSoft: '#2F2F32',
  shadow: '#66000000',
  floatingShadow: '#80000000',
  scrim: '#A6000000',
  danger: '#FF7B7B',
  dangerSoft: '#3A2224',
  success: '#5BD69A',
  successSoft: '#173B2B',
  warning: '#F0B35A',
  warningSoft: '#3A2E1A',
  selectedRowBg: '#262E43',
  rowMenuTargetBg: '#2A2A2D',
  selectedRowText: '#8EB0FF',
  switchOff: '#42444C',
  sliderTrack: '#6B6F7A',
  thumb: '#FFFFFF',
  footer: '#6D7078',
  imagePlaceholder: '#33FFFFFF',
  imagePlaceholderText: '#FFFFFF'
}

export const FONT_SCALES: number[] = [0.86, 0.92, 0.97, 1.0, 1.07, 1.15, 1.25]
export const FONT_DEFAULT_LEVEL: number = 3
// Default mode keeps the system's own accessibility/font scale. Manual
// levels intentionally use vp so "Follow system" OFF has a deterministic base.

export function resolvePalette(mode: string, systemDark: boolean): Palette {
  if (mode === 'dark') {
    return DARK_PALETTE
  }
  if (mode === 'light') {
    return LIGHT_PALETTE
  }
  return systemDark ? DARK_PALETTE : LIGHT_PALETTE
}

export function isPaletteDark(mode: string, systemDark: boolean): boolean {
  if (mode === 'dark') {
    return true
  }
  if (mode === 'light') {
    return false
  }
  return systemDark
}
