import {ref} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {isNative} from './native'
type DefaultStatus={is_default:boolean}
export const defaultInput=ref<boolean|null>(null),autoStart=ref<boolean|null>(null)
export const defaultBusy=ref(false),autoBusy=ref(false)
export const defaultReading=ref(false),autoReading=ref(false)
export const defaultError=ref(''),autoError=ref('')
let defaultGeneration=0,autoGeneration=0
export async function refreshDefault(enabled?:boolean){
 const reading=enabled===undefined
 if(!isNative||defaultBusy.value||(reading&&defaultReading.value))return
 const generation=++defaultGeneration
 if(reading)defaultReading.value=true
 else {defaultBusy.value=true;defaultReading.value=false}
 defaultError.value=''
 try{
  const result=await invoke<DefaultStatus>(reading?'system_input_status':'set_system_default',reading?undefined:{enabled})
  if(generation===defaultGeneration)defaultInput.value=result.is_default
 }catch(e){if(generation===defaultGeneration)defaultError.value=String(e)}
 finally{if(generation===defaultGeneration){defaultBusy.value=false;defaultReading.value=false}}
}
export async function refreshAuto(enabled?:boolean){
 const reading=enabled===undefined
 if(!isNative||autoBusy.value||(reading&&autoReading.value))return
 const generation=++autoGeneration
 if(reading)autoReading.value=true
 else {autoBusy.value=true;autoReading.value=false}
 autoError.value=''
 try{
  const result=await invoke<boolean>(reading?'system_autostart_status':'set_autostart',reading?undefined:{enabled})
  if(generation===autoGeneration)autoStart.value=result
 }catch(e){if(generation===autoGeneration)autoError.value=String(e)}
 finally{if(generation===autoGeneration){autoBusy.value=false;autoReading.value=false}}
}
