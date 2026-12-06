import {ref} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {isNative} from './native'
export const autoStart=ref<boolean|null>(null)
export const autoBusy=ref(false),autoError=ref('')
let generation=0,reading=false
export async function refreshAuto(enabled?:boolean){
 const read=enabled===undefined
 if(!isNative||autoBusy.value||(read&&reading))return
 const ticket=++generation
 if(read)reading=true
 else{autoBusy.value=true;reading=false}
 autoError.value=''
 try{
  const value=await invoke<boolean>(read?'system_autostart_status':'set_autostart',read?undefined:{enabled})
  if(ticket===generation)autoStart.value=value
 }catch(e){if(ticket===generation)autoError.value=String(e)}
 finally{if(ticket===generation){autoBusy.value=false;reading=false}}
}
