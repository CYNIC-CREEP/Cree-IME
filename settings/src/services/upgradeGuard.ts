import {onScopeDispose, ref, watch} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {isNative, hasThemeDraft} from './native'

// A kept-alive editor still owns its draft until saved, cancelled or unmounted.
const drafts = ref(0)

export function useUpgradeDraft(isEditing: () => boolean) {
  let marked = false
  function update(active: boolean) {
    if (active === marked) return
    marked = active
    drafts.value += active ? 1 : -1
  }
  watch(isEditing, update, {immediate:true, flush:'sync'})
  onScopeDispose(() => update(false))
}

export function installUpgradeGuard() {
  let pending=Promise.resolve()
  return watch(() => drafts.value > 0 || hasThemeDraft(), dirty => {
    if (!isNative) return
    // Serialize transitions. A delayed "clean" may not overtake the next edit.
    pending=pending.then(() => invoke<void>('set_upgrade_draft',{dirty})).catch(() => {
      // Prior native versions have no marker. Their download/write guards remain active.
    })
  }, {immediate:true,flush:'sync'})
}
