import {computed,ref} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {isNative} from './native'
export type NativeAudit={compatible_only?:boolean,disk_ok:boolean,disk_issues:string[],legacy_issues:string[],stale_apps:string[],matching_modules:number,unreadable_modules:number,inspected_processes:number,unavailable_processes:number,scan_complete:boolean,access_denied:number,snapshot_errors:number,header_errors:number}
export const components=ref<NativeAudit|null>(null)
export const checkingComponents=ref(false)
export const componentError=ref('')
export const componentFeedback=ref<{message:string,warning:boolean}|null>(null)
const retry=ref(false)
export const systemApps=new Set(['explorer.exe','searchhost.exe','searchapp.exe','ctfmon.exe','textinputhost.exe','startmenuexperiencehost.exe','shellexperiencehost.exe','dwm.exe','winlogon.exe'])
export const isSystemApp=(name:string)=>systemApps.has(name.toLowerCase())
export const suggestRestart=computed(()=>!!components.value&&(components.value.stale_apps.length>=5||components.value.stale_apps.some(isSystemApp)))
export const componentState=computed(()=>{const a=components.value;if(checkingComponents.value)return 'checking';if(componentError.value||!a)return 'unknown';if(!a.disk_ok)return 'error';if(a.stale_apps.length&&a.compatible_only&&!a.legacy_issues.length)return 'compatible';if(a.stale_apps.length||a.legacy_issues.length)return 'pending';if(!a.scan_complete||a.unreadable_modules||a.unavailable_processes)return 'unknown';return 'normal'})
export const canRefreshComponents=computed(()=>componentState.value==='compatible'||componentState.value==='pending'||componentState.value==='error'||(componentState.value==='unknown'&&retry.value))
export const componentLabel=computed(()=>({
 checking:'正在检查组件',
 unknown:retry.value?'组件未完全确认，点击重试':'组件未完全确认',
 error:'磁盘组件异常，点击重新检查',
 pending:'部分组件待刷新，点击刷新',
 compatible:'部分应用仍使用兼容的旧组件，点击复查',
 normal:'已检查范围正常'
}[componentState.value]))

function resultMessage(){
 const audit=components.value
 if(!audit)return '组件检查失败，点击图标重试'
 if(!audit.disk_ok)return '磁盘组件异常，请到「关于」运行输入法诊断'
 if(componentState.value==='compatible')return '部分应用仍使用兼容的旧组件，可继续输入，应用重开后自动切换'
 if(audit.stale_apps.length){
   if(audit.stale_apps.some(isSystemApp))return '部分系统窗口仍在使用旧组件，重开后会自动切换'
   const apps=audit.stale_apps.slice(0,3).join('、')
   return apps+(audit.stale_apps.length>3?' 等应用':'')+' 仍在使用旧组件，重开后会自动切换'
 }
 if(audit.legacy_issues.length)return '旧版输入组件与磁盘版本不一致，请到「关于」运行输入法诊断'
 return componentState.value==='normal'?'组件已刷新':'部分组件无法检查，点击图标重试'
}

let lastCheck=0
// Recheck only after returning to the window, with no polling in the background.
export function refreshPendingComponents(){
 if(!isNative||!components.value?.stale_apps.length||Date.now()-lastCheck<15000)return
 if(document.visibilityState==='visible')void checkComponents()
}

export async function checkComponents(manual=false){
 if(!isNative||checkingComponents.value)return
 lastCheck=Date.now()
 checkingComponents.value=true
 componentError.value=''
 componentFeedback.value=null
 try{components.value=await invoke<NativeAudit>('native_component_audit')}
 catch(e){componentError.value=String(e);components.value=null}
 finally{checkingComponents.value=false}
 retry.value=manual&&componentState.value==='unknown'
 if(manual)componentFeedback.value={message:resultMessage(),warning:componentState.value!=='normal'&&componentState.value!=='compatible'}
}
