<script setup lang="ts">
import {onMounted,onUnmounted,ref} from 'vue'
import {getCurrentWindow} from '@tauri-apps/api/window'
import {error} from '../services/native'

const frame=getCurrentWindow()
const maximized=ref(false)
let revision=0
let resizeTimer:number|undefined

async function syncSize(){
  const current=++revision
  try{
    const value=await frame.isMaximized()
    if(current===revision)maximized.value=value
  }catch{
    // A resize can race the window closing. The native toggle remains authoritative.
  }
}
function onResize(){
  window.clearTimeout(resizeTimer)
  resizeTimer=window.setTimeout(syncSize,60)
}
async function run(action:'minimize'|'toggleMaximize'|'close'){
  try{
    // close() respects the existing native download, deployment and edit guards.
    await frame[action]()
    if(action==='toggleMaximize')await syncSize()
  }catch{
    error.value='未能操作设置窗口，请重试'
  }
}
onMounted(()=>{
  void syncSize()
  window.addEventListener('resize',onResize)
})
onUnmounted(()=>{
  ++revision
  window.removeEventListener('resize',onResize)
  window.clearTimeout(resizeTimer)
})
</script>

<template>
  <div class="window-bar" role="group" aria-label="窗口控制">
    <div class="drag-region" data-tauri-drag-region></div>
    <button type="button" aria-label="最小化" title="最小化" @click="run('minimize')">
      <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M2.5 8.5h11"/></svg>
    </button>
    <button type="button" :aria-label="maximized?'还原':'最大化'" :title="maximized?'还原':'最大化'" @click="run('toggleMaximize')">
      <svg viewBox="0 0 16 16" aria-hidden="true">
        <path v-if="maximized" d="M5.5 4.5v-2h8v8h-2M2.5 5.5h8v8h-8z"/>
        <rect v-else x="3" y="3" width="10" height="10" rx="1"/>
      </svg>
    </button>
    <button type="button" class="close-window" aria-label="关闭窗口" title="关闭窗口" @click="run('close')">
      <svg viewBox="0 0 16 16" aria-hidden="true"><path d="m3 3 10 10M13 3 3 13"/></svg>
    </button>
  </div>
</template>

<style scoped>
.window-bar{position:absolute;inset:0 0 auto;z-index:20;height:30px;display:flex;user-select:none}
.drag-region{flex:1}
.window-bar button{width:46px;display:grid;place-items:center;border-radius:0;color:var(--ink);transition:background-color 100ms}
.window-bar button:hover,.window-bar button:active{transform:none;background:color-mix(in srgb,var(--ink) 9%,transparent)}
.window-bar .close-window:hover{background:#c42b1c;color:white}
.window-bar button:focus-visible{outline-offset:-3px}
.window-bar svg{width:16px;height:16px;stroke:currentColor;stroke-width:1.1;fill:none;pointer-events:none}
</style>
