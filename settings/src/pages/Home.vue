<script setup lang="ts">
import {FolderOpen,SlidersHorizontal,BookOpen,RefreshCw} from 'lucide-vue-next'
import {act,status,isNative,busy,applySettings} from '../services/native'
import {useUI} from '../stores/ui'
import {displayVersion} from '../services/version'
import {ref,onMounted} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import CreeSwitch from '../components/CreeSwitch.vue'
const ui=useUI()
type SystemInput={default_override:string,is_default:boolean,autostart:boolean}
const system=ref<SystemInput|null>(null)
const systemBusy=ref(false),systemError=ref('')
async function updateSystem(command:string,args?:Record<string,unknown>){
  if(!isNative||systemBusy.value)return
  systemBusy.value=true;systemError.value=''
  try{system.value=await invoke<SystemInput>(command,args)}catch(e){systemError.value=String(e)}
  finally{systemBusy.value=false}
}
onMounted(()=>updateSystem('system_input_status'))
</script><template><section class="page"><h1>首页</h1><div class="hero"><span class="brand-icon hero-icon">Cree</span><div><h2>Cree IME</h2><small>{{displayVersion}} Beta · 万象拼音</small></div><span class="dot" :class="{online:status?.installed}"></span></div><div class="tiles"><button @click="ui.page='appearance'"><SlidersHorizontal/><span>外观</span></button><button @click="ui.page='phrases'"><BookOpen/><span>指南</span></button><button :disabled="!isNative||busy" @click="act('open_user_dir')"><FolderOpen/><span>用户目录</span></button><button :disabled="!isNative||busy" @click="applySettings()"><RefreshCw/><span>应用部署</span></button></div><h2 class="section-label">系统集成</h2><div class="panel"><div class="setting"><span>默认输入法（当前用户）</span><CreeSwitch label="默认输入法" :model-value="system?.is_default??false" :disabled="!system||systemBusy" @update:model-value="updateSystem('set_system_default',{enabled:$event})"/></div><div class="setting"><span>登录后启动服务</span><CreeSwitch label="登录后启动服务" :model-value="system?.autostart??false" :disabled="!system||systemBusy" @update:model-value="updateSystem('set_autostart',{enabled:$event})"/></div><small v-if="systemError" role="alert">{{systemError}}</small><small v-else>Windows 登录偏好，不限制手动切换输入法。启动服务仍受 Windows 启动应用策略限制。</small><button class="more" :disabled="systemBusy||!isNative" @click="updateSystem('system_input_status')">刷新系统状态</button></div></section></template>