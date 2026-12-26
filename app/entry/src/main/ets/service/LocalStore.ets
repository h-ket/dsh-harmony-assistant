import { preferences } from '@kit.ArkData'
import { common } from '@kit.AbilityKit'

const PREF_NAME: string = 'dsh_harmony_assistant'

export class LocalStore {
  private pref: preferences.Preferences | null = null

  async init(context: common.UIAbilityContext): Promise<void> {
    this.pref = await preferences.getPreferences(context, PREF_NAME)
  }

  async getString(key: string, fallback: string): Promise<string> {
    if (this.pref === null) {
      return fallback
    }
    const value: string = await this.pref.get(key, fallback) as string
    return value
  }

  async setString(key: string, value: string): Promise<void> {
    if (this.pref === null) {
      return
    }
    await this.pref.put(key, value)
    await this.pref.flush()
  }

  async clearAuth(): Promise<void> {
    if (this.pref === null) {
      return
    }
    await this.pref.delete('token')
    await this.pref.flush()
  }

  async deleteKey(key: string): Promise<void> {
    if (this.pref === null) {
      return
    }
    await this.pref.delete(key)
    await this.pref.flush()
  }
}
