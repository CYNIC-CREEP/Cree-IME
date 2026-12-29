import {invoke} from '@tauri-apps/api/core'
import phrases from '../../../presets/phrases.json'
import {ref} from 'vue'
export type Status={installed:boolean,horizontal:boolean,page_size:number,font_point:number,corner_radius:number,font_face:string,label_font_face:string,comment_font_face:string,label_font_point:number,comment_font_point:number,round_corner:number,candidate_spacing:number,margin_x:number,margin_y:number,shadow_radius:number,shift_l:string,shift_r:string,global_ascii:boolean,remember_app_language:boolean,english_completion:boolean,cree_uv:boolean|null,cree_emoji:boolean,cree_kaomoji:boolean,cree_extra_count:number,typora_inline:boolean,rules:Record<string,boolean>,user_dir:string}
export const isNative='__TAURI_INTERNALS__' in window
export type Phrase={group:string,code:string,value:string,rime_text:string,weight:number,status:string}
export const catalog=phrases as Phrase[]
export const livePhrases=ref<Phrase[]>(catalog)
export async function refreshPhrases(){
 if(!isNative)return
 try{const rows=await invoke<{code:string,rime_text:string,weight:string,group?:string|null}[]>('read_phrases')
 livePhrases.value=rows.map(r=>{const original=catalog.find(p=>p.code===r.code&&p.rime_text===r.rime_text);return original?{...original,group:r.group??original.group,weight:Number(r.weight)}:{group:r.group??'自定义／上游',code:r.code,value:r.rime_text,rime_text:r.rime_text,weight:Number(r.weight),status:'原始词典内容'}})
 }catch(e){error.value=String(e)}
}
export const status=ref<Status|null>(null)
export const error=ref('')
export const busy=ref(false)
export const notice=ref('')
export const busyMessage=ref('正在处理…')
export async function refresh(){if(!isNative){status.value={installed:false,horizontal:true,page_size:6,font_point:13,corner_radius:14,font_face:'Microsoft YaHei UI',label_font_face:'Segoe UI',comment_font_face:'Microsoft YaHei UI',label_font_point:10,comment_font_point:10,round_corner:8,candidate_spacing:14,margin_x:10,margin_y:8,shadow_radius:8,shift_l:'commit_code',shift_r:'temporary',global_ascii:false,remember_app_language:false,english_completion:false,cree_uv:true,cree_emoji:true,cree_kaomoji:true,cree_extra_count:2,typora_inline:true,rules:{},user_dir:''};return}try{status.value=await invoke<Status>('read_status');error.value=''}catch(e){error.value=String(e)}}
export async function act(command:string,args:Record<string,unknown>={},message='已完成'){
 if(!isNative||busy.value)return false
 const explicitApply=command==='apply_and_restart'
 const deployment=explicitApply||command==='deploy'||command==='deploy_full'
 busy.value=true
 busyMessage.value=explicitApply?'正在应用配置…':deployment?'正在修改配置中':'正在处理…'
 error.value=''
 notice.value=''
 let timer:ReturnType<typeof setInterval>|undefined
 let active=true
 try{
   // Keep the save and restart under one UI busy state. Never restart when
   // a palette write fails, and do not submit unrelated unfinished editors.
   if(explicitApply&&hasThemeDraft()){
     const snapshot={...palette.value}
     await invoke('set_candidate_theme',{theme:snapshot})
     savedPalette.value=JSON.stringify(snapshot)
   }
   if(deployment)timer=setInterval(async()=>{
     try{
       const phase=await invoke<string>('deployment_progress')
       if(active&&busy.value&&phase)busyMessage.value=phase
     }catch{/* The action itself reports errors. */}
   },300)
   const result=await invoke(command,args)
   await refresh()
   if(error.value)return false
   notice.value=deployment&&typeof result==='string'?result:message
   return true
 }catch(e){
   error.value=String(e)
   return false
 }finally{
   active=false
   clearInterval(timer)
   busy.value=false
 }
}

export type Palette={mode:string,background:string,text:string,highlight:string,highlight_text:string,opacity:number}
const defaultPalette:Palette={mode:'system',background:'#FFFFFF',text:'#222222',highlight:'#E4EDFC',highlight_text:'#4277CD',opacity:100}
export const palette=ref<Palette>({...defaultPalette})
export const paletteReady=ref(false)
let loadingPalette:Promise<void>|null=null
const savedPalette=ref(JSON.stringify(defaultPalette))
export function hasThemeDraft(){return paletteReady.value && JSON.stringify(palette.value)!==savedPalette.value}
export async function loadPalette(){
 if(paletteReady.value||!isNative)return
 if(loadingPalette)return loadingPalette
 loadingPalette=(async()=>{try{const value=await invoke<Palette>('candidate_theme');palette.value=value;savedPalette.value=JSON.stringify(value);paletteReady.value=true}catch(e){error.value=String(e)}finally{loadingPalette=null}})()
 return loadingPalette
}
// The home tile and the page action use the same explicit restart path.
export function applySettings(full=false){
 return act('apply_and_restart',{full})
}
