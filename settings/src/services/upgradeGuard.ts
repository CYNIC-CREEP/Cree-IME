import {onMounted,onScopeDispose,ref,watch} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {listen} from '@tauri-apps/api/event'
import {isNative,hasThemeDraft,palette,paletteReady,loadPalette,busy,error,notice,type Palette} from './native'
import {useUI} from '../stores/ui'

// Keep form contents inside the current user's WebView profile. No command,
// import preview, deletion request, or executable path belongs in this queue.
type Section='rules'|'candidates'|'personal'|'names'|'phrases'|'quick'
type Workspace={version:1,theme?:Palette,forms:Partial<Record<Section,unknown>>}
type Entry={read:()=>unknown,restore:(value:unknown)=>void|Promise<void>}
const editors=new Map<Section,Entry>()
const drafts=ref(0)
let waiting:undefined|{section:Section,resolve:(editor:Entry)=>void}
let saving=false,restoring=false
let composing:EventTarget|null=null

export function useUpgradeDraft<T>(section:Section, active:()=>boolean,
 read:()=>T, restore:(value:T)=>void|Promise<void>){
 let marked=false
 function update(value:boolean){
   if(marked===value)return
   marked=value
   drafts.value+=value?1:-1
 }
 const editor:Entry={read:()=>active()?read():undefined,restore:v=>restore(v as T)}
 watch(active,update,{immediate:true,flush:'sync'})
 onMounted(()=>{
   editors.set(section,editor)
   if(waiting?.section===section)waiting.resolve(editor)
 })
 onScopeDispose(()=>{
   update(false)
   if(editors.get(section)===editor)editors.delete(section)
 })
}

// No per-keystroke storage writes. Separate records keep simultaneous settings
// processes from overwriting each other. Only a completed transaction is saved.
async function storage<T>(mode:IDBTransactionMode,op:(store:IDBObjectStore)=>IDBRequest<T>):Promise<T>{
 const db=await new Promise<IDBDatabase>((resolve,reject)=>{
   const r=indexedDB.open('cree-upgrade-drafts',1)
   r.onupgradeneeded=()=>r.result.createObjectStore('forms',{autoIncrement:true})
   r.onsuccess=()=>resolve(r.result)
   r.onerror=()=>reject()
 })
 try{
   return await new Promise<T>((resolve,reject)=>{
     const tx=db.transaction('forms',mode,{durability:'strict'})
     const request=op(tx.objectStore('forms'))
     tx.oncomplete=()=>resolve(request.result)
     tx.onabort=()=>reject()
   })
 }finally{db.close()}
}

function snapshot(){
 if(busy.value||restoring||(composing&&document.activeElement===composing))throw Error()
 const data:Workspace={version:1,forms:{}}
 if(hasThemeDraft())data.theme=palette.value
 for(const [section,editor] of editors){
   const value=editor.read()
   if(value!==undefined)data.forms[section]=value
 }
 if(Object.keys(data.forms).length!==drafts.value||(!data.theme&&!drafts.value))throw Error()
 return JSON.stringify(data)
}

async function saveForUpgrade(){
 if(saving||restoring||busy.value)return
 saving=true
 let key:IDBValidKey|undefined
 const hold:HTMLElement[]=[]
 function release(){
   for(const el of hold)el.inert=false
   saving=false
 }
 try{
   const record=snapshot()
   key=await storage('readwrite',store=>store.add(record))
   // Recheck after disk I/O. Changing input during a commit must not be lost.
   if(record!==snapshot())throw Error()
   // Keep the confirmed snapshot unchanged until native close is dispatched.
   // Modal dialogs escape inherited inertness, so include those explicitly.
   for(const el of [document.body,...Array.from(document.querySelectorAll<HTMLDialogElement>('dialog[open]'))]){
     if(!el.inert){hold.push(el);el.inert=true}
   }
   await invoke('finish_upgrade_draft')
   // A download/write guard can still refuse the posted close.
   window.setTimeout(release,1000)
 }catch{
   release()
   if(key!==undefined)await storage('readwrite',store=>store.delete(key!)).catch(()=>{})
   error.value='草稿未能暂存，设置仍保留在窗口中。请稍后重试更新'
 }
}

async function openEditor(section:Section){
 const ui=useUI()
 switch(section){
   case 'rules':ui.page='rules';break
   case 'candidates':ui.page='input';break
   case 'names':case 'personal':case 'phrases':ui.openLexicon(section);break
   case 'quick':break
   default:throw Error()
 }
 const active=editors.get(section)
 if(active)return active
 return new Promise<Entry>((resolve,reject)=>{
   const timeout=window.setTimeout(()=>{waiting=undefined;reject()},5000)
   waiting={section,resolve:editor=>{waiting=undefined;clearTimeout(timeout);resolve(editor)}}
 })
}

export async function restoreUpgradeDraft(){
 // A second settings process cannot consume the same recovery record.
 if(!isNative||!navigator.locks)return
 try{
   await navigator.locks.request('cree-upgrade-recovery',async()=>{
     const cursor=await storage('readonly',store=>store.openCursor())
     if(!cursor||busy.value||drafts.value||hasThemeDraft()||useUI().page!=='home')return
     restoring=true
     try{
       const data:Workspace=JSON.parse(cursor.value)
       if(data.version!==1)throw Error()
       if(data.theme){
         await loadPalette()
         if(!paletteReady.value||hasThemeDraft())throw Error()
         palette.value=data.theme
       }
       const sections=Object.keys(data.forms) as Section[]
       if(!sections.length&&data.theme)useUI().page='appearance'
       for(const section of sections){
         const editor=await openEditor(section)
         if(editor.read()!==undefined)throw Error()
         await editor.restore(data.forms[section])
       }
       await storage('readwrite',store=>store.delete(cursor.primaryKey))
       notice.value='已恢复更新前的编辑内容，请确认后保存'
     }finally{restoring=false}
   })
 }catch{error.value='更新草稿暂时无法恢复，请重新打开设置'}
}

export function installUpgradeGuard() {
 const ready=ref(false)
 let pending=Promise.resolve(),disposed=false,unsubscribe:(()=>void)|undefined
 const stop=watch([()=>drafts.value>0||hasThemeDraft(),ready],([dirty,listening])=>{
   // Serialize transitions so a late clear cannot override a fresh edit.
   pending=pending.then(()=>invoke<void>('set_upgrade_draft',{dirty,ready:listening})).catch(()=>{})
 },{immediate:true,flush:'sync'})
 function start(e:CompositionEvent){composing=e.target}
 function end(){composing=null}
 document.addEventListener('compositionstart',start,true)
 document.addEventListener('compositionend',end,true)
 if(navigator.locks&&typeof indexedDB!=='undefined'){
   void listen('cree-save-upgrade-draft',saveForUpgrade).then(fn=>{
     if(disposed){fn();return}
     unsubscribe=fn;ready.value=true
   }).catch(()=>{}) // Retain the existing close veto if recovery is unavailable.
 }
 return ()=>{
   disposed=true;stop();unsubscribe?.()
   document.removeEventListener('compositionstart',start,true)
   document.removeEventListener('compositionend',end,true)
   composing=null
 }
}
