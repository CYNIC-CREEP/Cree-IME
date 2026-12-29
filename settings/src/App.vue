<script setup lang="ts">
import {computed,onMounted,onUnmounted,watch} from 'vue'
import {X,AlertCircle,CheckCircle2,RefreshCw} from 'lucide-vue-next'
import Sidebar from './components/Sidebar.vue'
import WindowBar from './components/WindowBar.vue'
import Home from './pages/Home.vue'
import Appearance from './pages/Appearance.vue'
import Input from './pages/Input.vue'
import Lexicon from './pages/Lexicon.vue'
import {installUpgradeGuard,restoreUpgradeDraft} from './services/upgradeGuard'
import Rules from './pages/Rules.vue'
import About from './pages/About.vue'
import QuickWord from './components/QuickWord.vue'
import {invoke} from '@tauri-apps/api/core'
import {getCurrentWindow} from '@tauri-apps/api/window'
import {nameDraft} from './services/nameDraft'
import {useUI} from './stores/ui'
import {error,notice,refresh,isNative,busy,busyMessage,applySettings} from './services/native'
import {refreshTransfer} from './services/model'
import {checkComponents,componentFeedback,refreshPendingComponents} from './services/componentAudit'
const ui=useUI(),pages={home:Home,appearance:Appearance,input:Input,lexicon:Lexicon,rules:Rules,about:About}
watch(()=>ui.page,()=>{document.querySelector('main')?.scrollTo({top:0})})
const media=matchMedia('(prefers-color-scheme: dark)')
function theme(){document.documentElement.dataset.theme=ui.theme==='system'?(media.matches?'dark':'light'):ui.theme}
// A system change only refreshes CSS. Passing null clears the native override
// and lets Windows keep following the system after a manual theme switch.
let titleBarUpdate=Promise.resolve()
watch(()=>ui.theme,mode=>{
  theme()
  if(!isNative)return
  titleBarUpdate=titleBarUpdate.then(async()=>{
    if(ui.theme===mode)await getCurrentWindow().setTheme(mode==='system'?null:mode)
  }).catch(()=>{if(ui.theme===mode)error.value='窗口标题栏主题未能同步，请重新打开设置'})
},{immediate:true})
// Adjust the scroll edge only when the header starts or stops covering content.
function scrollEdge(event:Event) {
 const main=event.currentTarget as HTMLElement
 if (main.classList.contains('scrolled')!==(main.scrollTop>0)) main.classList.toggle('scrolled',main.scrollTop>0)
}
function clearEscFocus(e:KeyboardEvent){if(e.key==='Escape'&&document.activeElement instanceof HTMLElement&&document.activeElement.matches('aside button'))document.activeElement.blur()}
let stopUpgradeGuard:(()=>void)|undefined
onMounted(()=>{
  if(isNative)stopUpgradeGuard=installUpgradeGuard()
  window.addEventListener('focus',refreshPendingComponents)
  const loaded=refresh()
  if(isNative)void invoke<string>('take_name_draft').then(async text=>{
    if(text){nameDraft.value=text;ui.openLexicon('names')}
    else{await loaded;await restoreUpgradeDraft()}
  }).catch(e=>error.value=String(e))
  media.addEventListener('change',theme);window.addEventListener('keydown',clearEscFocus);void refreshTransfer();void checkComponents()})
let toastTimer:ReturnType<typeof setTimeout>|undefined
watch([notice,busy,error,componentFeedback,()=>ui.page],()=>{
  clearTimeout(toastTimer)
  // A completed component scan must not reappear behind a newer operation.
  if(componentFeedback.value&&(ui.page!=='home'||busy.value||notice.value||error.value)){
    componentFeedback.value=null
    return
  }
  if(busy.value||error.value)return
  if(notice.value)toastTimer=setTimeout(()=>notice.value='',2200)
  else if(componentFeedback.value)toastTimer=setTimeout(()=>componentFeedback.value=null,componentFeedback.value.warning?4600:2200)
})
onUnmounted(()=>{window.removeEventListener('focus',refreshPendingComponents);stopUpgradeGuard?.();media.removeEventListener('change',theme);window.removeEventListener('keydown',clearEscFocus);clearTimeout(toastTimer)})
</script><template><div class="shell"><WindowBar v-if="isNative"/><QuickWord/><Sidebar/><main @scroll.passive="scrollEdge"><div v-if="ui.page!=='home'&&ui.page!=='about'" class="global-apply"><button class="primary" title="保存配色、应用配置并重启输入服务" :disabled="!isNative||busy" @click="applySettings()"><RefreshCw :size="15"/>应用</button></div><div v-if="!isNative" class="preview-label">浏览器预览，不修改系统</div><Transition name="fade" mode="out-in"><KeepAlive include="About"><component :is="pages[ui.page]" :key="ui.page"/></KeepAlive></Transition><div v-if="busy" class="toast" role="status">{{busyMessage}}</div><div v-else-if="error||notice" class="toast" :class="{danger:error}" role="status"><component :is="error?AlertCircle:CheckCircle2" :size="17"/><span>{{error||notice}}</span><button aria-label="关闭提示" @click="error='';notice=''"><X :size="16"/></button></div>
<div v-else-if="componentFeedback" class="toast" role="status">
  <component :is="componentFeedback.warning?AlertCircle:CheckCircle2" :size="17" aria-hidden="true"/>
  <span>{{componentFeedback.message}}</span>
  <button aria-label="关闭提示" @click="componentFeedback=null"><X :size="16"/></button>
</div>
</main></div></template>