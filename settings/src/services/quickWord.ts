import {ref} from 'vue'
import {busy} from './native'

export const quickWordOpen=ref(false)
export const quickWordRevision=ref(0)
export function openQuickWord(){
  if(!busy.value && !document.querySelector('dialog[open],[aria-modal="true"]'))quickWordOpen.value=true
}
