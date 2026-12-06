import {ref} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {isNative} from './native'
type DefaultStatus={is_default:boolean}
export const defaultInput=ref<boolean|null>(null),autoStart=ref<boolean|null>(null)
export const defaultBusy=ref(false),autoBusy=ref(false)
export const defaultError=ref(''),autoError=ref('')
let defaultGeneration=0,autoGeneration=0
export async function refreshDefault(enabled?:boolean){
 if(!isNative||defaultBusy.value)return
 const generation=++defaultGeneration
 defaultBusy.value=true;defaultError.value=''
 try{
  const result=await invoke<DefaultStatus>(enabled===undefined?'system_input_status':'set_system_default',enabled===undefined?undefined:{enabled})
  if(generation===defaultGeneration)defaultInput.value=result.is_default
 }catch(e){if(generation===defaultGeneration)defaultError.value=String(e)}
 finally{if(generation===defaultGeneration)defaultBusy.value=false}
}
export async function refreshAuto(enabled?:boolean){
 if(!isNative||autoBusy.value)return
 const generation=++autoGeneration
 autoBusy.value=true;autoError.value=''
 try{
  const result=await invoke<boolean>(enabled===undefined?'system_autostart_status':'set_autostart',enabled===undefined?undefined:{enabled})
  if(generation===autoGeneration)autoStart.value=result
 }catch(e){if(generation===autoGeneration)autoError.value=String(e)}
 finally{if(generation===autoGeneration)autoBusy.value=false}
}
