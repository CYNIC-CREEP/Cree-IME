import {ref,computed} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {isNative,error,notice} from './native'
export type ModelProgress={phase:string,bytes:number,total:number,cancel_requested:boolean,pause_requested:boolean}
export const progress=ref<ModelProgress>({phase:'idle',bytes:0,total:0,cancel_requested:false,pause_requested:false})
const pending=ref(false)
export const modelBusy=computed(()=>pending.value||['downloading','verifying','installing','importing'].includes(progress.value.phase))
export const modelPercent=computed(()=>Math.min(100,Math.max(0,progress.value.total?progress.value.bytes/progress.value.total*100:0)))
export const modelSpeed=ref(0)
let timer:ReturnType<typeof setInterval>|undefined, lastAt=0,lastBytes=0, polling:Promise<void>|null=null
function poll():Promise<void>{if(!isNative)return Promise.resolve();if(polling)return polling;polling=(async()=>{try{const p=await invoke<ModelProgress>('model_progress');const now=performance.now();if(p.phase==='downloading'&&lastAt&&p.bytes>=lastBytes)modelSpeed.value=(p.bytes-lastBytes)/Math.max(.001,(now-lastAt)/1000);else modelSpeed.value=0;lastAt=now;lastBytes=p.bytes;progress.value=p}catch{}finally{polling=null}})();return polling}
export async function refreshTransfer(){await poll()}
export async function transfer(cmd:'download_model'|'import_model'){
 if(!isNative||modelBusy.value)return false
 const offset=cmd==='download_model'&&progress.value.phase==='paused'?progress.value.bytes:0
 pending.value=true;progress.value={phase:cmd==='download_model'?'downloading':'importing',bytes:offset,total:progress.value.total,cancel_requested:false,pause_requested:false};lastAt=0;lastBytes=0;modelSpeed.value=0;error.value='';notice.value=''
 clearInterval(timer);timer=setInterval(()=>void poll(),300)
 try{const result=await invoke<boolean|void>(cmd);if(cmd==='import_model'&&!result)return false;await poll();await poll();if(progress.value.phase==='paused'){notice.value='已暂停，可继续下载';return false}notice.value='模型已校验，请应用部署';return true}
 catch(e){await poll();if(progress.value.cancel_requested||progress.value.phase==='cancelled'||String(e).includes('下载已取消'))notice.value='下载已取消';else error.value=String(e);return false}
 finally{clearInterval(timer);await poll();await poll();pending.value=false}
}
export async function cancelTransfer(){try{await invoke('cancel_model');await poll()}catch(e){error.value=String(e)}}

export async function pauseTransfer(){try{await invoke('pause_model');await poll()}catch(e){error.value=String(e)}}
