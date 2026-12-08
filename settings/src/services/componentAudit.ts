import {computed,ref} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {isNative} from './native'
export type NativeAudit={disk_ok:boolean,disk_issues:string[],legacy_issues:string[],stale_apps:string[],matching_modules:number,unreadable_modules:number,inspected_processes:number,unavailable_processes:number,scan_complete:boolean,access_denied:number,snapshot_errors:number,header_errors:number}
export const components=ref<NativeAudit|null>(null)
export const checkingComponents=ref(false)
export const componentError=ref('')
export const systemApps=new Set(['explorer.exe','searchhost.exe','searchapp.exe','ctfmon.exe','textinputhost.exe','startmenuexperiencehost.exe','shellexperiencehost.exe','dwm.exe','winlogon.exe'])
export const isSystemApp=(name:string)=>systemApps.has(name.toLowerCase())
export const suggestRestart=computed(()=>!!components.value&&(components.value.stale_apps.length>=5||components.value.stale_apps.some(isSystemApp)))
export const componentState=computed(()=>{const a=components.value;if(checkingComponents.value)return 'checking';if(componentError.value||!a)return 'unknown';if(!a.disk_ok)return 'error';if(a.stale_apps.length||a.legacy_issues.length)return 'pending';if(!a.scan_complete||a.unreadable_modules||a.unavailable_processes)return 'unknown';return 'normal'})
export const componentLabel=computed(()=>({checking:'检查组件中',unknown:'组件未完全确认',error:'磁盘组件异常',pending:'部分组件待刷新',normal:'已检查范围正常'}[componentState.value]))
export async function checkComponents(){if(!isNative||checkingComponents.value)return;checkingComponents.value=true;componentError.value='';try{components.value=await invoke<NativeAudit>('native_component_audit')}catch(e){componentError.value=String(e);components.value=null}finally{checkingComponents.value=false}}
