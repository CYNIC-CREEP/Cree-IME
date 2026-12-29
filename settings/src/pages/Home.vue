<script setup lang="ts">
import brandIcon from '../../../cree/resource/cree.ico?url'
import {FolderOpen,SlidersHorizontal,LibraryBig,RefreshCw} from 'lucide-vue-next'
import {act,status,isNative,busy,applySettings} from '../services/native'
import {useUI} from '../stores/ui'
import {displayVersion} from '../services/version'
import {componentState,componentLabel,checkingComponents,canRefreshComponents,checkComponents} from '../services/componentAudit'
import {AlertCircle,CheckCircle2,HelpCircle,Info,LoaderCircle} from 'lucide-vue-next'
const ui=useUI()
function inspect(event:MouseEvent){
  if(checkingComponents.value||event.detail>1)return
  if(canRefreshComponents.value)void checkComponents(true)
  else ui.page='about'
}
</script><template><section class="page"><h1>首页</h1><div class="hero"><img class="brand-icon hero-icon" :src="brandIcon" alt="Cree" draggable="false"/><div><h2>Cree IME</h2><small>{{displayVersion}} 万象拼音 <button v-if="isNative" class="component-indicator" :title="componentLabel" :aria-label="componentLabel" :aria-busy="checkingComponents" :aria-disabled="checkingComponents" @click="inspect"><component :is="checkingComponents?LoaderCircle:componentState==='normal'?CheckCircle2:componentState==='compatible'?Info:componentState==='pending'||componentState==='error'?AlertCircle:HelpCircle" :size="14" :class="componentState"/></button></small></div><span class="dot" :class="{online:status?.installed}"></span></div><div class="tiles"><button @click="ui.page='appearance'"><SlidersHorizontal/><span>外观</span></button><button @click="ui.openLexicon()"><LibraryBig/><span>词库</span></button><button :disabled="!isNative||busy" @click="act('open_user_dir')"><FolderOpen/><span>用户目录</span></button><button :disabled="!isNative||busy" title="自动选择轻量更新或完整部署；无变化时跳过" @click="applySettings()"><RefreshCw/><span>应用配置</span></button></div></section></template>
<style scoped>
/* Keep the heading aligned with other pages, using only spare height below it. */
.page > h1{margin-bottom:clamp(12px,25vh - 125px,36px)}
.component-indicator{display:inline-flex;vertical-align:middle;padding:2px;border:0;background:transparent;cursor:pointer}.normal{color:#24834b}.compatible{color:var(--accent)}.pending,.error{color:#b7791f}.unknown,.checking{opacity:.65}
.component-indicator[aria-busy=true]{cursor:progress}
@media(prefers-reduced-motion:no-preference){.checking{animation:audit-progress .8s linear infinite}}
@keyframes audit-progress{to{transform:rotate(360deg)}}
</style>
